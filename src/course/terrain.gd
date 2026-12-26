class_name Terrain
extends RefCounted
## The land around a course: one height grid, tree positions, and colliders.
##
## The sled, the dogs, and the ground mesh all read the same grid, so nothing
## floats or sinks. Building is split into steps so that a loading bar can move.

const CELL := 2.0
const COARSE := 24.0
const CHUNK := 32
const CORRIDOR := 88.0
const MARGIN := 280.0
const STAMP := 20.0
const FAR_LATERAL := 99.0
const BUCKET := 10.0
## Tundra spruce grow slowly. They are this tall next to forest spruce.
const SCRUB := 0.42

var course: Course
var origin := Vector2.ZERO
var width := 0
var depth := 0
var heights := PackedFloat32Array()
## Signed distance from the centerline for vertices near the trail.
var laterals := PackedFloat32Array()
## Distance along the trail for the same vertices.
var alongs := PackedFloat32Array()
var coarse_width := 0
var coarse_depth := 0
var coarse_heights := PackedFloat32Array()
## Chunk coordinates that need ground meshes, in trail order.
var chunks: Array[Vector2i] = []
## Each tree: {position: Vector3, scale, turn, variant}. Keyed by chunk.
var trees := {}
var far_trees := PackedVector3Array()
## How icy the land is at each vertex, 0 to 1, for frozen rivers that cross the trail.
var ices := PackedFloat32Array()
## Height of the sea. It is far below everything in regions without a coast.
var sea_level := -INF

var _rule: Dictionary
## The coastline as an x position for each coarse row, and the side the sea is on.
var _coast := PackedFloat32Array()
var _sea_side := 1.0
## Each deck: {at, forward, right, half_length, half_width, start}.
var _decks: Array[Dictionary] = []

var _buckets := {}
var _near := PackedFloat32Array()
var _hills := FastNoiseLite.new()
var _groves := FastNoiseLite.new()


func _init(p_course: Course) -> void:
	course = p_course
	_rule = Regions.rule(course.region)
	_hills.seed = course.trail_seed & 0x7fffffff
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = 1.0 / 46.0
	_hills.fractal_octaves = 3
	_groves.seed = _hills.seed + 1
	_groves.frequency = 1.0 / 70.0


## Work items to run in order. Each one is short enough for one frame.
func build_steps() -> Array[Callable]:
	return [_build_base, _stamp_trail, _find_chunks, _shape_chunks, _carve_rivers, _lay_decks, _plant_trees, _plant_far_trees, _index_colliders]


func build() -> void:
	for step in build_steps():
		step.call()


## Height of what a sled or a paw stands on: the snow, or a bridge deck.
func height_at(p: Vector2) -> float:
	for deck in _decks:
		var from: Vector2 = p - deck["at"]
		var along := from.dot(deck["forward"])
		if absf(along) < deck["half_length"] and absf(from.dot(deck["right"])) < deck["half_width"]:
			return course.height_at(deck["middle"] + along)
	return land_at(p)


## Height of the snow. Matches the triangles of the ground mesh.
func land_at(p: Vector2) -> float:
	var g := (p - origin) / CELL
	var x := clampi(int(g.x), 0, width - 2)
	var z := clampi(int(g.y), 0, depth - 2)
	var fx := clampf(g.x - x, 0.0, 1.0)
	var fz := clampf(g.y - z, 0.0, 1.0)
	var i := z * width + x
	var h10 := heights[i + 1]
	var h01 := heights[i + width]
	if fx + fz <= 1.0:
		var h00 := heights[i]
		return h00 + (h10 - h00) * fx + (h01 - h00) * fz
	var h11 := heights[i + width + 1]
	return h11 + (h01 - h11) * (1.0 - fx) + (h10 - h11) * (1.0 - fz)


func to_world(p: Vector2, above := 0.0) -> Vector3:
	return Vector3(p.x, height_at(p) + above, p.y)


## Obstacles and tree trunks close to a distance along the trail.
func colliders_near(s: float) -> Array:
	return _buckets.get(int(s / BUCKET), [])


# --- Steps ------------------------------------------------------------------

