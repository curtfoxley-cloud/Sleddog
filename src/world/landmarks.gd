class_name Landmarks
extends RefCounted
## Meshes for things that people and winter leave on the trail: bridges, bad ice,
## cairns, log piles, and route signs.

const PLANK := Color("8a6746")
const TIMBER := Color("5d4430")
const DEEP := Color("0c2736")
const PALE := Color("d4e9f3")


## A timber trestle. The origin is on the deck at its middle. `rails` holds the rail
## posts in local space, one list for each side.
static func bridge(length: float, half_width: float, drop: float, rails: Array) -> ArrayMesh:
	var kit := MeshKit.new()
	var half := length * 0.5 + 0.6
	var count := int(half * 2.0 / 0.62)
	for i in count:
		var z := lerpf(-half, half, (i + 0.5) / count)
		kit.box(Vector3(0, -0.05, z), Vector3(half_width * 2.0 + 0.5, 0.12, 0.54), PLANK.darkened(0.16 * (i % 3) * 0.5))
	# Packed snow down the middle shows the line.
	kit.box(Vector3(0, 0.02, 0), Vector3(half_width * 1.55, 0.05, half * 2.0), Color("cfdcec"))
	for x: float in [-half_width * 0.8, half_width * 0.8]:
		kit.box(Vector3(x, -0.32, 0), Vector3(0.28, 0.42, half * 2.0), TIMBER)
	for bent in range(-1, 2):
		var z := bent * length * 0.24
		for x: float in [-1.0, 1.0]:
			kit.rod(Vector3(x * half_width * 0.75, -0.3, z), Vector3(x * half_width * 1.15, -drop - 1.0, z), 0.15, TIMBER, 5)
		kit.rod(Vector3(-half_width * 0.8, -0.6, z), Vector3(half_width * 1.05, -drop * 0.85, z), 0.08, TIMBER, 4)
	for side: Array in rails:
		for i in side.size():
			var at: Vector3 = side[i]
			kit.rod(at + Vector3.DOWN * 0.6, at + Vector3.UP * 0.95, 0.075, TIMBER, 5)
			kit.ball(at + Vector3.UP * 0.97, Vector3(0.12, 0.07, 0.12), WorldBuilder.SNOW, 3, 6)
			if i > 0:
				for y: float in [0.42, 0.86]:
					kit.rod(side[i - 1] + Vector3.UP * y, at + Vector3.UP * y, 0.055, PLANK, 5)
	return kit.build()


