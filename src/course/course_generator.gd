class_name CourseGenerator
extends RefCounted
## Builds a trail from a seed and a region.
##
## The trail is a chain of segments. Each segment sets curvature, grade, width,
## and surface. The generator backs up when the trail would run into itself.
## The same seed and region always give the same trail.

const RUN_IN := 40.0
const RUN_OUT := 90.0
## Half the room that each part of the trail keeps to itself in plan. Two parts
## that are far apart in distance never come closer than both rooms together.
const ROOM := 26.0
## Land past the edge of a clearing that still belongs to it.
const SHORE := 14.0
## Closer than this along the trail, two parts are neighbours and may be close in
## plan. Wide clearings have neighbours for longer.
const NEARBY_ALONG := 60.0
const NEARBY_PER_ROOM := 1.25
const MAX_CURVATURE := 1.0 / 14.0
const MAX_GRADE := 0.17
const MIN_HALF_WIDTH := 2.6
## Room that an obstacle always leaves on its open side, in metres.
const MIN_GAP := 2.9
## Narrowest route beside an island, half width in metres.
const MIN_LANE := 3.1

## Length range, turn range in degrees, radius range, grade range, and half-width
## range for each segment kind. Kinds without a radius are nearly straight.
## clearing: flat, bare land from the centerline. wind: how open it is, 0 to 1.
## Weights are in Regions.
const KINDS := {
	&"straight": {"length": [60, 130], "grade": [-0.02, 0.02], "width": [3.6, 4.4]},
	&"sweeper": {"turn": [30, 75], "radius": [55, 95], "grade": [-0.04, 0.03], "width": [3.6, 4.4]},
	&"bend": {"turn": [45, 90], "radius": [30, 42], "grade": [-0.03, 0.02], "width": [3.6, 4.2]},
	&"hairpin": {"turn": [115, 160], "radius": [17, 21], "grade": [-0.03, 0.0], "width": [4.0, 4.6]},
	&"esses": {"turn": [35, 55], "radius": [32, 45], "grade": [-0.03, 0.01], "width": [3.4, 4.0]},
	&"climb": {"turn": [0, 25], "length": [70, 120], "grade": [0.06, 0.10], "width": [3.4, 4.0]},
	&"descent": {"turn": [0, 30], "length": [90, 150], "grade": [-0.15, -0.10], "width": [3.8, 4.6]},
	&"rollers": {"length": [90, 130], "grade": [-0.03, 0.0], "width": [3.8, 4.4]},
	&"narrows": {"turn": [10, 30], "length": [60, 90], "grade": [-0.02, 0.02], "width": [2.6, 2.9]},
	&"creek": {"turn": [0, 20], "length": [45, 75], "grade": [0.0, 0.0], "width": [5.2, 6.4], "clearing": [14, 16], "wind": 0.3},
	&"lake": {"turn": [0, 24], "length": [230, 380], "grade": [0.0, 0.0], "width": [7.0, 9.5], "clearing": [46, 72], "wind": 1.0},
	&"river": {"turn": [30, 65], "radius": [120, 170], "grade": [0.0, 0.0], "width": [6.0, 7.5], "clearing": [17, 23], "wind": 0.6},
	&"fork": {"turn": [48, 72], "radius": [165, 190], "grade": [0.0, 0.0], "width": [4.2, 4.2], "island": [5.0, 9.0], "wind": 0.5},
	&"ford": {"length": [76, 96], "grade": [0.0, 0.0], "width": [4.4, 5.2], "wind": 0.4},
	&"bridge": {"length": [84, 96], "grade": [0.0, 0.0], "width": [3.0, 3.2], "wind": 0.7},
	&"pass": {"turn": [10, 30], "length": [240, 320], "grade": [0.09, 0.12], "width": [3.6, 4.2], "wind": 0.7},
	&"switchbacks": {"turn": [125, 150], "radius": [17, 20], "grade": [-0.09, -0.05], "width": [4.0, 4.6]},
	&"rocky": {"turn": [20, 45], "radius": [90, 120], "grade": [-0.04, 0.03], "width": [3.3, 3.7]},
	&"settlement": {"turn": [0, 8], "length": [100, 140], "grade": [0.0, 0.0], "width": [4.6, 5.2]},
	&"road": {"turn": [8, 26], "length": [150, 230], "grade": [-0.03, 0.03], "width": [5.2, 5.9]},
	&"tundra": {"turn": [12, 40], "length": [170, 280], "grade": [-0.035, 0.03], "width": [5.6, 7.2], "wind": 1.0},
	&"drifted": {"turn": [0, 24], "length": [70, 110], "grade": [-0.02, 0.02], "width": [4.8, 5.8], "wind": 0.9},
}
## Tight turns never touch these. A wide clearing would fold over itself, and a
## bridge needs a straight run up.
const NEEDS_SPACE: Array[StringName] = [&"lake", &"river", &"fork", &"ford", &"bridge"]
const TIGHT: Array[StringName] = [&"bend", &"hairpin", &"esses", &"switchbacks"]
## Obstacles stay off these. They have hazards of their own.
const KEEP_CLEAR: Array[StringName] = [&"rollers", &"fork", &"ford", &"bridge", &"settlement", &"rocky", &"creek", &"lake", &"river"]