## Rough land: a smooth surface through the trail heights, with no local bumps.
func _build_base() -> void:
	var low := course.points[0]
	var high := low
	for p in course.points:
		low = low.min(p)
		high = high.max(p)
	origin = ((low - Vector2(MARGIN, MARGIN)) / COARSE).floor() * COARSE
	var size := ((high + Vector2(MARGIN, MARGIN) - origin) / COARSE).ceil()
	coarse_width = int(size.x) + 1
	coarse_depth = int(size.y) + 1
	var anchors := PackedVector3Array()
	for i in range(0, course.points.size(), 40):
		anchors.append(Vector3(course.points[i].x, course.heights[i], course.points[i].y))
	if _rule.has("sea"):
		_draw_coast()
	var walls: float = _rule["walls"]
	coarse_heights.resize(coarse_width * coarse_depth)
	for z in coarse_depth:
		for x in coarse_width:
			var px := origin.x + x * COARSE
			var pz := origin.y + z * COARSE
			var total := 0.0
			var weight := 0.0
			var nearest := INF
			for a in anchors:
				var dx := a.x - px
				var dz := a.z - pz
				nearest = minf(nearest, dx * dx + dz * dz)
				var w := 1.0 / (dx * dx + dz * dz + 900.0)
				w *= w
				total += a.y * w
				weight += w
			var h := total / weight
			if walls > 0.0:
				h += walls * smoothstep(50.0, 230.0, sqrt(nearest)) * (0.75 + 0.6 * _groves.get_noise_2d(px * 0.4, pz * 0.4))
			if sea_level > -INF:
				h = lerpf(h, sea_level - 9.0, smoothstep(-6.0, 38.0, (px - _coast[z]) * _sea_side))
			coarse_heights[z * coarse_width + x] = h
	# Upscale to the fine grid in native code. The extra half cell on each side
	# lines pixel centres up with grid points.
	var ratio := int(COARSE / CELL)
	var image := Image.create_from_data(coarse_width, coarse_depth, false, Image.FORMAT_RF, coarse_heights.to_byte_array())
	var full := Vector2i(coarse_width * ratio, coarse_depth * ratio)
	image.resize(full.x, full.y, Image.INTERPOLATE_CUBIC)
	width = (coarse_width - 1) * ratio + 1
	depth = (coarse_depth - 1) * ratio + 1
	var half := ratio / 2
	heights = image.get_region(Rect2i(half, half, width, depth)).get_data().to_float32_array()


## The coast follows the trail from the seaward side and never cuts across it.
func _draw_coast() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.trail_seed, "coast"])
	_sea_side = 1.0 if rng.randf() < 0.5 else -1.0
	sea_level = INF
	for h in course.heights:
		sea_level = minf(sea_level, h)
	sea_level -= 5.0
	var reach := PackedFloat32Array()
	for z in coarse_depth:
		var pz := origin.y + z * COARSE
		var most := -INF
		for i in range(0, course.points.size(), 6):
			if absf(course.points[i].y - pz) < 42.0:
				most = maxf(most, course.points[i].x * _sea_side + maxf(course.clearings[i], 12.0))
		reach.append(most)
	# Rows past either end of the trail copy the nearest row that has some.
	for z in range(1, coarse_depth):
		if reach[z] == -INF:
			reach[z] = reach[z - 1]
	for z in range(coarse_depth - 2, -1, -1):
		if reach[z] == -INF:
			reach[z] = reach[z + 1]
	for z in coarse_depth:
		var most := -INF
		var mean := 0.0
		for n in range(-2, 3):
			var one := reach[clampi(z + n, 0, coarse_depth - 1)]
			most = maxf(most, one)
			mean += one / 5.0
		_coast.append((maxf(mean, reach[z]) * 0.75 + most * 0.25 + 12.0) * _sea_side)


## Records, for each vertex near the trail, how far it is from the centerline.
func _stamp_trail() -> void:
	laterals.resize(width * depth)
	laterals.fill(FAR_LATERAL)
	alongs.resize(width * depth)
	_near.resize(width * depth)
	_near.fill(INF)
	for i in range(0, course.points.size(), 2):
		var wide := _reach(i)
		# A wide stamp needs fewer steps to cover the same land.
		if wide > 34.0 and i % 6 != 0:
			continue
		var reach := int(wide / CELL)
		var limit := wide * wide
		var p := course.points[i]
		var forward := Course.forward(course.yaws[i])
		var right := Course.right(course.yaws[i])
		var cx := roundi((p.x - origin.x) / CELL)
		var cz := roundi((p.y - origin.y) / CELL)
		for z in range(cz - reach, cz + reach + 1):
			var dz := origin.y + z * CELL - p.y
			var row := z * width
			for x in range(cx - reach, cx + reach + 1):
				var dx := origin.x + x * CELL - p.x
				var d := dx * dx + dz * dz
				var k := row + x
				if d < _near[k] and d < limit:
					_near[k] = d
					laterals[k] = dx * right.x + dz * right.y
					alongs[k] = i + dx * forward.x + dz * forward.y


## Distance from the centerline that the trail shapes at one sample.
func _reach(i: int) -> float:
	return maxf(STAMP, maxf(course.clearings[i], course.half_widths[i]) + 17.0)


