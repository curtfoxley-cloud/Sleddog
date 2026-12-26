class_name KennelYard
extends Node3D
## The snowy yard where the dogs live between races. Dogs sit by their houses,
## visit each other, and play. The camera walks up to the dog that the player picks.

const FRONT := 6
const SPACING := 2.1

var _profiles: Array[DogProfile] = []
var _dogs: Array[Dog] = []
var _homes: Array[Vector3] = []
var _houses: Array[Node3D] = []
var _camera: Camera3D
var _focus := -1
var _eye := Vector3.ZERO
var _target := Vector3.ZERO
var _clock := 0.0
var _rng := RandomNumberGenerator.new()
## The dog that is out visiting: {guest, host, time}.
var _visit := {}
var _next_visit := 3.0


func _init(noise: NoiseTexture2D, sky: Atmosphere) -> void:
	_build_ground(noise)
	add_child(WorldBuilder.mountains(4, sky.ridge_material()))
	_build_edges()
	_camera = Camera3D.new()
	_camera.near = 0.1
	_camera.far = 2600.0
	_camera.fov = 42.0
	add_child(_camera)
	_eye = _wide_eye()
	_target = _wide_target()


## Shows every dog in the kennel. Keeps the models that are already there.
func fill(profiles: Array[DogProfile]) -> void:
	if profiles == _profiles:
		return
	for node: Node3D in _dogs + _houses:
		node.queue_free()
	_dogs.clear()
	_homes.clear()
	_houses.clear()
	_visit = {}
	_focus = -1
	_profiles = profiles.duplicate()
	for i in profiles.size():
		var row := i / FRONT
		var across := (i % FRONT - (FRONT - 1) * 0.5 + (-0.26 if row % 2 else 0.0)) * SPACING
		# The first dog stands on the left of the picture. The camera looks along +Z.
		var home := Vector3(-across, 0, row * 5.4 + absf(across) * -0.12)
		_homes.append(home)
		var dog := Dog.new()
		add_child(dog)
		dog.setup(profiles[i].look, fposmod(i * 0.37, 1.0))
		dog.spirit = 0.0
		dog.position = home
		dog.sit = 1.0 if i % 3 else 0.0
		_dogs.append(dog)
		var house := MeshInstance3D.new()
		house.mesh = _house(i)
		house.position = home + Vector3(-0.75, 0, 1.35)
		house.rotation.y = 0.12 * sin(i * 2.0)
		add_child(house)
		_houses.append(house)


func enter() -> void:
	show()
	_camera.make_current()


## Walks up to one dog. -1 steps back to see them all.
func look_at_dog(index: int) -> void:
	_focus = index
	if _visit and index in [_visit["guest"], _visit["host"]]:
		_end_visit()


func react(kind: StringName) -> void:
	if _focus < 0:
		return
	_dogs[_focus].gesture({&"pet": &"nuzzle", &"feed": &"eat", &"play": &"bow"}[kind], {&"pet": 2.6, &"feed": 2.4, &"play": 2.2}[kind])


func focus_size() -> float:
	return _profiles[maxi(_focus, 0)].look.size