var _rng := RandomNumberGenerator.new()
var _rule: Dictionary


func generate(trail_seed: int, region := Regions.DEFAULT) -> Course:
	_rule = Regions.rule(region)
	for attempt in 60:
		_rng.seed = hash([trail_seed, region, attempt])
		var chain := _build_chain()
		if chain.is_empty():
			continue
		var course := _sample(chain)
		course.trail_seed = trail_seed
		course.region = region
		_place_obstacles(course)
		_place_ice_hazards(course)
		_place_boulders(course)
		_add_nature(course)
		course.par_time = estimate_par(course)
		if validate(course).is_empty():
			return course
	push_error("No valid trail for seed %d in %s" % [trail_seed, region])
	return null


## Returns a list of problems. An empty list means that the trail can be raced.
static func validate(course: Course) -> PackedStringArray:
	var problems := PackedStringArray()
	if course.finish_s <= course.start_s or course.finish_s > course.length() - 30.0:
		problems.append("finish is not on the trail")
	for i in course.points.size():
		if absf(course.curvatures[i]) > MAX_CURVATURE:
			problems.append("turn too tight at %d m" % i)
			break
	for i in course.points.size():
		if course.half_widths[i] < MIN_HALF_WIDTH - 0.01:
			problems.append("too narrow at %d m" % i)
			break
	for i in course.points.size():
		if course.islands[i] > 0.0 and course.lane_at(i, 1.0).y < MIN_LANE - 0.01:
			problems.append("route beside the island too narrow at %d m" % i)
			break
	for i in course.points.size():
		if maxf(course.clearings[i], course.half_widths[i]) * absf(course.curvatures[i]) > 0.85:
			problems.append("clearing folds over itself at %d m" % i)
			break
	for i in course.points.size() - 1:
		if absf(course.heights[i + 1] - course.heights[i]) > MAX_GRADE + 0.12:
			problems.append("too steep at %d m" % i)
			break
	if _overlaps(course.points, _rooms(course.clearings)):
		problems.append("trail runs into itself")
	for obstacle in course.obstacles:
		if obstacle["kind"] != Course.Obstacle.DRIFT and _open_gap(course, obstacle) < MIN_GAP:
			problems.append("no way past the obstacle at %d m" % int(obstacle["s"]))
	return problems


# --- Topology ---------------------------------------------------------------

