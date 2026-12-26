class_name Wildlife
extends Node3D
## Hares and foxes beside the trail. They sit until a team comes close, then run.

const BOLT := 17.0
const RUN_TIME := 5.0

var _course: Course
var _terrain: Terrain
var _animals: Array[Dictionary] = []


func _init(terrain: Terrain) -> void:
	_terrain = terrain
	_course = terrain.course
	var meshes := {&"hare": _hare(), &"fox": _fox()}
	for sighting in _course.sightings:
		var body := MeshInstance3D.new()
		body.mesh = meshes[sighting["kind"]]
		body.visibility_range_end = 140.0
		add_child(body)
		_animals.append({"body": body, "sighting": sighting, "ran": 0.0})
	reset()


func reset() -> void:
	for animal in _animals:
		var sighting: Dictionary = animal["sighting"]
		var body: MeshInstance3D = animal["body"]
		animal["ran"] = 0.0
		body.show()
		body.position = _terrain.to_world(sighting["at"])
		# Side on to the trail, so the shape reads from far away.
		body.rotation = Vector3(0, _course.yaw_at(sighting["s"]) - sighting["side"] * 1.2, 0)


func follow(dt: float, sim: SledSim) -> void:
	for animal in _animals:
		var sighting: Dictionary = animal["sighting"]
		var ran: float = animal["ran"]
		if ran >= RUN_TIME or (ran == 0.0 and (sighting["s"] - sim.s > BOLT or sim.s > sighting["s"] + 30.0)):
			continue
		ran += dt
		animal["ran"] = ran
		var body: MeshInstance3D = animal["body"]
		if ran >= RUN_TIME:
			body.hide()
			continue
		var fox: bool = sighting["kind"] == &"fox"
		var yaw: float = _course.yaw_at(sighting["s"]) - sighting["side"] * (1.0 + 0.35 * sin(ran * 3.0))
		var p := Vector2(body.position.x, body.position.z) + Course.forward(yaw) * dt * smoothstep(0.0, 0.5, ran) * (6.5 if fox else 8.0)
		var hop := absf(sin(ran * (9.0 if fox else 7.0)))
		body.position = _terrain.to_world(p, hop * (0.12 if fox else 0.3))
		body.rotation = Vector3(cos(ran * (9.0 if fox else 7.0)) * 0.25, yaw, 0)


## A snowshoe hare that is still changing into its winter coat.
static func _hare() -> ArrayMesh:
	var kit := MeshKit.new()
	var coat := func(_t: float, n: Vector3) -> Color: return Color("e9e4da").lerp(Color("7d6349"), smoothstep(-0.1, 0.6, n.y))
	kit.ball(Vector3(0, 0.19, 0.06), Vector3(0.12, 0.16, 0.2), coat, 7, 10)
	kit.ball(Vector3(0, 0.33, -0.15), Vector3(0.075, 0.08, 0.1), coat, 6, 8)
	kit.ball(Vector3(0, 0.17, 0.27), Vector3(0.05, 0.05, 0.05), Color("f7f5f0"), 4, 6)
	for x: float in [-1.0, 1.0]:
		kit.loft([[Vector3(x * 0.03, 0.38, -0.12), 0.024, 0.014], [Vector3(x * 0.045, 0.49, -0.08), 0.028, 0.014], [Vector3(x * 0.05, 0.59, -0.05), 0.004, 0.004]], 6, func(t: float, _n: Vector3) -> Color: return Color("8d7256").lerp(Color("1c1a1a"), smoothstep(0.6, 1.0, t)), Vector3.FORWARD)
		kit.ball(Vector3(x * 0.062, 0.35, -0.19), Vector3(0.014, 0.016, 0.014), Color("17130f"), 4, 6)
		kit.ball(Vector3(x * 0.1, 0.05, 0.05), Vector3(0.04, 0.05, 0.16), Color("e9e4da"), 4, 6)
	return kit.build()


static func _fox() -> ArrayMesh:
	var kit := MeshKit.new()
	const RED := Color("c65f22")
	const PALE := Color("f3ebe0")
	const SOCK := Color("231d1b")
	var coat := func(_t: float, n: Vector3) -> Color: return PALE.lerp(RED, smoothstep(-0.6, -0.1, n.y))
	kit.loft([[Vector3(0, 0.36, 0.3), 0.0, 0.0], [Vector3(0, 0.36, 0.26), 0.08, 0.09], [Vector3(0, 0.35, 0.0), 0.095, 0.11], [Vector3(0, 0.37, -0.22), 0.085, 0.12], [Vector3(0, 0.45, -0.32), 0.06, 0.08]], 10, coat)
	kit.loft([[Vector3(0, 0.48, -0.26), 0.0, 0.0], [Vector3(0, 0.49, -0.29), 0.08, 0.07], [Vector3(0, 0.49, -0.38), 0.07, 0.06], [Vector3(0, 0.465, -0.46), 0.03, 0.028], [Vector3(0, 0.455, -0.55), 0.012, 0.012]], 9, coat)
	kit.ball(Vector3(0, 0.46, -0.555), Vector3(0.014, 0.012, 0.012), SOCK, 4, 6)
	# Full brush with a white tip.
	kit.loft([[Vector3(0, 0.38, 0.26), 0.03, 0.03], [Vector3(0, 0.33, 0.45), 0.075, 0.075], [Vector3(0, 0.27, 0.64), 0.085, 0.085], [Vector3(0, 0.25, 0.78), 0.0, 0.0]], 8, func(t: float, _n: Vector3) -> Color: return RED.lerp(PALE, smoothstep(0.62, 0.72, t)))
	for x: float in [-1.0, 1.0]:
		kit.loft([[Vector3(x * 0.05, 0.53, -0.31), 0.03, 0.016], [Vector3(x * 0.062, 0.64, -0.3), 0.003, 0.003]], 5, SOCK, Vector3.FORWARD)
		kit.ball(Vector3(x * 0.045, 0.505, -0.42), Vector3(0.01, 0.01, 0.01), SOCK, 4, 6)
		for z: float in [-0.2, 0.2]:
			kit.rod(Vector3(x * 0.055, 0.32, z), Vector3(x * 0.055, 0.0, z), 0.024, SOCK, 5)
	return kit.build()
