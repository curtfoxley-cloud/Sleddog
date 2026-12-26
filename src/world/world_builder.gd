class_name WorldBuilder
extends Node3D
## Turns a Course and its Terrain into meshes: ground, trees, obstacles, gates,
## trail markers, and mountains.

const NEAR_TREES := 105.0
const PHONE_NEAR_TREES := 88.0
const FAR_TREES := 420.0
const SPRUCE := Color("24483d")
const SPRUCE_LIGHT := Color("3d6a56")
const SNOW := Color("f3f8ff")
const ROCK := Color("5b626d")
const BARK := Color("4b382b")
const ORANGE := Color("ff6a1f")

var terrain: Terrain
var course: Course
var _ground: ShaderMaterial
var _noise: NoiseTexture2D
var _rule: Dictionary
var _sky: Atmosphere
var _signs: StandardMaterial3D
## Where detailed trees give way to simple ones, and where the air hides everything.
var _near_trees := NEAR_TREES
var _sight := FAR_TREES


func _init(p_terrain: Terrain, noise: NoiseTexture2D, sky: Atmosphere) -> void:
	terrain = p_terrain
	course = terrain.course
	_noise = noise
	_sky = sky
	_rule = Regions.rule(course.region)
	if Graphics.phone():
		_near_trees = PHONE_NEAR_TREES
	# Fog leaves about 1% of a thing at this distance. Tiles are measured from their
	# middle, so add half of one.
	_sight = minf(FAR_TREES, 4.4 / course.conditions.kind()["fog"] + 46.0)
	# Trail markers reflect a little, so that they show at night and in a storm.
	_signs = MeshKit.painted().duplicate()
	if course.conditions.hard_to_see():
		_signs.emission_enabled = true
		_signs.emission = Color(0.5, 0.2, 0.06)
		_signs.emission_energy_multiplier = 0.9
	_ground = ShaderMaterial.new()
	_ground.shader = preload("res://shaders/snow_ground.gdshader")
	_ground.set_shader_parameter("noise", _noise)
	_ground.set_shader_parameter("cover", smoothstep(0.05, 0.6, course.conditions.soft) * 1.0)
	_ground.set_shader_parameter("glaze", 1.0 if course.conditions.weather == &"freezing_rain" else 0.0)


func build_steps() -> Array[Callable]:
	var steps: Array[Callable] = [_build_far_ground, _build_mountains]
	const BATCH := 12
	for i in range(0, terrain.chunks.size(), BATCH):
		steps.append(_build_chunks.bind(terrain.chunks.slice(i, i + BATCH)))
	if terrain.sea_level > -INF:
		steps.append(_build_sea)
	steps.append(_build_trees)
	steps.append(_build_obstacles)
	steps.append(_build_trailside)
	return steps


# --- Ground -----------------------------------------------------------------

func _build_chunks(batch: Array[Vector2i]) -> void:
	for chunk in batch:
		_build_chunk(chunk)


func _build_chunk(chunk: Vector2i) -> void:
	const N := Terrain.CHUNK
	const CELL := Terrain.CELL
	var side := N + 1
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	vertices.resize(side * side)
	normals.resize(side * side)
	uvs.resize(side * side)
	colors.resize(side * side)
	var corner := terrain.origin + Vector2(chunk) * N * CELL
	var w := terrain.width
	var h := terrain.heights
	var i := 0
	for z in side:
		var gz := chunk.y * N + z
		for x in side:
			var gx := chunk.x * N + x
			var k := gz * w + gx
			vertices[i] = Vector3(x * CELL, h[k], z * CELL)
			var dx := h[mini(k + 1, h.size() - 1)] - h[maxi(k - 1, 0)]
			var dz := h[mini(k + w, h.size() - 1)] - h[maxi(k - w, 0)]
			normals[i] = Vector3(-dx, CELL * 2.0, -dz).normalized()
			var s := terrain.alongs[k]
			uvs[i] = Vector2(terrain.laterals[k], s)
			var lateral := terrain.laterals[k]
			if lateral < Terrain.FAR_LATERAL:
				var at := clampi(int(s), 0, course.points.size() - 1)
				var half := course.half_widths[at]
				var ice := terrain.ices[k]
				var loose := 0.0
				var off := absf(lateral)
				if off < maxf(half, course.clearings[at] - 4.0) + 3.0:
					var surface := course.surface_at(s, lateral)
					ice = maxf(ice, 1.0 if surface == Course.Surface.ICE else 0.0)
					loose = 1.0 if surface == Course.Surface.SOFT else 0.0
				# The land under a bridge has no trail on it.
				if off < half + 3.0 and h[k] < course.height_at(s) - 0.7:
					half = 0.0
				colors[i] = Color(half / 25.0, ice, loose, course.islands[at] / 25.0)
			else:
				colors[i] = Color(0.0, terrain.ices[k], 0.0, 0.0)
			i += 1
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = _grid_indices(side, side)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _ground)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = Vector3(corner.x, 0, corner.y)
	instance.visibility_range_end = _sight
	add_child(instance)