## A link of the chain: {kind, length, arcs, width, clearing, island, wind}. Each arc
## is [length, turn in radians, grade].
func _build_chain() -> Array[Dictionary]:
	var chain: Array[Dictionary] = [_straight(RUN_IN + 90.0, 0.0)]
	var goal := _pick(_rule["length"])
	var total: float = chain[0]["length"]
	var tries := 0
	while total < RUN_IN + goal - 80.0:
		tries += 1
		if tries > 500:
			return []
		var next := _pick_segment(chain)
		chain.append(next)
		if _chain_overlaps(chain):
			chain.pop_back()
			# Every fourth failure removes a good segment too, to escape dead ends.
			if tries % 4 == 0 and chain.size() > 3:
				total -= chain.pop_back()["length"]
			continue
		total += next["length"]
	if chain[-1]["kind"] in NEEDS_SPACE or chain[-1]["kind"] in TIGHT:
		chain.append(_straight(40.0, 0.0))
	chain.append(_straight(80.0 + RUN_OUT, -0.01))
	return [] as Array[Dictionary] if _chain_overlaps(chain) else chain


func _pick_segment(chain: Array[Dictionary]) -> Dictionary:
	var previous: StringName = chain[-1]["kind"]
	var before: StringName = chain[-2]["kind"] if chain.size() > 1 else &""
	var weights := {}
	for kind: StringName in _rule["segments"]:
		if kind == previous or kind == before:
			continue
		if (previous in NEEDS_SPACE and (kind in TIGHT or kind in NEEDS_SPACE)) or (previous in TIGHT and kind in NEEDS_SPACE):
			continue
		weights[kind] = _rule["segments"][kind]
	var chosen := Regions.pick(_rng, weights)
	var rule: Dictionary = KINDS[chosen]
	var heading := 0.0
	for segment in chain:
		for arc: Array in segment["arcs"]:
			heading += arc[1]
	var turn := deg_to_rad(_pick(rule["turn"])) if rule.has("turn") else 0.0
	# Turn back toward the overall direction of travel once the trail strays.
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	if absf(heading + side * turn) > 1.9:
		side = -signf(heading)
	turn *= side
	var length := absf(turn) * _pick(rule["radius"]) if rule.has("radius") else _pick(rule["length"])
	var grade: float = clampf(_pick(rule["grade"]) * _rule["steep"], -0.16, 0.13)
	var width: float = _pick(rule["width"])
	if chosen not in NEEDS_SPACE:
		width = maxf(width * _rule["width"], MIN_HALF_WIDTH)
	var arcs := [[length, turn, grade]]
	match chosen:
		&"esses":
			arcs = [[length, turn, grade], [length, -turn, grade]]
		&"pass":
			# Up one side, over a bare crest, and down the other.
			arcs = [[length * 0.42, turn, grade], [length * 0.13, 0.0, 0.0], [length * 0.45, -turn * 0.6, clampf(-grade * 1.25, -0.16, 0.0)]]
		&"switchbacks":
			var leg := _rng.randf_range(38.0, 58.0)
			if _rng.randf() < 0.35:
				grade = -grade
			arcs = [[length, turn, grade * 0.6], [leg, 0.0, grade], [length, -turn, grade * 0.6]]
			if _rng.randf() < 0.4:
				arcs.append_array([[leg, 0.0, grade], [length, turn, grade * 0.6]])
				if absf(heading + turn) > 1.9:
					arcs.resize(3)
	return _link(chosen, arcs, width)


func _straight(length: float, grade: float) -> Dictionary:
	return _link(&"straight", [[length, 0.0, grade]], 4.4)


func _link(kind: StringName, arcs: Array, width: float) -> Dictionary:
	var rule: Dictionary = KINDS[kind]
	var total := 0.0
	for arc: Array in arcs:
		total += arc[0]
	var island := _pick(rule["island"]) if rule.has("island") else 0.0
	var clearing := _pick(rule["clearing"]) if rule.has("clearing") else 0.0
	if island > 0.0:
		clearing = island + 2.0 * MIN_LANE + 7.0
	return {"kind": kind, "arcs": arcs, "length": total, "width": width, "island": island, "clearing": clearing}