## A dark, wet patch with pale cracks around it, and crossed stakes as a warning.
static func thin_ice(radius: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var kit := MeshKit.new()
	const POINTS := 16
	var rim := []
	for i in POINTS:
		var a := TAU * i / POINTS
		rim.append(Vector3(cos(a), 0, sin(a)) * radius * rng.randf_range(0.85, 1.12))
	for i in POINTS:
		var a: Vector3 = rim[i]
		var b: Vector3 = rim[(i + 1) % POINTS]
		kit.triangle(Vector3.ZERO, a * 0.72, b * 0.72, [DEEP, DEEP.lightened(0.05), DEEP.lightened(0.05)], Vector3.UP)
		kit.quad_blend(a * 0.72, b * 0.72, b, a, Vector3.UP, [DEEP.lightened(0.05), DEEP.lightened(0.05), DEEP.lerp(PALE, 0.55), DEEP.lerp(PALE, 0.55)])
	for i in 8:
		var a := TAU * (i + rng.randf_range(-0.3, 0.3)) / 8.0
		var along := Vector3(cos(a), 0, sin(a))
		_sliver(kit, along * radius * 0.45, along.rotated(Vector3.UP, rng.randf_range(-0.2, 0.2)) * radius * rng.randf_range(1.25, 1.6), 0.05, PALE)
	return kit.build()


## Crossed laths with a red tip. Mushers use them to mark open water.
static func warning() -> ArrayMesh:
	var kit := MeshKit.new()
	for x: float in [-1.0, 1.0]:
		kit.rod(Vector3(-x * 0.42, -0.1, 0), Vector3(x * 0.42, 1.25, 0), 0.03, PLANK, 4)
		kit.rod(Vector3(x * 0.29, 1.03, 0), Vector3(x * 0.42, 1.25, 0), 0.042, Color("e0402c"), 5)
	return kit.build()


## A jagged open crack from the origin to `to`.
static func crack(to: Vector3, rng: RandomNumberGenerator) -> ArrayMesh:
	var kit := MeshKit.new()
	var across := to.cross(Vector3.UP).normalized()
	var steps := maxi(int(to.length() / 0.9), 3)
	var last := Vector3.ZERO
	for i in range(1, steps + 1):
		var next := to * (float(i) / steps) + across * (rng.randf_range(-0.28, 0.28) if i < steps else 0.0)
		_sliver(kit, last, next, 0.34, PALE)
		_sliver(kit, last + Vector3.UP * 0.012, next + Vector3.UP * 0.012, 0.17, DEEP)
		if rng.randf() < 0.45:
			_sliver(kit, next, next + (across * signf(rng.randf_range(-1, 1)) + to.normalized() * 0.4) * rng.randf_range(0.6, 1.5), 0.06, PALE)
		last = next
	return kit.build()


static func _sliver(kit: MeshKit, from: Vector3, to: Vector3, wide: float, color: Color) -> void:
	var side := (to - from).cross(Vector3.UP).normalized() * wide * 0.5
	kit.quad(from - side, from + side, to + side * 0.7, to - side * 0.7, Vector3.UP, color)


## Slabs that pressure has pushed up out of a frozen lake.
static func ice_block(radius: float, rng: RandomNumberGenerator) -> ArrayMesh:
	var kit := MeshKit.new()
	for i in 5:
		var a := TAU * i / 5.0 + rng.randf()
		var foot := Vector3(cos(a), 0, sin(a)) * radius * 0.45
		var tip := foot + Vector3(cos(a) * 0.4, rng.randf_range(0.9, 1.5), sin(a) * 0.4) * radius
		var flat := Vector3(-sin(a), 0, cos(a)) * radius * rng.randf_range(0.4, 0.65)
		var thick := Vector3(cos(a), 0, sin(a)) * radius * 0.16
		var low := Color("5f9ab8")
		var high := Color("dff1f8")
		for face: float in [-1.0, 1.0]:
			kit.quad_blend(foot - flat + thick * face, foot + flat + thick * face, tip + flat * 0.6 + thick * face, tip - flat * 0.8 + thick * face, (thick * face).normalized() + Vector3.UP * 0.3, [low, low, high, high])
		kit.quad(tip - flat * 0.8 - thick, tip + flat * 0.6 - thick, tip + flat * 0.6 + thick, tip - flat * 0.8 + thick, Vector3.UP, WorldBuilder.SNOW)
		for end: float in [-1.0, 1.0]:
			var top := tip + flat * (0.6 if end > 0.0 else -0.8)
			kit.quad_blend(foot + flat * end - thick, foot + flat * end + thick, top + thick, top - thick, flat.normalized() * end, [low, low, high, high])
	return kit.build()


## A stack of flat stones that marks a route over open tundra.
static func cairn(rng: RandomNumberGenerator) -> ArrayMesh:
	var kit := MeshKit.new()
	var y := 0.0
	for i in 6:
		var wide := lerpf(0.62, 0.22, i / 5.0)
		var tall := rng.randf_range(0.13, 0.19)
		var stone := WorldBuilder.ROCK.lightened(rng.randf_range(-0.05, 0.12))
		kit.ball(Vector3(rng.randf_range(-0.06, 0.06), y + tall, rng.randf_range(-0.06, 0.06)), Vector3(wide, tall, wide * rng.randf_range(0.7, 0.95)), func(_t: float, n: Vector3) -> Color: return stone.lerp(WorldBuilder.SNOW, smoothstep(0.75, 0.95, n.y)), 5, 8)
		y += tall * 1.75
	return kit.build()


## Cut logs beside a logging road.
static func log_pile() -> ArrayMesh:
	var kit := MeshKit.new()
	for row in 3:
		for i in 4 - row:
			var at := Vector3((i - (3 - row) * 0.5) * 0.62, 0.28 + row * 0.52, 0)
			kit.loft([[at + Vector3(0, 0, -2.6), 0.0, 0.0], [at + Vector3(0, 0, -2.58), 0.29, 0.29], [at + Vector3(0, 0, 2.58), 0.29, 0.29], [at + Vector3(0, 0, 2.6), 0.0, 0.0]], 8,
				func(t: float, n: Vector3) -> Color: return Color("c9a06e") if t < 0.1 or t > 0.9 else TIMBER.lerp(WorldBuilder.SNOW, smoothstep(0.55, 0.85, n.y)))
	return kit.build()


## A sheet of drifting sea ice.
static func floe(rng: RandomNumberGenerator) -> ArrayMesh:
	var kit := MeshKit.new()
	const POINTS := 9
	var rim := []
	for i in POINTS:
		var a := TAU * i / POINTS
		rim.append(Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.7, 1.1))
	for i in POINTS:
		var a: Vector3 = rim[i]
		var b: Vector3 = rim[(i + 1) % POINTS]
		kit.triangle(Vector3.UP * 0.08, a + Vector3.UP * 0.07, b + Vector3.UP * 0.07, [WorldBuilder.SNOW, WorldBuilder.SNOW, WorldBuilder.SNOW], Vector3.UP)
		kit.quad(a + Vector3.UP * 0.07, b + Vector3.UP * 0.07, b * 0.98 + Vector3.DOWN * 0.1, a * 0.98 + Vector3.DOWN * 0.1, (a + b).normalized(), Color("8fc0d6"))
	return kit.build()