func _find_chunks() -> void:
	var seen := {}
	var size := CHUNK * CELL
	var limit := Vector2i((width - 1) / CHUNK, (depth - 1) / CHUNK)
	for i in range(0, course.points.size(), 16):
		var p := course.points[i] - origin
		var low := Vector2i(((p - Vector2(CORRIDOR, CORRIDOR)) / size).floor())
		var high := Vector2i(((p + Vector2(CORRIDOR, CORRIDOR)) / size).floor())
		for z in range(maxi(low.y, 0), mini(high.y, limit.y - 1) + 1):
			for x in range(maxi(low.x, 0), mini(high.x, limit.x - 1) + 1):
				var chunk := Vector2i(x, z)
				if not seen.has(chunk):
					seen[chunk] = true
					chunks.append(chunk)


## Blends the trail bed into bumpy land.
func _shape_chunks() -> void:
	ices.resize(width * depth)
	var bumps: float = _rule["hills"]
	for chunk in chunks:
		for z in range(chunk.y * CHUNK, (chunk.y + 1) * CHUNK):
			for x in range(chunk.x * CHUNK, (chunk.x + 1) * CHUNK):
				var k := z * width + x
				var wild := heights[k] + bumps * 0.33 + _hills.get_noise_2d(x * CELL, z * CELL) * bumps
				var side := laterals[k]
				if side >= FAR_LATERAL:
					heights[k] = wild
					continue
				var s := alongs[k]
				var off := sqrt(_near[k])
				var half := course.half_width_at(s)
				var clearing := course.clearings[clampi(int(s), 0, course.clearings.size() - 1)]
				var edge := maxf(half + 1.5, clearing * (0.9 + 0.14 * _hills.get_noise_2d(x * CELL + 900.0, z * CELL)))
				var woods := 1.0 - smoothstep(half + 3.0, half + 9.0, clearing)
				# Turns are banked: the outside edge sits higher.
				var bank := clampf(side * course.curvature_at(s) * 2.2, -0.55, 0.55) * woods
				var bed := course.height_at(s) + bank
				# Snow pushed off the trail makes a low shoulder. Lakes blow clean.
				bed += lerpf(0.1, 0.34, woods) * smoothstep(half - 0.4, half + 1.6, off)
				var island := course.islands[clampi(int(s), 0, course.islands.size() - 1)]
				if off < island:
					bed += smoothstep(0.0, 4.0, island - off) * (1.3 + _hills.get_noise_2d(x * CELL * 3.0, z * CELL * 3.0))
				heights[k] = lerpf(bed, wild, smoothstep(edge, minf(edge + 11.5, maxf(STAMP, edge + 9.0) - 0.5), off))


## Cuts the frozen rivers that cross the trail. They wind away on both sides and
## fade out.
func _carve_rivers() -> void:
	const LONG := 150.0
	for channel in course.channels:
		var s: float = channel["s"]
		var at := course.point_at(s)
		var forward := Course.forward(course.yaw_at(s))
		var right := Course.right(course.yaw_at(s))
		var half: float = channel["half"]
		var deep: float = channel["depth"]
		var level := course.height_at(s) - deep
		var bank := 6.0 if deep > 0.0 else 10.0
		var low := Vector2i(((at - origin) / CELL).floor()) - Vector2i.ONE * int(LONG / CELL)
		for z in range(maxi(low.y, 0), mini(low.y + int(LONG / CELL) * 2, depth - 1)):
			for x in range(maxi(low.x, 0), mini(low.x + int(LONG / CELL) * 2, width - 1)):
				var from := origin + Vector2(x, z) * CELL - at
				var across := from.dot(right)
				var gap := absf(from.dot(forward) - 13.0 * sin(across / 40.0) * smoothstep(12.0, 50.0, absf(across)))
				if gap > half + bank or absf(across) > LONG:
					continue
				var k := z * width + x
				var weight := (1.0 - smoothstep(half, half + bank, gap)) * (1.0 - smoothstep(LONG - 45.0, LONG, absf(across)))
				if laterals[k] < FAR_LATERAL:
					var off := sqrt(_near[k])
					# Leave the trail alone where it is level with the ice, and
					# everywhere that another part of it passes by.
					if absf(alongs[k] - s) > half + bank + 12.0:
						weight *= smoothstep(course.half_width_at(alongs[k]) + 2.0, STAMP, off)
				heights[k] = lerpf(heights[k], level, weight)
				ices[k] = maxf(ices[k], weight * smoothstep(half + 0.5, half - 2.0, gap))


func _lay_decks() -> void:
	for bridge in course.bridges:
		var middle: float = bridge["start"] + bridge["length"] * 0.5
		var yaw := course.yaw_at(middle)
		_decks.append({
			"at": course.point_at(middle), "forward": Course.forward(yaw), "right": Course.right(yaw), "middle": middle,
			"half_length": bridge["length"] * 0.5 + 1.0, "half_width": course.half_width_at(middle) + 0.35,
		})