func _pick(span: Array) -> float:
	return _rng.randf_range(span[0], span[1])


## Coarse centerline, good enough for the overlap test.
static func _chain_overlaps(chain: Array[Dictionary]) -> bool:
	const STRIDE := 4.0
	var out := PackedVector2Array()
	var clearings := PackedFloat32Array()
	var p := Vector2.ZERO
	var yaw := 0.0
	for segment in chain:
		for arc: Array in segment["arcs"]:
			var steps := maxi(int(arc[0] / STRIDE), 1)
			var step: float = arc[0] / steps
			for i in steps:
				yaw += arc[1] / steps
				p += Course.forward(yaw) * step
				out.append(p)
				clearings.append(0.0)
		if segment["clearing"] > 0.0:
			var count := maxi(int(segment["length"] / STRIDE), 1)
			for i in count:
				clearings[clearings.size() - count + i] = _shore(segment["clearing"], (i + 0.5) / count)
	return _overlaps(out, _rooms(clearings))


## Shores close in toward each end, so a lake is a rounded shape.
static func _shore(clearing: float, t: float) -> float:
	return clearing * pow(sin(PI * t), 0.4) if clearing > 0.0 else 0.0


static func _rooms(clearings: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for clearing in clearings:
		out.append(maxf(ROOM, clearing + SHORE if clearing > 0.0 else 0.0))
	return out


static func _overlaps(points: PackedVector2Array, rooms: PackedFloat32Array) -> bool:
	if points.size() < 2:
		return false
	var spacing := points[0].distance_to(points[1])
	var stride := maxi(int(8.0 / spacing), 1)
	var gap := ceili((NEARBY_ALONG + 2.0 * ROOM * NEARBY_PER_ROOM) / (spacing * stride))
	var coarse := PackedVector2Array()
	var room := PackedFloat32Array()
	var widest := 0.0
	for i in range(0, points.size(), stride):
		coarse.append(points[i])
		room.append(rooms[i])
		widest = maxf(widest, rooms[i])
	for i in coarse.size():
		var p := coarse[i]
		var j := i + gap
		while j < coarse.size():
			var d := p.distance_to(coarse[j])
			var both := room[i] + room[j]
			if d < both and (j - i) * spacing * stride > NEARBY_ALONG + both * NEARBY_PER_ROOM:
				return true
			# Points are 8 m apart, so a distant point rules out its neighbours.
			j += maxi(int((d - room[i] - widest) / 9.0), 1)
	return false


# --- Sampling ---------------------------------------------------------------

func _sample(chain: Array[Dictionary]) -> Course:
	var course := Course.new()
	var curvature := PackedFloat32Array()
	var grade := PackedFloat32Array()
	var width := PackedFloat32Array()
	var ripple := PackedFloat32Array()
	var wind := PackedFloat32Array()
	for segment in chain:
		var kind: StringName = segment["kind"]
		var start := curvature.size()
		for arc: Array in segment["arcs"]:
			var count := maxi(int(arc[0] / Course.STEP), 1)
			if absf(arc[1]) > 0.7 and arc[0] / absf(arc[1]) < 48.0:
				course.turns.append({"start": float(curvature.size()), "length": float(count), "turn": arc[1]})
			for i in count:
				# Dividing by the rounded length keeps the full turn.
				curvature.append(arc[1] / (count * Course.STEP))
				grade.append(arc[2])
		var length := curvature.size() - start
		course.segments.append({"kind": kind, "start": float(start), "length": float(length)})
		var exposed: float = maxf(KINDS[kind].get("wind", 0.0), _rule["open"])
		for i in length:
			var t := (i + 0.5) / length
			width.append(segment["width"])
			wind.append(exposed)
			ripple.append(0.8 * sin(i * TAU / 21.0) * sin(PI * t) if kind == &"rollers" else 0.0)
			course.surfaces.append(_surface(kind, t, i, length))
			course.clearings.append(_shore(segment["clearing"], t))
			course.islands.append(0.0)
		match kind:
			&"bridge":
				var span := _rng.randf_range(24.0, 32.0)
				course.bridges.append({"start": start + (length - span) * 0.5, "length": span})
				course.channels.append({"s": start + length * 0.5, "half": span * 0.5 - 6.5, "depth": _rng.randf_range(4.0, 6.0)})
			&"ford":
				course.channels.append({"s": start + length * 0.5, "half": length * 0.24, "depth": 0.0})
	curvature = _blur(_blur(curvature, 5), 5)
	grade = _blur(_blur(grade, 14), 14)
	width = _blur(_blur(width, 7), 7)
	course.exposures = _blur(wind, 12)

	var p := Vector2.ZERO
	var yaw := 0.0
	var y := 0.0
	for i in curvature.size():
		course.points.append(p)
		course.yaws.append(yaw)
		course.curvatures.append(curvature[i])
		course.heights.append(y + ripple[i])
		course.half_widths.append(maxf(width[i], MIN_HALF_WIDTH))
		yaw += curvature[i] * Course.STEP
		p += Course.forward(yaw) * Course.STEP
		y += grade[i] * Course.STEP
	for i in chain.size():
		if chain[i]["island"] > 0.0:
			_split_trail(course, course.segments[i], chain[i]["island"])
	course.start_s = RUN_IN
	course.finish_s = course.length() - RUN_OUT
	return course


static func _surface(kind: StringName, t: float, i: int, length: int) -> Course.Surface:
	match kind:
		&"creek": return Course.Surface.ICE if t > 0.12 and t < 0.88 else Course.Surface.PACKED
		&"lake", &"river": return Course.Surface.ICE if i > 14 and i < length - 14 else Course.Surface.PACKED
		&"ford": return Course.Surface.ICE if absf(t - 0.5) < 0.24 else Course.Surface.PACKED
		&"drifted": return Course.Surface.SOFT if t > 0.1 and t < 0.9 else Course.Surface.PACKED
	return Course.Surface.PACKED


## Widens the trail and puts an island in the middle. The ice runs along the inside
## of the bend. It is shorter and faster, and it has thin spots.
func _split_trail(course: Course, segment: Dictionary, island: float) -> void:
	var start := int(segment["start"])
	var length := int(segment["length"])
	var widest := island + 2.0 * (MIN_LANE + 0.25)
	var bend := course.curvatures[start + length / 2]
	for i in length:
		var t := (i + 0.5) / length
		var swell := smoothstep(0.0, 0.3, t) * (1.0 - smoothstep(0.7, 1.0, t))
		var half := lerpf(course.half_widths[start + i], widest, swell)
		course.half_widths[start + i] = half
		course.islands[start + i] = maxf(half - 2.0 * (MIN_LANE + 0.25), 0.0)
	course.forks.append({"start": float(start), "length": float(length), "ice_side": -signf(bend)})


static func _blur(values: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(values.size())
	var last := values.size() - 1
	var total := 0.0
	for i in range(-radius, radius + 1):
		total += values[clampi(i, 0, last)]
	for i in values.size():
		out[i] = total / (2 * radius + 1)
		total += values[mini(i + radius + 1, last)] - values[maxi(i - radius, 0)]
	return out


# --- Obstacles --------------------------------------------------------------

func _place_obstacles(course: Course) -> void:
	var s := course.start_s + 130.0
	var last_side := 1.0
	while s < course.finish_s - 60.0:
		if _is_fair_spot(course, s):
			var side := -last_side if _rng.randf() < 0.7 else last_side
			_add_obstacle(course, s, side)
			last_side = side
			s += _rng.randf_range(48.0, 100.0)
		else:
			s += 6.0


## Obstacles need a clear view and time to react, so they stay off tight turns,
## narrow trail, ice, and the exits of blind corners.
func _is_fair_spot(course: Course, s: float) -> bool:
	if course.half_width_at(s) < 3.3:
		return false
	for back in range(0, 40, 4):
		if absf(course.curvature_at(s - back)) > 1.0 / 48.0:
			return false
	for ahead in range(0, 16, 4):
		if absf(course.curvature_at(s + ahead)) > 1.0 / 48.0:
			return false
	for segment in course.segments:
		if segment["kind"] in KEEP_CLEAR and s > segment["start"] - 5.0 and s < segment["start"] + segment["length"] + 25.0:
			return false
	return true


func _add_obstacle(course: Course, s: float, side: float) -> void:
	var half := course.half_width_at(s)
	var roll := _rng.randf()
	if half > 5.0:
		# Wide trail takes two obstacles, with a clear line between them.
		_add_loose(course, s, side * half * _rng.randf_range(0.45, 0.75), roll)
		_add_loose(course, s + _rng.randf_range(-6.0, 6.0), -side * half * _rng.randf_range(0.2, 0.5), _rng.randf())
	elif roll < 0.36 and _rule["trees"] > 0.0:
		# A fallen tree reaches in from one side. The far side stays open.
		var reach := _rng.randf_range(2.0 * half - MIN_GAP - 1.6, 2.0 * half - MIN_GAP - 0.5)
		var skew := _rng.randf_range(-1.6, 1.6)
		var inner := side * (half - reach)
		var a := course.offset_point(s, inner)
		var b := course.offset_point(s + skew, side * (half + 3.2))
		course.obstacles.append({"kind": Course.Obstacle.LOG, "s": s, "lateral": inner, "a": a, "b": b, "radius": 0.26, "side": side})
	else:
		_add_loose(course, s, side * _rng.randf_range(0.3, half - 0.9), _rng.randf())


func _add_loose(course: Course, s: float, lateral: float, roll: float) -> void:
	if roll < 0.6:
		var radius := _rng.randf_range(0.5, 0.95)
		_add_round(course, Course.Obstacle.ROCK, s, lateral, radius)
		if _rng.randf() < 0.4:
			_add_round(course, Course.Obstacle.ROCK, s + _rng.randf_range(-1.5, 1.5), signf(lateral) * (course.half_width_at(s) + 0.4), radius * 0.8)
	else:
		_add_round(course, Course.Obstacle.DRIFT, s, lateral, _rng.randf_range(1.3, 1.8))


func _add_round(course: Course, kind: Course.Obstacle, s: float, lateral: float, radius: float, look := &"") -> void:
	var p := course.offset_point(s, lateral)
	course.obstacles.append({"kind": kind, "s": s, "lateral": lateral, "a": p, "b": p, "radius": radius, "side": signf(lateral), "look": look})


## Thin ice, cracks, and pushed-up blocks. They leave a clear way around.
func _place_ice_hazards(course: Course) -> void:
	for segment in course.segments:
		var kind: StringName = segment["kind"]
		if kind not in [&"lake", &"river"] or segment["start"] < course.start_s + 60.0:
			continue
		var s: float = segment["start"] + 38.0
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		while s < segment["start"] + segment["length"] - 34.0:
			var half := course.half_width_at(s)
			var roll := _rng.randf()
			if roll < 0.42:
				_add_round(course, Course.Obstacle.THIN_ICE, s, side * half * _rng.randf_range(0.1, 0.5), _rng.randf_range(1.7, 2.5))
			elif roll < 0.78:
				var inner := -side * half * _rng.randf_range(0.0, 0.35)
				var a := course.offset_point(s, inner)
				var b := course.offset_point(s + _rng.randf_range(-5.0, 5.0), side * (half + _rng.randf_range(4.0, 9.0)))
				course.obstacles.append({"kind": Course.Obstacle.CRACK, "s": s, "lateral": inner, "a": a, "b": b, "radius": 0.2, "side": side})
			else:
				_add_round(course, Course.Obstacle.ROCK, s, side * half * _rng.randf_range(0.1, 0.6), _rng.randf_range(0.6, 0.9), &"ice")
			side = -side
			s += _rng.randf_range(42.0, 74.0)
	for fork in course.forks:
		var side: float = fork["ice_side"]
		var lean := 1.0
		for t: float in [0.37, 0.53, 0.68]:
			var s: float = fork["start"] + fork["length"] * t
			var lane := course.lane_at(s, side)
			_add_round(course, Course.Obstacle.THIN_ICE, s, lane.x + lean * 1.7, 1.45)
			lean = -lean


## Boulders that crowd a rocky passage. They stand outside the trail.
func _place_boulders(course: Course) -> void:
	for segment in course.segments:
		if segment["kind"] != &"rocky":
			continue
		var s: float = segment["start"] + 8.0
		while s < segment["start"] + segment["length"] - 6.0:
			for side: float in [-1.0, 1.0]:
				if _rng.randf() < 0.8:
					var radius := _rng.randf_range(0.9, 2.3)
					_add_round(course, Course.Obstacle.ROCK, s + _rng.randf_range(-2.0, 2.0), side * (course.half_width_at(s) + radius + 0.5), radius)
			s += 6.5


## Widest clear strip beside an obstacle, counting only the groomed trail.
static func _open_gap(course: Course, obstacle: Dictionary) -> float:
	var lateral: float = obstacle["lateral"]
	var lane := course.lane_at(obstacle["s"], lateral)
	var offset := lateral - lane.x
	var radius: float = obstacle["radius"]
	if obstacle["kind"] in [Course.Obstacle.LOG, Course.Obstacle.CRACK]:
		return lane.y + obstacle["side"] * offset - radius
	return lane.y + absf(offset) - radius


# --- Nature -----------------------------------------------------------------

## Sets the wildlife. It has its own random numbers.
func _add_nature(course: Course) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.trail_seed, "nature"])
	var s := course.start_s + rng.randf_range(150.0, 380.0)
	while s < course.finish_s - 120.0:
		if course.segment_at(s)["kind"] in [&"fork", &"bridge", &"rocky"]:
			s += 20.0
			continue
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var kind := &"hare" if rng.randf() < 0.65 else &"fox"
		var at := course.offset_point(s, side * (course.half_width_at(s) + rng.randf_range(1.3, 2.0)))
		course.sightings.append({"kind": kind, "s": s, "side": side, "at": at})
		s += rng.randf_range(330.0, 620.0)