static var _index_cache := {}

## The diagonal runs from (x+1, z) to (x, z+1). Terrain.height_at relies on it.
static func _grid_indices(columns: int, rows: int) -> PackedInt32Array:
	var key := Vector2i(columns, rows)
	if _index_cache.has(key):
		return _index_cache[key]
	var out := PackedInt32Array()
	for z in rows - 1:
		for x in columns - 1:
			var a := z * columns + x
			out.append_array([a, a + 1, a + columns, a + 1, a + columns + 1, a + columns])
	_index_cache[key] = out
	return out


## Low-detail land that fills the view past the corridor. It sits a little lower
## than the detailed ground so that it never shows through.
func _build_far_ground() -> void:
	var w := terrain.coarse_width
	var d := terrain.coarse_depth
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var h := terrain.coarse_heights
	for z in d:
		for x in w:
			var k := z * w + x
			vertices.append(Vector3(terrain.origin.x + x * Terrain.COARSE, h[k] - 2.4, terrain.origin.y + z * Terrain.COARSE))
			var dx := h[z * w + mini(x + 1, w - 1)] - h[z * w + maxi(x - 1, 0)]
			var dz := h[mini(z + 1, d - 1) * w + x] - h[maxi(z - 1, 0) * w + x]
			normals.append(Vector3(-dx, Terrain.COARSE * 2.0, -dz).normalized())
			uvs.append(Vector2(Terrain.FAR_LATERAL, 0))
			colors.append(Color(0.4, 0, 0))
	# The outer ring reaches far out and down, so open country has a horizon.
	var middle := terrain.origin + Vector2(w - 1, d - 1) * Terrain.COARSE * 0.5
	for z in d:
		for x in w:
			if x == 0 or z == 0 or x == w - 1 or z == d - 1:
				var k := z * w + x
				var out := (Vector2(vertices[k].x, vertices[k].z) - middle).normalized() * 1500.0
				vertices[k] += Vector3(out.x, -14.0, out.y)
				normals[k] = Vector3.UP
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = _grid_indices(w, d)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _ground)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## Two ridgelines that travel with the camera. See Race for the follow.
func _build_mountains() -> void:
	# Nothing that far away shows in a blizzard or thick fog.
	if course.conditions.kind()["fog"] > 0.02:
		return
	add_child(mountains(course.trail_seed, _sky.ridge_material(), _rule["peaks"], _rule["haze"]))


static func mountains(ridge_seed: int, material: Material, peaks := 1.0, haze_tone := Color("a3b8d6")) -> Node3D:
	var ridge := FastNoiseLite.new()
	ridge.seed = ridge_seed + 9
	ridge.fractal_octaves = 3
	ridge.frequency = 0.8
	var root := Node3D.new()
	root.name = "Mountains"
	for layer in 2:
		var radius := 1500.0 - layer * 420.0
		var kit := MeshKit.new()
		var haze: Color = haze_tone if layer == 0 else haze_tone.darkened(0.12)
		var shade: Color = [Color("93a9cc"), Color("7490b8")][layer]
		var lit: Color = [Color("f0dcd6"), Color("cfd8ea")][layer]
		const SPAN := 300
		var tops := PackedFloat32Array()
		for i in SPAN:
			var a := TAU * i / SPAN
			var ridged := 1.0 - absf(ridge.get_noise_3d(cos(a) * 3.0, sin(a) * 3.0, layer * 7.0)) * 2.4
			tops.append([30.0, 10.0][layer] + ([210.0, 105.0][layer] * peaks * maxf(ridged, 0.12)))
		for i in SPAN:
			var a0 := TAU * i / SPAN
			var a1 := TAU * (i + 1) / SPAN
			var p0 := Vector3(cos(a0), 0, sin(a0)) * radius
			var p1 := Vector3(cos(a1), 0, sin(a1)) * radius
			var h0 := tops[i]
			var h1 := tops[(i + 1) % SPAN]
			var t0 := p0 + Vector3.UP * h0
			var t1 := p1 + Vector3.UP * h1
			var normal := -(p0 + p1).normalized()
			# Slopes that fall away to one side catch the low sun.
			var glow0 := shade.lerp(lit, smoothstep(-0.8, 0.8, (tops[i - 1] - h1) / (t0.distance_to(t1) * 2.0)))
			var glow1 := shade.lerp(lit, smoothstep(-0.8, 0.8, (h0 - tops[(i + 2) % SPAN]) / (t0.distance_to(t1) * 2.0)))
			var foot0 := p0 + Vector3.DOWN * 160.0
			var foot1 := p1 + Vector3.DOWN * 160.0
			kit.triangle(t0, t1, foot1, [glow0, glow1, haze], normal)
			kit.triangle(t0, foot1, foot0, [glow0, haze, haze], normal)
		var instance := MeshInstance3D.new()
		instance.mesh = kit.build(material)
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(instance)
	return root


