class_name CourseGenerator
extends RefCounted
## Builds a forest trail from a seed.
##
## The trail is a chain of segments. Each segment sets curvature, grade, width,
## and surface. The generator backs up when the trail would run into itself.
## The same seed always gives the same trail.

const RACE_LENGTH := 2100.0
const RUN_IN := 40.0
const RUN_OUT := 90.0
## Two parts of the trail that are far apart in distance stay this far apart in
## plan, so their terrain never overlaps.
const MIN_SEPARATION := 52.0
const NEARBY_ALONG := 125.0
const MAX_CURVATURE := 1.0 / 14.0
const MAX_GRADE := 0.17
const MIN_HALF_WIDTH := 2.6
## Room that an obstacle always leaves on its open side, in metres.
const MIN_GAP := 2.9

## Weight, length range, turn range in degrees, radius range, grade range, and
## half-width range for each segment kind. Kinds with a zero radius are straight.
const KINDS := {
	&"straight": {"weight": 1.6, "length": [60, 130], "grade": [-0.02, 0.02], "width": [3.6, 4.4]},
	&"sweeper": {"weight": 2.4, "turn": [30, 75], "radius": [55, 95], "grade": [-0.04, 0.03], "width": [3.6, 4.4]},
	&"bend": {"weight": 2.0, "turn": [45, 90], "radius": [30, 42], "grade": [-0.03, 0.02], "width": [3.6, 4.2]},
	&"hairpin": {"weight": 1.0, "turn": [115, 160], "radius": [17, 21], "grade": [-0.03, 0.0], "width": [4.0, 4.6]},
	&"esses": {"weight": 1.4, "turn": [35, 55], "radius": [32, 45], "grade": [-0.03, 0.01], "width": [3.4, 4.0]},
	&"climb": {"weight": 1.0, "turn": [0, 25], "length": [70, 120], "grade": [0.06, 0.10], "width": [3.4, 4.0]},
	&"descent": {"weight": 1.7, "turn": [0, 30], "length": [90, 150], "grade": [-0.15, -0.10], "width": [3.8, 4.6]},
	&"rollers": {"weight": 1.2, "length": [90, 130], "grade": [-0.03, 0.0], "width": [3.8, 4.4]},
	&"narrows": {"weight": 1.0, "turn": [10, 30], "length": [60, 90], "grade": [-0.02, 0.02], "width": [2.6, 2.9]},
	&"creek": {"weight": 1.0, "turn": [0, 20], "length": [45, 75], "grade": [0.0, 0.0], "width": [5.2, 6.4]},
}

var _rng := RandomNumberGenerator.new()


func generate(trail_seed: int) -> Course:
	for attempt in 40:
		_rng.seed = hash([trail_seed, attempt])
		var chain := _build_chain()
		if chain.is_empty():
			continue
		var course := _sample(chain)
		course.trail_seed = trail_seed
		_place_obstacles(course)
		_add_nature(course)
		course.par_time = _estimate_par(course)
		if validate(course).is_empty():
			return course
	push_error("No valid trail for seed %d" % trail_seed)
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
	for i in course.points.size() - 1:
		if absf(course.heights[i + 1] - course.heights[i]) > MAX_GRADE + 0.12:
			problems.append("too steep at %d m" % i)
			break
	if _overlaps(course.points):
		problems.append("trail runs into itself")
	for obstacle in course.obstacles:
		if obstacle["kind"] != Course.Obstacle.DRIFT and _open_gap(course, obstacle) < MIN_GAP:
			problems.append("no way past the obstacle at %d m" % int(obstacle["s"]))
	return problems


# --- Topology ---------------------------------------------------------------

func _build_chain() -> Array[Dictionary]:
	var chain: Array[Dictionary] = [_straight(RUN_IN + 90.0, 0.0)]
	var total: float = chain[0]["length"]
	var tries := 0
	while total < RUN_IN + RACE_LENGTH - 80.0:
		tries += 1
		if tries > 400:
			return []
		var next := _pick_segment(chain)
		chain.append(next)
		if _overlaps(_plan(chain)):
			chain.pop_back()
			# Every fourth failure removes a good segment too, to escape dead ends.
			if tries % 4 == 0 and chain.size() > 3:
				total -= chain.pop_back()["length"]
			continue
		total += next["length"]
	chain.append(_straight(80.0 + RUN_OUT, -0.01))
	return [] as Array[Dictionary] if _overlaps(_plan(chain)) else chain


