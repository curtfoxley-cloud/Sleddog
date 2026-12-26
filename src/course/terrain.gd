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

var _buckets := {}
var _near := PackedFloat32Array()
var _hills := FastNoiseLite.new()
var _groves := FastNoiseLite.new()


func _init(p_course: Course) -> void:
	course = p_course
	_hills.seed = course.trail_seed & 0x7fffffff
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = 1.0 / 46.0
	_hills.fractal_octaves = 3
	_groves.seed = _hills.seed + 1
	_groves.frequency = 1.0 / 70.0


## Work items to run in order. Each one is short enough for one frame.
func build_steps() -> Array[Callable]:
	return [_build_base, _stamp_trail, _find_chunks, _shape_chunks, _plant_trees, _plant_far_trees, _index_colliders]


func build() -> void:
	for step in build_steps():
		step.call()


## Ground height at a plan position. Matches the triangles of the ground mesh.
func height_at(p: Vector2) -> float:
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
	coarse_heights.resize(coarse_width * coarse_depth)
	for z in coarse_depth:
		for x in coarse_width:
			var px := origin.x + x * COARSE
			var pz := origin.y + z * COARSE
			var total := 0.0
			var weight := 0.0
			for a in anchors:
				var dx := a.x - px
				var dz := a.z - pz
				var w := 1.0 / (dx * dx + dz * dz + 900.0)
				w *= w
				total += a.y * w
				weight += w
			coarse_heights[z * coarse_width + x] = total / weight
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


## Records, for each vertex near the trail, how far it is from the centerline.
func _stamp_trail() -> void:
	laterals.resize(width * depth)
	laterals.fill(FAR_LATERAL)
	alongs.resize(width * depth)
	_near.resize(width * depth)
	_near.fill(STAMP * STAMP)
	var reach := int(STAMP / CELL)
	for i in range(0, course.points.size(), 2):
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
				if d < _near[k]:
					_near[k] = d
					laterals[k] = dx * right.x + dz * right.y
					alongs[k] = i + dx * forward.x + dz * forward.y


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
	for chunk in chunks:
		for z in range(chunk.y * CHUNK, (chunk.y + 1) * CHUNK):
			for x in range(chunk.x * CHUNK, (chunk.x + 1) * CHUNK):
				var k := z * width + x
				var wild := heights[k] + 1.4 + _hills.get_noise_2d(x * CELL, z * CELL) * 4.2
				var side := laterals[k]
				if side >= FAR_LATERAL:
					heights[k] = wild
					continue
				var s := alongs[k]
				var off := sqrt(_near[k])
				var half := course.half_width_at(s)
				# Turns are banked: the outside edge sits higher.
				var bank := clampf(side * course.curvature_at(s) * 2.2, -0.55, 0.55)
				var bed := course.height_at(s) + bank
				# Snow pushed off the trail makes a low shoulder.
				bed += 0.34 * smoothstep(half - 0.4, half + 1.6, off)
				heights[k] = lerpf(bed, wild, smoothstep(half + 1.5, minf(half + 13.0, STAMP - 0.5), off))


func _plant_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.trail_seed, "trees"])
	const SPACING := 4.8
	var across := int(CHUNK * CELL / SPACING)
	for chunk in chunks:
		var list: Array[Dictionary] = []
		var corner := origin + Vector2(chunk) * CHUNK * CELL
		for z in across:
			for x in across:
				var p := corner + Vector2(x + rng.randf(), z + rng.randf()) * SPACING
				var size := rng.randf_range(0.65, 1.25)
				var turn := rng.randf() * TAU
				var variant := rng.randi() % 3
				var keep := rng.randf()
				var g := Vector2i(((p - origin) / CELL).round())
				var k := g.y * width + g.x
				var side := laterals[k]
				var density := 0.68 + _groves.get_noise_2d(p.x, p.y) * 0.9
				if side < FAR_LATERAL:
					var off := sqrt(_near[k])
					var half := course.half_width_at(alongs[k])
					var clear := 9.0 if course.surface_at(alongs[k]) == Course.Surface.ICE else 2.3
					if off < half + clear:
						continue
					# Trees crowd the trail edge so that speed reads clearly.
					density += 0.18
					if off < half + 7.0:
						size *= 0.8
				if keep > density:
					continue
				list.append({"position": to_world(p, -0.15), "scale": size, "turn": turn, "variant": variant, "s": alongs[k], "near": side < FAR_LATERAL})
		trees[chunk] = list


## Sparse trees past the detailed land, to close the horizon.
func _plant_far_trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.trail_seed, "far trees"])
	var detailed := {}
	for chunk in chunks:
		detailed[chunk] = true
	for z in coarse_depth - 1:
		for x in coarse_width - 1:
			for n in 5:
				var at := Vector2(x + rng.randf(), z + rng.randf())
				var chunk := Vector2i((at * COARSE / (CHUNK * CELL)).floor())
				if detailed.has(chunk):
					continue
				far_trees.append(to_world(origin + at * COARSE, -2.6))


func _index_colliders() -> void:
	for obstacle in course.obstacles:
		_add_collider(obstacle)
	for chunk: Vector2i in trees:
		for tree: Dictionary in trees[chunk]:
			if tree["near"]:
				var p := Vector2(tree["position"].x, tree["position"].z)
				_add_collider({"kind": Course.Obstacle.ROCK, "s": tree["s"], "a": p, "b": p, "radius": 0.3 * tree["scale"]})
	_near.clear()


func _add_collider(item: Dictionary) -> void:
	var bucket := int(item["s"] / BUCKET)
	for i in range(bucket - 1, bucket + 2):
		if not _buckets.has(i):
			_buckets[i] = []
		_buckets[i].append(item)