# --- Trees ------------------------------------------------------------------

func _build_trees() -> void:
	var kinds: Array = _rule["mix"].keys()
	var load := smoothstep(0.1, 0.5, course.conditions.soft) * 0.8
	var near := {}
	var far := {}
	for kind: StringName in kinds:
		near[kind] = range(3).map(func(variant: int) -> ArrayMesh: return Flora.snowed(Flora.near(kind, variant), load))
		far[kind] = Flora.snowed(Flora.far(kind), load)
	for chunk: Vector2i in terrain.trees:
		var center := terrain.origin + (Vector2(chunk) + Vector2(0.5, 0.5)) * Terrain.CHUNK * Terrain.CELL
		var anchor := terrain.to_world(center)
		for kind: StringName in kinds:
			var by_variant := [[], [], []]
			var all := []
			for tree: Dictionary in terrain.trees[chunk]:
				if tree["kind"] != kind:
					continue
				var size: float = tree["scale"]
				var basis := Basis(Vector3.UP, tree["turn"]).scaled(Vector3(size, size * (0.9 + 0.12 * tree["variant"]), size))
				var pose := Transform3D(basis, tree["position"] - anchor)
				by_variant[tree["variant"]].append(pose)
				all.append(pose)
			for variant in 3:
				var instance := _scatter(near[kind][variant], by_variant[variant], anchor)
				if instance:
					instance.visibility_range_end = _near_trees
			var distant := _scatter(far[kind], all, anchor)
			if distant:
				distant.visibility_range_begin = _near_trees
				distant.visibility_range_end = _sight
				distant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Horizon trees go in square tiles so that whole tiles can be culled.
	var tiles := {}
	for i in terrain.far_trees.size():
		var p := terrain.far_trees[i]
		var tile := Vector2i(floori(p.x / 192.0), floori(p.z / 192.0))
		if not tiles.has(tile):
			tiles[tile] = []
		var size: float = (0.8 + 0.5 * fposmod(i * 0.618, 1.0)) * _rule["tall"] * (Terrain.SCRUB if _rule["mix"].has(&"scrub") else 1.0)
		tiles[tile].append(Transform3D(Basis(Vector3.UP, i).scaled(Vector3.ONE * size), p))
	for tile: Vector2i in tiles:
		var anchor: Vector3 = tiles[tile][0].origin
		var poses := []
		for pose: Transform3D in tiles[tile]:
			poses.append(Transform3D(pose.basis, pose.origin - anchor))
		var instance := _scatter(far[kinds[0]], poses, anchor)
		instance.visibility_range_end = FAR_TREES + 150.0 if _sight >= FAR_TREES else _sight + 90.0
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _scatter(mesh: Mesh, poses: Array, anchor: Vector3) -> MultiMeshInstance3D:
	if poses.is_empty():
		return null
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = mesh
	multi.instance_count = poses.size()
	for i in poses.size():
		multi.set_instance_transform(i, poses[i])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multi
	instance.position = anchor
	add_child(instance)
	return instance