func _pick_segment(chain: Array[Dictionary]) -> Dictionary:
	var previous: StringName = chain[-1]["kind"]
	var before: StringName = chain[-2]["kind"] if chain.size() > 1 else &""
	var total := 0.0
	for kind: StringName in KINDS:
		if kind != previous and kind != before:
			total += KINDS[kind]["weight"]
	var roll := _rng.randf() * total
	var chosen := &"sweeper"
	for kind: StringName in KINDS:
		if kind == previous or kind == before:
			continue
		roll -= KINDS[kind]["weight"]
		if roll <= 0.0:
			chosen = kind
			break
	var rule: Dictionary = KINDS[chosen]
	var heading := 0.0
	for segment in chain:
		heading += segment["turn"]
	var turn := deg_to_rad(_pick(rule["turn"])) if rule.has("turn") else 0.0
	# Turn back toward the overall direction of travel once the trail strays.
	var side := 1.0 if _rng.randf() < 0.5 else -1.0
	if absf(heading + side * turn) > 1.9:
		side = -signf(heading)
	turn *= side
	var length: float
	if rule.has("radius"):
		length = absf(turn) * _pick(rule["radius"])
		if chosen == &"esses":
			length *= 2.0
	else:
		length = _pick(rule["length"])
	return {
		"kind": chosen, "length": length, "turn": 0.0 if chosen == &"esses" else turn,
		"swing": turn, "grade": _pick(rule["grade"]), "width": _pick(rule["width"]),
	}


func _straight(length: float, grade: float) -> Dictionary:
	return {"kind": &"straight", "length": length, "turn": 0.0, "swing": 0.0, "grade": grade, "width": 4.4}


func _pick(span: Array) -> float:
	return _rng.randf_range(span[0], span[1])


## Unsmoothed curvature of a segment at fraction t.
static func _raw_curvature(segment: Dictionary, t: float) -> float:
	if segment["kind"] == &"esses":
		var half: float = segment["swing"] / (segment["length"] * 0.5)
		return half if t < 0.5 else -half
	return segment["turn"] / segment["length"]


## Coarse centerline, good enough for the overlap test.
static func _plan(chain: Array[Dictionary]) -> PackedVector2Array:
	var out := PackedVector2Array()
	var p := Vector2.ZERO
	var yaw := 0.0
	const STRIDE := 4.0
	for segment in chain:
		var steps := maxi(int(segment["length"] / STRIDE), 1)
		var step: float = segment["length"] / steps
		for i in steps:
			yaw += _raw_curvature(segment, (i + 0.5) / steps) * step
			p += Course.forward(yaw) * step
			out.append(p)
	return out


static func _overlaps(points: PackedVector2Array) -> bool:
	if points.size() < 2:
		return false
	var spacing := points[0].distance_to(points[1])
	var stride := maxi(int(8.0 / spacing), 1)
	var gap := ceili(NEARBY_ALONG / (spacing * stride))
	var coarse := PackedVector2Array()
	for i in range(0, points.size(), stride):
		coarse.append(points[i])
	var limit := MIN_SEPARATION * MIN_SEPARATION
	for i in coarse.size():
		var p := coarse[i]
		var j := i + gap
		while j < coarse.size():
			var d := p.distance_squared_to(coarse[j])
			if d < limit:
				return true
			# Points are 8 m apart, so a distant point rules out its neighbours.
			j += maxi(int((sqrt(d) - MIN_SEPARATION) / 9.0), 1)
	return false


# --- Sampling ---------------------------------------------------------------

func _sample(chain: Array[Dictionary]) -> Course:
	var course := Course.new()
	var curvature := PackedFloat32Array()
	var grade := PackedFloat32Array()
	var width := PackedFloat32Array()
	var ripple := PackedFloat32Array()
	var s := 0
	for segment in chain:
		var count := int(segment["length"] / Course.STEP)
		var kind: StringName = segment["kind"]
		course.segments.append({
			"kind": kind, "start": float(s), "length": float(count),
			"turn": segment["swing"], "sharp": kind in [&"bend", &"hairpin", &"esses"],
		})
		for i in count:
			var t := (i + 0.5) / count
			# Dividing by the rounded length keeps the full turn.
			curvature.append(_raw_curvature(segment, t) * segment["length"] / (count * Course.STEP))
			grade.append(segment["grade"])
			width.append(segment["width"])
			course.surfaces.append(Course.Surface.ICE if kind == &"creek" and t > 0.12 and t < 0.88 else Course.Surface.PACKED)
			ripple.append(0.8 * sin(i * TAU / 21.0) * sin(PI * t) if kind == &"rollers" else 0.0)
		s += count
	curvature = _blur(_blur(curvature, 5), 5)
	grade = _blur(_blur(grade, 14), 14)
	width = _blur(_blur(width, 7), 7)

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
	course.start_s = RUN_IN
	course.finish_s = course.length() - RUN_OUT
	return course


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
	if course.half_width_at(s) < 3.3 or course.surface_at(s) == Course.Surface.ICE:
		return false
	for back in range(0, 40, 4):
		if absf(course.curvature_at(s - back)) > 1.0 / 48.0:
			return false
	for ahead in range(0, 16, 4):
		if absf(course.curvature_at(s + ahead)) > 1.0 / 48.0:
			return false
	for segment in course.segments:
		if segment["kind"] == &"rollers" and s > segment["start"] - 5.0 and s < segment["start"] + segment["length"] + 25.0:
			return false
	return true


