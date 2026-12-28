class_name Flora
extends RefCounted
## Tree meshes for each region. Every kind has three near shapes and one far shape.

const PINE := Color("2f5a41")
const PINE_LIGHT := Color("527a54")
const PINE_BARK := Color("7a4f38")
const BIRCH := Color("e6e1d6")
const BIRCH_DARK := Color("3a3230")


static func near(kind: StringName, variant: int) -> ArrayMesh:
	match kind:
		&"pine": return _pine(variant)
		&"birch": return _birch(variant)
	return WorldBuilder.spruce(variant)


static func far(kind: StringName) -> ArrayMesh:
	match kind:
		&"pine": return _far_pine()
		&"birch": return _far_birch()
	return WorldBuilder.far_spruce()


## Lays fresh snow on whatever faces up. It costs nothing to draw.
static func snowed(mesh: ArrayMesh, load: float) -> ArrayMesh:
	if load <= 0.0:
		return mesh
	var arrays := mesh.surface_get_arrays(0)
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in colors.size():
		colors[i] = colors[i].lerp(WorldBuilder.SNOW, load * smoothstep(-0.15, 0.55, normals[i].y))
	arrays[Mesh.ARRAY_COLOR] = colors
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, mesh.surface_get_material(0))
	return out


## A tall pine: a bare trunk below, and flat, snowy shelves of needles above.
static func _pine(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 70 + variant
	var kit := MeshKit.new()
	var tall: float = [12.5, 14.5, 10.5][variant]
	kit.loft([[Vector3(0, -0.3, 0), 0.26, 0.26], [Vector3(0, tall * 0.5, 0), 0.17, 0.17], [Vector3(0, tall * 0.97, 0), 0.04, 0.04]], 6, PINE_BARK, Vector3.FORWARD)
	var paint := func(_t: float, n: Vector3) -> Color:
		return PINE.darkened(0.35 * maxf(-n.y, 0.0)).lerp(PINE_LIGHT, clampf(n.y, 0.0, 1.0) * 0.5).lerp(WorldBuilder.SNOW, smoothstep(0.45, 0.85, n.y) * 0.85)
	const SHELVES := 9
	for i in SHELVES:
		var t := float(i) / (SHELVES - 1)
		var angle := i * 2.4 + rng.randf_range(-0.4, 0.4)
		var out := lerpf(1.45, 0.15, pow(t, 1.4)) * rng.randf_range(0.8, 1.15)
		var at := Vector3(cos(angle) * out, lerpf(tall * 0.42, tall * 0.97, t), sin(angle) * out)
		var wide := lerpf(1.35, 0.75, t) * rng.randf_range(0.85, 1.15)
		kit.rod(Vector3(0, at.y - 0.5, 0), at, 0.05, PINE_BARK, 3)
		kit.ball(at, Vector3(wide, 0.42 + 0.2 * t, wide * 0.9), paint, 3, 6)
	return kit.build()


static func _far_pine() -> ArrayMesh:
	var kit := MeshKit.new()
	_stem(kit, Vector3(0, -0.3, 0), Vector3(0, 9.0, 0), 0.2, PINE_BARK)
	# Shallow cones stand in for the shelves of needles.
	for each: Array in [[Vector3(0.4, 5.9, 0.2), 2.0], [Vector3(-0.4, 8.0, -0.3), 1.75], [Vector3(0.1, 10.1, 0.1), 1.25]]:
		var foot: Vector3 = each[0]
		var wide: float = each[1]
		for i in 5:
			var a := foot + Vector3(cos(TAU * i / 5.0), 0, sin(TAU * i / 5.0)) * wide
			var b := foot + Vector3(cos(TAU * (i + 1) / 5.0), 0, sin(TAU * (i + 1) / 5.0)) * wide
			var top := foot + Vector3.UP * 1.3
			kit.triangle(top, a, b, [PINE.lerp(WorldBuilder.SNOW, 0.6), PINE, PINE], ((a + b) * 0.5 - foot).normalized() + Vector3.UP)
			kit.triangle(foot + Vector3.DOWN * 0.35, a, b, [PINE * 0.6, PINE * 0.75, PINE * 0.75], Vector3.DOWN)
	return kit.build()


static func _birch(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90 + variant
	var kit := MeshKit.new()
	for stem in 1 + variant % 2:
		var lean := Vector3(rng.randf_range(-0.9, 0.9), 0, rng.randf_range(-0.9, 0.9))
		var tall := rng.randf_range(6.5, 8.5)
		var foot := Vector3(stem * 0.35, 0, 0)
		var rings := []
		for i in 9:
			var t := i / 8.0
			rings.append([foot + lean * t * t + Vector3(0, lerpf(-0.3, tall, t), 0), lerpf(0.12, 0.015, t), lerpf(0.12, 0.015, t)])
		kit.loft(rings, 5, func(t: float, _n: Vector3) -> Color: return BIRCH if int(t * 8.0 + 0.5) % 3 else BIRCH_DARK.lerp(BIRCH, 0.35), Vector3.FORWARD)
		for i in 11:
			var t := rng.randf_range(0.35, 0.95)
			var from := foot + lean * t * t + Vector3(0, tall * t, 0)
			var angle := rng.randf() * TAU
			var long := lerpf(1.7, 0.5, t)
			var to := from + Vector3(cos(angle) * long * 0.6, long * 0.8, sin(angle) * long * 0.6)
			kit.rod(from, to, 0.022, BIRCH_DARK.lerp(BIRCH, 0.3), 3)
			kit.rod(from.lerp(to, 0.6), from.lerp(to, 0.6) + Vector3(sin(angle) * 0.35, 0.35, cos(angle) * 0.35), 0.012, BIRCH_DARK.lerp(WorldBuilder.SNOW, 0.5), 3)
	return kit.build()


static func _far_birch() -> ArrayMesh:
	var kit := MeshKit.new()
	_stem(kit, Vector3(0, -0.3, 0), Vector3(0.3, 7.2, 0.2), 0.1, BIRCH)
	for i in 5:
		var angle := i * 2.4
		_stem(kit, Vector3(0.1, 3.0 + i * 0.7, 0.1), Vector3(cos(angle) * 0.9, 4.2 + i * 0.75, sin(angle) * 0.9), 0.045, BIRCH_DARK.lerp(WorldBuilder.SNOW, 0.45))
	return kit.build()


## A three-sided spike. It is the cheapest thing that reads as a stem.
static func _stem(kit: MeshKit, from: Vector3, to: Vector3, wide: float, color: Color) -> void:
	for i in 3:
		var out := Vector3(cos(TAU * (i + 0.5) / 3.0), 0, sin(TAU * (i + 0.5) / 3.0))
		var a := from + Vector3(cos(TAU * i / 3.0), 0, sin(TAU * i / 3.0)) * wide
		var b := from + Vector3(cos(TAU * (i + 1) / 3.0), 0, sin(TAU * (i + 1) / 3.0)) * wide
		kit.triangle(a, b, to, [color, color, color], out)