## A spruce made of drooping boughs. Snow lies on the upper side of each tier.
static func spruce(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + variant
	var kit := MeshKit.new()
	var tall: float = [8.5, 10.5, 7.0][variant]
	var wide: float = [1.75, 1.7, 1.9][variant]
	kit.loft([[Vector3(0, -0.3, 0), 0.2, 0.2], [Vector3(0, tall * 0.4, 0), 0.12, 0.12], [Vector3(0, tall * 0.97, 0), 0.02, 0.02]], 5, BARK, Vector3.FORWARD)
	const TIERS := 7
	const POINTS := 9
	for tier in TIERS:
		var t := float(tier) / (TIERS - 1)
		var y := lerpf(tall * 0.13, tall * 0.88, t)
		var radius := lerpf(wide, 0.28, pow(t, 0.85))
		var peak := Vector3(rng.randf_range(-0.05, 0.05), y + lerpf(tall * 0.2, tall * 0.13, t), 0)
		var twist := rng.randf() * TAU
		var rim := []
		for i in POINTS * 2:
			var a := twist + TAU * i / (POINTS * 2)
			var tip := i % 2 == 0
			var r := radius * (rng.randf_range(0.86, 1.12) if tip else 0.66)
			rim.append(Vector3(cos(a) * r, y - (0.26 * radius if tip else 0.0), sin(a) * r))
		var load := rng.randf_range(0.55, 0.95)
		for i in POINTS * 2:
			var a: Vector3 = rim[i]
			var b: Vector3 = rim[(i + 1) % (POINTS * 2)]
			var mid := (a + b) * 0.5
			var shelf := peak.lerp(mid, 0.55)
			var normal := (Vector3(mid.x, 0, mid.z).normalized() + Vector3.UP * 0.7).normalized()
			var snow := SPRUCE_LIGHT.lerp(SNOW, load * rng.randf_range(0.65, 1.0))
			var tint_a := SPRUCE.lerp(SPRUCE_LIGHT, rng.randf()).lerp(SNOW, 0.32 if i % 2 == 0 else 0.0)
			var tint_b := SPRUCE.lerp(SPRUCE_LIGHT, rng.randf()).lerp(SNOW, 0.0 if i % 2 == 0 else 0.32)
			kit.triangle(peak, shelf + (a - mid) * 0.55, shelf + (b - mid) * 0.55, [SPRUCE, snow, snow], normal)
			kit.quad_blend(shelf + (a - mid) * 0.55, shelf + (b - mid) * 0.55, b, a, normal, [snow, snow, tint_b, tint_a])
			# Dark underside.
			kit.triangle(a, b, Vector3(0, y + 0.1, 0), [SPRUCE * 0.7, SPRUCE * 0.7, SPRUCE * 0.4], Vector3.DOWN)
	return kit.build()


static func far_spruce() -> ArrayMesh:
	var kit := MeshKit.new()
	for tier in 3:
		var y := 0.8 + tier * 2.5
		var radius := 1.75 - tier * 0.45
		var peak := Vector3(0, y + 3.6 - tier * 0.2, 0)
		for i in 5:
			var a := TAU * i / 5.0 + tier
			var b := TAU * (i + 1) / 5.0 + tier
			var pa := Vector3(cos(a) * radius, y, sin(a) * radius)
			var pb := Vector3(cos(b) * radius, y, sin(b) * radius)
			var normal := ((pa + pb).normalized() + Vector3.UP * 0.7).normalized()
			var low := SPRUCE.lerp(SNOW, 0.18)
			kit.triangle(peak, pa, pb, [SPRUCE_LIGHT.lerp(SNOW, 0.6), low, low], normal)
	return kit.build()


# --- Obstacles --------------------------------------------------------------

func _build_obstacles() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.trail_seed, "obstacle meshes"])
	for item in course.obstacles:
		match item["kind"]:
			Course.Obstacle.ROCK when item["look"] == &"ice":
				_place(Landmarks.ice_block(item["radius"], rng), terrain.to_world(item["a"], -0.1))
			Course.Obstacle.ROCK: _add_rock(item, rng)
			Course.Obstacle.LOG: _add_log(item, rng)
			Course.Obstacle.DRIFT: _add_drift(item)
			Course.Obstacle.THIN_ICE: _add_thin_ice(item, rng)
			Course.Obstacle.CRACK:
				var from := terrain.to_world(item["a"], 0.05)
				_place(Landmarks.crack(terrain.to_world(item["b"], 0.05) - from, rng), from)


func _place(mesh: Mesh, at: Vector3, turn := 0.0) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	instance.rotation.y = turn
	instance.visibility_range_end = 260.0
	add_child(instance)
	return instance


## Dark rock with a cap of snow. The dark sides are what a player spots early.
func _add_rock(item: Dictionary, rng: RandomNumberGenerator) -> void:
	var radius: float = item["radius"]
	var lumps := FastNoiseLite.new()
	lumps.seed = rng.randi() & 0xffff
	lumps.frequency = 0.9
	var paint := func(_t: float, normal: Vector3) -> Color:
		return ROCK.darkened(0.25 * maxf(-normal.y, 0.0)).lerp(SNOW, smoothstep(0.62, 0.8, normal.y))
	var rings := []
	for i in 8:
		var a := PI * i / 7.0
		var bulge := 1.0 + lumps.get_noise_2d(i * 0.8, 3.0) * 0.45
		rings.append([Vector3(lumps.get_noise_1d(i) * 0.2 * radius, radius * 0.35, cos(a) * radius), sin(a) * radius * bulge, sin(a) * radius * 0.95 * bulge])
	_place(MeshKit.new().loft(rings, 9, paint).build(), terrain.to_world(item["a"], -0.05), rng.randf() * TAU)