func _plant_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.trail_seed, "trees"])
	const SPACING := 4.8
	var across := int(CHUNK * CELL / SPACING)
	var base: float = _rule["trees"]
	var tall: float = _rule["tall"]
	for chunk in chunks:
		var list: Array[Dictionary] = []
		var corner := origin + Vector2(chunk) * CHUNK * CELL
		for z in across:
			for x in across:
				var p := corner + Vector2(x + rng.randf(), z + rng.randf()) * SPACING
				var size := rng.randf_range(0.65, 1.25) * tall
				var turn := rng.randf() * TAU
				var variant := rng.randi() % 3
				var keep := rng.randf()
				var kind := Regions.pick(rng, _rule["mix"])
				if kind == &"scrub":
					size *= SCRUB
				var g := Vector2i(((p - origin) / CELL).round())
				var k := g.y * width + g.x
				var side := laterals[k]
				var density := base + _groves.get_noise_2d(p.x, p.y) * 0.9
				if ices[k] > 0.0 or land_at(p) < sea_level + 1.5:
					continue
				# The seaward side stays open, so that the water shows.
				if sea_level > -INF and (p.x - _coast[clampi(int((p.y - origin.y) / COARSE), 0, coarse_depth - 1)]) * _sea_side > -30.0:
					density -= 0.75
				if side < FAR_LATERAL:
					var off := sqrt(_near[k])
					var i := clampi(int(alongs[k]), 0, course.points.size() - 1)
					var half := course.half_widths[i]
					var island := course.islands[i]
					if off < island - 1.8:
						density = 0.45
						size *= 0.7
					elif off < maxf(half + 2.3, course.clearings[i] + 3.0 if course.clearings[i] > 0.0 else 0.0):
						continue
					elif base > 0.0:
						# Trees crowd the trail edge so that speed reads clearly.
						density += 0.18
						if course.segment_at(alongs[k])["kind"] in [&"pass", &"tundra", &"drifted", &"settlement"]:
							density -= 0.5
						if off < half + 7.0:
							size *= 0.8
				if keep > density:
					continue
				list.append({"position": Vector3(p.x, land_at(p) - 0.15, p.y), "scale": size, "turn": turn, "kind": kind, "variant": variant, "s": alongs[k], "near": side < FAR_LATERAL})
		trees[chunk] = list


## Sparse trees past the detailed land, to close the horizon.
func _plant_far_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.trail_seed, "far trees"])
	var detailed := {}
	for chunk in chunks:
		detailed[chunk] = true
	var share := clampf(_rule["trees"] / 0.65, 0.06, 1.0)
	for z in coarse_depth - 1:
		for x in coarse_width - 1:
			for n in 5:
				var at := Vector2(x + rng.randf(), z + rng.randf())
				var chunk := Vector2i((at * COARSE / (CHUNK * CELL)).floor())
				if rng.randf() > share or detailed.has(chunk):
					continue
				var p := origin + at * COARSE
				var h := land_at(p)
				if h > sea_level + 3.0:
					far_trees.append(Vector3(p.x, h - 2.6, p.y))


func _index_colliders() -> void:
	for obstacle in course.obstacles:
		_add_collider(obstacle)
	for bridge in course.bridges:
		# Rails open outward at both ends, so they guide a sled in.
		var from: float = bridge["start"] - 7.0
		var to: float = bridge["start"] + bridge["length"] + 7.0
		for side: float in [-1.0, 1.0]:
			var s := from
			while s < to - 0.1:
				var next := minf(s + 7.0, to)
				_add_collider({"kind": Course.Obstacle.RAIL, "s": (s + next) * 0.5, "a": rail_point(bridge, s, side), "b": rail_point(bridge, next, side), "radius": 0.12})
				s = next
	for chunk: Vector2i in trees:
		for tree: Dictionary in trees[chunk]:
			if tree["near"]:
				var p := Vector2(tree["position"].x, tree["position"].z)
				_add_collider({"kind": Course.Obstacle.ROCK, "s": tree["s"], "a": p, "b": p, "radius": 0.3 * tree["scale"]})
	_near.clear()


## Where a bridge rail stands at a distance along the trail.
func rail_point(bridge: Dictionary, s: float, side: float) -> Vector2:
	var past := maxf(bridge["start"] - s, s - bridge["start"] - bridge["length"])
	return course.offset_point(s, side * (course.half_width_at(bridge["start"] + bridge["length"] * 0.5) + 0.2 + maxf(past, 0.0) * 0.32))


func _add_collider(item: Dictionary) -> void:
	var bucket := int(item["s"] / BUCKET)
	for i in range(bucket - 1, bucket + 2):
		if not _buckets.has(i):
			_buckets[i] = []
		_buckets[i].append(item)