# --- Par --------------------------------------------------------------------

## Drives an ideal speed profile over the trail in its weather, then trims it to a
## time that takes clean driving and some boost to beat.
static func estimate_par(course: Course) -> float:
	var air := course.conditions
	var limit := PackedFloat32Array()
	for i in range(int(course.start_s), int(course.finish_s)):
		var surface := course.surfaces[i]
		var grip := (3.0 if surface == Course.Surface.ICE else 5.7) * air.grip
		var grade := course.heights[i + 1] - course.heights[i]
		var cruise := clampf(10.6 - grade * 22.0, 7.5, 14.5) * air.pace
		if surface == Course.Surface.ICE:
			cruise *= 1.05
		elif surface == Course.Surface.SOFT:
			cruise *= 0.87
		cruise *= 1.0 - 0.1 * air.soft
		var head := -air.wind_at(i).dot(Course.forward(course.yaws[i])) * course.exposures[i]
		cruise *= 1.0 - clampf(head * Conditions.WIND_SLOW, -0.12, 0.25)
		limit.append(minf(sqrt(grip / maxf(absf(course.curvatures[i]), 0.001)), cruise))
	for i in range(limit.size() - 2, -1, -1):
		limit[i] = minf(limit[i], sqrt(limit[i + 1] * limit[i + 1] + 2.0 * 4.0))
	var speed := 1.0
	var time := 0.0
	for v in limit:
		speed = minf(v, sqrt(speed * speed + 2.0 * 2.0))
		time += Course.STEP / speed
	return time * 0.92