func _add_log(item: Dictionary, rng: RandomNumberGenerator) -> void:
	var a: Vector3 = terrain.to_world(item["a"], 0.24)
	var b: Vector3 = terrain.to_world(item["b"], 0.5)
	var along := b - a
	var kit := MeshKit.new()
	var bark := func(_t: float, normal: Vector3) -> Color:
		return BARK.lerp(Color("6d5340"), 0.5 + 0.5 * normal.x).lerp(SNOW, smoothstep(0.7, 0.86, normal.y))
	kit.loft([[Vector3.ZERO, 0.02, 0.02], [along * 0.001, 0.17, 0.17], [along * 0.5, 0.21, 0.21], [along, 0.26, 0.26], [along * 1.001, 0.02, 0.02]], 9, bark)
	# Broken branches with a few needles left.
	for i in 7:
		var at := along * rng.randf_range(0.08, 0.95)
		var out := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.25, 1.0), rng.randf_range(-1, 1)).normalized()
		var reach := rng.randf_range(0.35, 0.8)
		kit.rod(at, at + out * reach, 0.028, BARK, 4)
		kit.loft([[at + out * reach * 0.4, 0.02, 0.02], [at + out * reach * 0.7, 0.13, 0.1], [at + out * reach * 1.25, 0.01, 0.01]], 5, SPRUCE)
	_place(kit.build(), a)


func _add_drift(item: Dictionary) -> void:
	var radius: float = item["radius"]
	var kit := MeshKit.new()
	kit.ball(Vector3.ZERO, Vector3(radius * 1.05, 0.5, radius * 1.2), func(_t: float, n: Vector3) -> Color: return Color("b9cdea").lerp(Color("ffffff"), smoothstep(0.1, 0.8, n.y)), 9, 14)
	_place(kit.build(), terrain.to_world(item["a"], -0.06), course.yaw_at(item["s"]))


func _add_thin_ice(item: Dictionary, rng: RandomNumberGenerator) -> void:
	_place(Landmarks.thin_ice(item["radius"], rng), terrain.to_world(item["a"], 0.05))
	# The stakes stand past the patch, so a player sees them over the dark ice.
	var past: float = item["s"] + item["radius"] * 0.6
	var stakes := _place(Landmarks.warning(), terrain.to_world(course.offset_point(past, item["lateral"])), course.yaw_at(past))
	stakes.set_surface_override_material(0, _signs)


# --- Trailside --------------------------------------------------------------

func _build_trailside() -> void:
	_add_gate(course.start_s + 7.0, "START", Color("23527a"))
	_add_gate(course.finish_s, "FINISH", Color("c8372d"))
	# Lath markers line both edges. Orange tops read against snow.
	var stake := MeshKit.new()
	stake.box(Vector3(0, 0.5, 0), Vector3(0.05, 1.1, 0.03), WorldBuilder.BARK.lightened(0.35))
	stake.box(Vector3(0, 0.98, 0), Vector3(0.07, 0.24, 0.05), ORANGE)
	var stakes := []
	var s := 8.0
	# Crews set the stakes closer together where the trail is hard to see.
	var step := 10.0 if course.conditions.hard_to_see() or _rule["trees"] < 0.0 else 16.0
	while s < course.length() - 5.0:
		var offsets := [course.half_width_at(s) + 0.75]
		var island := course.islands[int(s)]
		if island > 1.6:
			offsets.append(island - 0.5)
		for bridge in course.bridges:
			if s > bridge["start"] - 9.0 and s < bridge["start"] + bridge["length"] + 9.0:
				offsets.clear()
		for offset: float in offsets:
			for side: float in [-1.0, 1.0]:
				stakes.append(Transform3D(Basis(Vector3.UP, course.yaw_at(s)), terrain.to_world(course.offset_point(s, side * offset))))
		s += step
	var groups := {}
	for pose: Transform3D in stakes:
		var tile := Vector2i(floori(pose.origin.x / 128.0), floori(pose.origin.z / 128.0))
		if not groups.has(tile):
			groups[tile] = []
		groups[tile].append(pose)
	var mesh := stake.build(_signs)
	for tile: Vector2i in groups:
		var anchor: Vector3 = groups[tile][0].origin
		var poses: Array = groups[tile].map(func(pose: Transform3D) -> Transform3D: return Transform3D(pose.basis, pose.origin - anchor))
		_scatter(mesh, poses, anchor).visibility_range_end = 220.0
	for turn in course.turns:
		_add_turn_signs(turn)
	for fork in course.forks:
		_add_route_signs(fork)
	for bridge in course.bridges:
		_add_bridge(bridge)
	_add_cabins()
	_add_landmarks()