func _add_obstacle(course: Course, s: float, side: float) -> void:
	var half := course.half_width_at(s)
	var roll := _rng.randf()
	if roll < 0.36:
		# A fallen tree reaches in from one side. The far side stays open.
		var reach := _rng.randf_range(2.0 * half - MIN_GAP - 1.6, 2.0 * half - MIN_GAP - 0.5)
		var skew := _rng.randf_range(-1.6, 1.6)
		var inner := side * (half - reach)
		var a := course.offset_point(s, inner)
		var b := course.offset_point(s + skew, side * (half + 3.2))
		course.obstacles.append({"kind": Course.Obstacle.LOG, "s": s, "lateral": inner, "a": a, "b": b, "radius": 0.26})
	elif roll < 0.74:
		var radius := _rng.randf_range(0.5, 0.95)
		var lateral := side * _rng.randf_range(0.3, half - 0.9)
		_add_round(course, Course.Obstacle.ROCK, s, lateral, radius)
		if _rng.randf() < 0.4:
			_add_round(course, Course.Obstacle.ROCK, s + _rng.randf_range(-1.5, 1.5), side * (half + 0.4), radius * 0.8)
	else:
		var radius := _rng.randf_range(1.3, 1.8)
		_add_round(course, Course.Obstacle.DRIFT, s, side * _rng.randf_range(0.2, half - 0.8), radius)


func _add_round(course: Course, kind: Course.Obstacle, s: float, lateral: float, radius: float) -> void:
	var p := course.offset_point(s, lateral)
	course.obstacles.append({"kind": kind, "s": s, "lateral": lateral, "a": p, "b": p, "radius": radius})


## Widest clear strip beside an obstacle, counting only the groomed trail.
static func _open_gap(course: Course, obstacle: Dictionary) -> float:
	var half := course.half_width_at(obstacle["s"])
	var lateral: float = obstacle["lateral"]
	var radius: float = obstacle["radius"]
	if obstacle["kind"] == Course.Obstacle.LOG:
		return half + signf(course.locate(obstacle["b"], obstacle["s"]).y) * lateral - radius
	return half + absf(lateral) - radius


# --- Nature -----------------------------------------------------------------

## Sets the temperature and the wildlife. It has its own random numbers, so a
## seed keeps the trail that it has always had.
func _add_nature(course: Course) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.trail_seed, "nature"])
	course.temperature = roundf(rng.randf_range(-36.0, -6.0))
	var s := course.start_s + rng.randf_range(150.0, 380.0)
	while s < course.finish_s - 120.0:
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		var kind := &"hare" if rng.randf() < 0.65 else &"fox"
		var at := course.offset_point(s, side * (course.half_width_at(s) + rng.randf_range(1.3, 2.0)))
		course.sightings.append({"kind": kind, "s": s, "side": side, "at": at})
		s += rng.randf_range(330.0, 620.0)


# --- Par --------------------------------------------------------------------

## Drives an ideal speed profile over the trail, then trims it to a time that
## takes clean driving and some boost to beat.
static func _estimate_par(course: Course) -> float:
	var limit := PackedFloat32Array()
	for i in range(int(course.start_s), int(course.finish_s)):
		var grip := 3.0 if course.surfaces[i] == Course.Surface.ICE else 5.7
		var grade := course.heights[i + 1] - course.heights[i]
		var cruise := clampf(10.6 - grade * 22.0, 7.5, 14.5)
		limit.append(minf(sqrt(grip / maxf(absf(course.curvatures[i]), 0.001)), cruise))
	for i in range(limit.size() - 2, -1, -1):
		limit[i] = minf(limit[i], sqrt(limit[i + 1] * limit[i + 1] + 2.0 * 4.0))
	var speed := 1.0
	var time := 0.0
	for v in limit:
		speed = minf(v, sqrt(speed * speed + 2.0 * 2.0))
		time += Course.STEP / speed
	return time * 0.92