func _process(dt: float) -> void:
	if not visible:
		return
	_clock += dt
	_step_visit(dt)
	for i in _dogs.size():
		var dog := _dogs[i]
		var visiting: bool = not _visit.is_empty() and i in [_visit["guest"], _visit["host"]]
		var stand := i == _focus or visiting or dog.is_busy() or sin(_clock * 0.13 + i * 1.9) > 0.55
		dog.sit = move_toward(dog.sit, 0.0 if stand else 1.0, dt * 2.2)
		if not visiting:
			dog.pace = 0.0
			dog.rotation.y = lerp_angle(dog.rotation.y, 0.55 if i == _focus else 0.35 * sin(i * 1.7), 1.0 - exp(-4.0 * dt))
			# The chosen dog looks at the musher.
			dog.gaze = lerpf(dog.gaze, -0.45 if i == _focus else 0.0, 1.0 - exp(-4.0 * dt))
		dog.fatigue = 0.0 if i == _focus else (1.0 - _profiles[i].energy) * 0.6
		dog.animate(dt)
	var eye := _wide_eye()
	var target := _wide_target()
	if _focus >= 0:
		var size := _dogs[_focus].look.size
		eye = _homes[_focus] + Vector3(0.5, 0.95 * size, -3.2)
		target = _homes[_focus] + Vector3(-0.14, 0.42 * size, 0)
	var ease_in := 1.0 - exp(-3.6 * dt)
	_eye = _eye.lerp(eye, ease_in)
	_target = _target.lerp(target, ease_in)
	_camera.look_at_from_position(_eye + Vector3(sin(_clock * 0.3) * 0.04, sin(_clock * 0.41) * 0.02, 0), _target)


func _wide_eye() -> Vector3:
	return Vector3(0.0, 3.6, -10.5)


func _wide_target() -> Vector3:
	return Vector3(0, 0.7, 2.0)


# --- Visits -----------------------------------------------------------------

## One dog trots over to a neighbour, they play, and it trots home.
func _step_visit(dt: float) -> void:
	if _visit.is_empty():
		_next_visit -= dt
		if _next_visit <= 0.0 and _dogs.size() > 2:
			_next_visit = _rng.randf_range(2.0, 6.0)
			var guest := _rng.randi() % _dogs.size()
			var host := guest + (1 if guest % FRONT < FRONT - 1 else -1)
			if host < _dogs.size() and _focus not in [guest, host]:
				_visit = {"guest": guest, "host": host, "time": 0.0, "stage": 0}
		return
	var guest: Dog = _dogs[_visit["guest"]]
	var host: Dog = _dogs[_visit["host"]]
	_visit["time"] += dt
	var side := signf(_homes[_visit["guest"]].x - _homes[_visit["host"]].x)
	var spot: Vector3 = _homes[_visit["host"]] + Vector3(side * 0.95, 0, -0.75)
	match _visit["stage"]:
		0:
			_turn(host, spot, dt)
			if _walk(guest, spot, dt):
				_visit["stage"] = 1
				_visit["time"] = 0.0
		1:
			_turn(guest, host.position, dt)
			_turn(host, guest.position, dt)
			if not guest.is_busy() and _visit["time"] > 0.6:
				guest.gesture(&"bow", 1.5)
			if not host.is_busy() and _visit["time"] > 1.5:
				host.gesture(&"bow", 1.3)
			if _visit["time"] > 5.0:
				_visit["stage"] = 2
		2:
			if _walk(guest, _homes[_visit["guest"]], dt):
				_end_visit()


func _end_visit() -> void:
	var guest: Dog = _dogs[_visit["guest"]]
	guest.position = _homes[_visit["guest"]]
	guest.pace = 0.0
	_visit = {}
	_next_visit = _rng.randf_range(3.0, 8.0)


func _walk(dog: Dog, to: Vector3, dt: float) -> bool:
	var gap := to - dog.position
	if gap.length() < 0.06:
		dog.pace = 0.0
		return true
	dog.pace = 1.7
	_turn(dog, to, dt)
	dog.position += gap.normalized() * minf(1.7 * dt, gap.length())
	return false


func _turn(dog: Dog, to: Vector3, dt: float) -> void:
	var gap := to - dog.position
	dog.gaze = lerpf(dog.gaze, 0.0, 1.0 - exp(-5.0 * dt))
	dog.rotation.y = lerp_angle(dog.rotation.y, atan2(-gap.x, -gap.z), 1.0 - exp(-7.0 * dt))


# --- Yard -------------------------------------------------------------------