## Boards at the tip of an island. They name the surface of each route.
func _add_route_signs(fork: Dictionary) -> void:
	var s: float = fork["start"]
	while course.islands[int(s)] < 1.2:
		s += 1.0
	for side: float in [-1.0, 1.0]:
		var icy: bool = side == fork["ice_side"]
		var kit := MeshKit.new()
		kit.box(Vector3(0, 0.9, 0.04), Vector3(0.09, 2.2, 0.06), BARK)
		kit.box(Vector3(side * 0.62, 1.75, 0), Vector3(1.35, 0.56, 0.05), Color("2f7fa8") if icy else ORANGE)
		kit.triangle(Vector3(side * 1.29, 2.03, 0.02), Vector3(side * 1.29, 1.47, 0.02), Vector3(side * 1.72, 1.75, 0.02), [Color("2f7fa8") if icy else ORANGE, Color("2f7fa8") if icy else ORANGE, Color("2f7fa8") if icy else ORANGE], Vector3.BACK)
		var board := _place(kit.build(_signs if not icy else null), terrain.to_world(course.offset_point(s + 3.0, side * 0.12)), course.yaw_at(s))
		var label := Label3D.new()
		label.text = "ICE" if icy else "TRAIL"
		label.font = preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
		label.font_size = 96
		label.pixel_size = 0.0045
		label.outline_size = 0
		label.position = Vector3(side * 0.66, 1.75, 0.06)
		label.modulate = Color("fdfaf2") if icy else Color("16181d")
		board.add_child(label)


func _add_bridge(bridge: Dictionary) -> void:
	var middle: float = bridge["start"] + bridge["length"] * 0.5
	var p := course.point_at(middle)
	var pose := Transform3D(Basis(Vector3.UP, course.yaw_at(middle)), Vector3(p.x, course.height_at(middle), p.y))
	var rails := []
	for side: float in [-1.0, 1.0]:
		var posts := []
		var from: float = bridge["start"] - 7.0
		var to: float = bridge["start"] + bridge["length"] + 7.0
		var count := roundi((to - from) / 2.4)
		for i in count + 1:
			var s := lerpf(from, to, float(i) / count)
			var post := terrain.rail_point(bridge, s, side)
			var on_deck: bool = s > bridge["start"] and s < bridge["start"] + bridge["length"]
			var y := course.height_at(s) if on_deck else terrain.land_at(post)
			posts.append(pose.affine_inverse() * Vector3(post.x, y, post.y))
		rails.append(posts)
	var drop := 5.0
	for channel in course.channels:
		if absf(channel["s"] - middle) < 5.0:
			drop = channel["depth"]
	var body := _place(Landmarks.bridge(bridge["length"], course.half_width_at(middle), drop, rails), pose.origin, course.yaw_at(middle))
	body.visibility_range_end = _sight


## Cairns on open ground and log piles by the logging roads.
func _add_landmarks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.trail_seed, "landmarks"])
	for segment in course.segments:
		var kind: StringName = segment["kind"]
		if kind not in [&"tundra", &"pass", &"road"]:
			continue
		var t := rng.randf_range(0.2, 0.4)
		while t < 0.9:
			var s: float = segment["start"] + segment["length"] * t
			var side := 1.0 if rng.randf() < 0.5 else -1.0
			var road := kind == &"road"
			var p := course.offset_point(s, side * (course.half_width_at(s) + (4.2 if road else 2.6)))
			_place(Landmarks.log_pile() if road else Landmarks.cairn(rng), terrain.to_world(p, -0.08), course.yaw_at(s) + (0.0 if road else rng.randf() * TAU))
			t += rng.randf_range(0.3, 0.5)


## Open water to the horizon, with ice floes near the shore.
func _build_sea() -> void:
	var middle := terrain.origin + Vector2(terrain.width, terrain.depth) * Terrain.CELL * 0.5
	var sheet := PlaneMesh.new()
	sheet.size = Vector2(5200, 5200)
	sheet.subdivide_width = 24
	sheet.subdivide_depth = 24
	var water := ShaderMaterial.new()
	water.shader = preload("res://shaders/sea.gdshader")
	water.set_shader_parameter("noise", _noise)
	if course.conditions.time == &"night":
		water.set_shader_parameter("skim", Color(0.3, 0.38, 0.5))
	sheet.material = water
	var sea := MeshInstance3D.new()
	sea.mesh = sheet
	sea.position = Vector3(middle.x, terrain.sea_level, middle.y)
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sea)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.trail_seed, "floes"])
	var poses := []
	for i in 700:
		var p := terrain.origin + Vector2(rng.randf() * terrain.width, rng.randf() * terrain.depth) * Terrain.CELL
		if terrain.land_at(p) < terrain.sea_level - 1.0:
			var size := rng.randf_range(1.5, 7.0)
			poses.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, 2.0, size * rng.randf_range(0.6, 1.0))), Vector3(p.x, terrain.sea_level, p.y)))
	var floes := _scatter(Landmarks.floe(rng), poses, Vector3.ZERO)
	if floes:
		floes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Chevron boards on the outside of a sharp turn. They face the oncoming team.
func _add_turn_signs(bend: Dictionary) -> void:
	var left: bool = bend["turn"] > 0.0
	var kit := MeshKit.new()
	kit.box(Vector3(0, 0.6, 0.03), Vector3(0.07, 1.5, 0.05), BARK)
	kit.box(Vector3(0, 1.35, 0), Vector3(0.95, 0.62, 0.04), ORANGE)
	var d := -1.0 if left else 1.0
	for x: float in [-0.2, 0.14]:
		for y: float in [-1.0, 1.0]:
			var tip := Vector3(d * (x + 0.22), 1.35, 0.03)
			var tail := Vector3(d * (x - 0.02), 1.35 + y * 0.22, 0.03)
			kit.quad(tip, tip + Vector3(-d * 0.14, 0, 0), tail + Vector3(-d * 0.14, 0, 0), tail, Vector3.BACK, Color("16181d"))
	var mesh := kit.build(_signs)
	var outside := 1.0 if left else -1.0
	var count := maxi(int(bend["length"] * 0.7 / 11.0), 2)
	for i in count:
		var s: float = bend["start"] + bend["length"] * lerpf(0.15, 0.85, float(i) / (count - 1))
		var p := course.offset_point(s, outside * (course.half_width_at(s) + 1.9))
		var approach := course.point_at(maxf(s - 16.0, 0.0))
		var to := approach - p
		_place(mesh, terrain.to_world(p), atan2(to.x, to.y))


func _add_gate(s: float, text: String, color: Color) -> void:
	var half := course.half_width_at(s) + 0.9
	var kit := MeshKit.new()
	for x: float in [-half, half]:
		kit.rod(Vector3(x, -0.5, 0), Vector3(x, 4.3, 0), 0.13, BARK, 7)
		kit.ball(Vector3(x, 4.33, 0), Vector3(0.2, 0.1, 0.2), SNOW, 4, 8)
	kit.box(Vector3(0, 3.75, 0), Vector3(half * 2.0 - 0.1, 0.95, 0.07), color)
	kit.box(Vector3(0, 4.26, 0), Vector3(half * 2.0 - 0.2, 0.09, 0.13), SNOW)
	var p := course.point_at(s)
	var gate := _place(kit.build(), Vector3(p.x, course.height_at(s), p.y), course.yaw_at(s))
	var label := Label3D.new()
	label.text = text
	label.font = preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	label.font_size = 128
	label.pixel_size = 0.0062
	label.outline_size = 0
	label.position = Vector3(0, 3.75, 0.05)
	label.modulate = Color("fdfaf2")
	gate.add_child(label)
	# Pennants beside the gate.
	var flags := MeshKit.new()
	for i in 5:
		for side: float in [-1.0, 1.0]:
			var at := Vector3(side * (half + 0.4), 0, 3.0 + i * 3.2)
			flags.rod(at + Vector3(0, -0.4, 0), at + Vector3(0, 2.0, 0), 0.025, BARK, 4)
			var tint := color if i % 2 == 0 else Color("e0a43c")
			for face: float in [-1.0, 1.0]:
				flags.triangle(at + Vector3(0, 2.0, 0), at + Vector3(0, 1.5, 0), at + Vector3(side * 0.7, 1.75, 0.1), [tint, tint, tint], Vector3(0, 0, face))
	var row := _place(flags.build(), Vector3.ZERO)
	row.reparent(gate, false)