func _build_ground(noise: NoiseTexture2D) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/snow_ground.gdshader")
	material.set_shader_parameter("noise", noise)
	# The sun is behind the camera here, so the snow needs less light of its own.
	material.set_shader_parameter("fresh", Color(0.76, 0.81, 0.9))
	material.set_shader_parameter("hollow", Color(0.6, 0.7, 0.86))
	const N := 48
	const CELL := 5.0
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	for z in N + 1:
		for x in N + 1:
			var p := Vector2(x - N * 0.5, z - N * 0.5) * CELL
			vertices.append(Vector3(p.x, _height(p), p.y))
			normals.append(Vector3(_height(p - Vector2(1, 0)) - _height(p + Vector2(1, 0)), 2.0, _height(p - Vector2(0, 1)) - _height(p + Vector2(0, 1))).normalized())
			uvs.append(Vector2(Terrain.FAR_LATERAL, 0))
			colors.append(Color(0.4, 0, 0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = WorldBuilder._grid_indices(N + 1, N + 1)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var ground := MeshInstance3D.new()
	ground.mesh = mesh
	add_child(ground)


## Flat where the dogs live, with low hills around.
static func _height(p: Vector2) -> float:
	var out := smoothstep(11.0, 60.0, p.length())
	return out * (2.2 + 1.6 * sin(p.x * 0.07) * cos(p.y * 0.05))


func _build_edges() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var poses := [[], [], []]
	for i in 170:
		var angle := rng.randf_range(-0.35, PI + 0.35)
		var p := Vector2(cos(angle), sin(angle)) * rng.randf_range(15.0, 62.0)
		if absf(p.x - 8.5) < 4.5 and p.y < 18.0:
			continue
		var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.3))
		poses[i % 3].append(Transform3D(basis, Vector3(p.x, _height(p) - 0.15, p.y)))
	for variant in 3:
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = WorldBuilder.spruce(variant)
		multi.instance_count = poses[variant].size()
		for i in poses[variant].size():
			multi.set_instance_transform(i, poses[variant][i])
		var trees := MultiMeshInstance3D.new()
		trees.multimesh = multi
		add_child(trees)
	var cabin := MeshInstance3D.new()
	cabin.mesh = WorldBuilder.cabin()
	cabin.position = Vector3(8.5, -0.1, 11.5)
	cabin.rotation.y = PI - 0.5
	add_child(cabin)
	var light := OmniLight3D.new()
	light.position = Vector3(6.8, 1.6, 8.2)
	light.light_color = Color("ffb35c")
	light.light_energy = 1.4
	light.omni_range = 7.0
	add_child(light)


## A plank house with straw in the door and snow on the roof.
static func _house(index: int) -> ArrayMesh:
	var kit := MeshKit.new()
	var wood: Color = [Color("8a6240"), Color("7a4b3a"), Color("5d6d74"), Color("94774b")][index % 4]
	kit.box(Vector3(0, 0.34, 0), Vector3(0.86, 0.68, 0.95), wood)
	for side: float in [-1.0, 1.0]:
		var eave := Vector3(side * 0.56, 0.62, 0)
		var ridge := Vector3(0, 1.0, 0)
		var deep := Vector3(0, 0, 0.6)
		kit.quad(eave - deep, eave + deep, ridge + deep, ridge - deep, Vector3(side * 0.6, 1, 0).normalized(), WorldBuilder.SNOW)
		kit.quad(eave - deep, eave + deep, eave + deep + Vector3.DOWN * 0.08, eave - deep + Vector3.DOWN * 0.08, Vector3(side, 0, 0), WorldBuilder.SNOW.darkened(0.1))
		kit.triangle(Vector3(-0.43, 0.68, side * 0.475), Vector3(0.43, 0.68, side * 0.475), Vector3(0, 0.98, side * 0.475), [wood, wood, wood], Vector3(0, 0, side))
	kit.box(Vector3(0, 0.31, -0.47), Vector3(0.4, 0.5, 0.03), Color("17130f"))
	kit.ball(Vector3(0, 0.04, -0.62), Vector3(0.36, 0.06, 0.22), Color("d1b06a"), 4, 9)
	return kit.build()