## A few lit cabins set back from straight parts of the trail, and whole settlements.
func _add_cabins() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([course.trail_seed, "cabins"])
	var spots: Array[Vector2] = []
	for s: float in [course.start_s - 12.0, course.finish_s + 16.0]:
		spots.append(Vector2(s, 1.0 if rng.randf() < 0.5 else -1.0))
	for segment in course.segments:
		if segment["kind"] in [&"straight", &"narrows"] and segment["start"] > 300.0 and spots.size() < 5 and rng.randf() < 0.6:
			spots.append(Vector2(segment["start"] + segment["length"] * 0.6, 1.0 if rng.randf() < 0.5 else -1.0))
	var lived_in := cabin()
	for spot in spots:
		_add_cabin(lived_in, spot.x, spot.y, true, rng)
	var empty := cabin(true)
	for segment in course.segments:
		if segment["kind"] != &"settlement":
			continue
		# Some of these places were left behind long ago.
		var abandoned := rng.randf() < 0.4
		var s: float = segment["start"] + 14.0
		while s < segment["start"] + segment["length"] - 8.0:
			for side: float in [-1.0, 1.0]:
				if rng.randf() < 0.85:
					var dark := abandoned or rng.randf() < 0.4
					_add_cabin(empty if dark else lived_in, s + rng.randf_range(-3.0, 3.0), side, not dark, rng)
			s += 17.0


func _add_cabin(mesh: Mesh, s: float, side: float, lit: bool, rng: RandomNumberGenerator) -> void:
	var p := course.offset_point(s, side * (course.half_width_at(s) + 6.4))
	var to := course.point_at(s) - p
	_place(mesh, terrain.to_world(p, -0.15), atan2(to.x, to.y) + rng.randf_range(-0.3, 0.3))
	if not lit:
		return
	var light := OmniLight3D.new()
	light.position = terrain.to_world(p.lerp(course.point_at(s), 0.42), 1.6)
	light.light_color = Color("ffb35c")
	light.light_energy = 1.2
	light.omni_range = 7.0
	light.distance_fade_enabled = true
	light.distance_fade_begin = 60.0
	add_child(light)


static func cabin(empty := false) -> ArrayMesh:
	var kit := MeshKit.new()
	var wall := Color("6b6660") if empty else Color("6e4a30")
	for row in 8:
		var y := 0.15 + row * 0.3
		var tint := wall.darkened(0.12 * (row % 2))
		for z: float in [-1.7, 1.7]:
			kit.rod(Vector3(-2.35, y, z), Vector3(2.35, y, z), 0.16, tint, 6)
		for x: float in [-2.1, 2.1]:
			kit.rod(Vector3(x, y + 0.1, -1.95), Vector3(x, y + 0.1, 1.95), 0.16, tint, 6)
	for side: float in [-1.0, 1.0]:
		var eave := Vector3(0, 2.35, side * 2.35)
		var ridge := Vector3(0, 3.75, 0)
		var normal := Vector3(0, 1.0, side * 0.6).normalized()
		var across := Vector3(2.7, 0, 0)
		# Thick snow on the roof.
		kit.quad(eave - across, eave + across, ridge + across, ridge - across, normal, SNOW)
		kit.quad(eave - across, eave + across, eave + across + Vector3.DOWN * 0.28, eave - across + Vector3.DOWN * 0.28, Vector3(0, 0, side), SNOW.darkened(0.08))
		kit.quad(eave - across + Vector3.DOWN * 0.28, eave + across + Vector3.DOWN * 0.28, ridge + across + Vector3.DOWN * 0.28, ridge - across + Vector3.DOWN * 0.28, -normal, BARK)
	for x: float in [-1.0, 1.0]:
		kit.triangle(Vector3(x * 2.2, 2.3, -1.9), Vector3(x * 2.2, 2.3, 1.9), Vector3(x * 2.2, 3.5, 0), [wall, wall, wall], Vector3(x, 0, 0))
	kit.box(Vector3(-1.1, 1.0, 1.84), Vector3(0.85, 1.75, 0.1), Color("5a534d") if empty else Color("8c2f26"))
	kit.box(Vector3(0.9, 1.4, 1.84), Vector3(1.05, 0.85, 0.1), BARK)
	kit.box(Vector3(0.9, 1.4, 1.88), Vector3(0.88, 0.68, 0.1), Color("1d232c") if empty else Color("ffd07a"))
	kit.box(Vector3(1.3, 3.6, -0.6), Vector3(0.5, 1.3, 0.5), ROCK)
	kit.box(Vector3(1.3, 4.3, -0.6), Vector3(0.58, 0.12, 0.58), SNOW)
	return kit.build()
