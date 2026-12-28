class_name Sled
extends Node3D
## The sled and the musher on its runners. The origin is on the snow between the
## runners. The sled faces -Z.

const WOOD := Color("b98a55")
const WOOD_DARK := Color("7c5632")
const PARKA := Color("23527a")
const TRIM := Color("e0a43c")
const FUR := Color("d8c7a8")
const HALF_TRACK := 0.27

var _frame: Node3D
var _musher: Node3D
var _torso: Node3D
var _head: Node3D
var _legs: Node3D
var _lamp: SpotLight3D
var _lean := 0.0
var _crouch := 0.0
var _clock := 0.0


func _ready() -> void:
	_frame = Node3D.new()
	add_child(_frame)
	_add(_frame, _sled_mesh())
	_musher = Node3D.new()
	_musher.position = Vector3(0, 0.1, 0.72)
	_frame.add_child(_musher)
	_legs = Node3D.new()
	_musher.add_child(_legs)
	_add(_legs, _legs_mesh())
	_torso = Node3D.new()
	_torso.position = Vector3(0, 0.82, 0)
	_musher.add_child(_torso)
	_add(_torso, _torso_mesh())
	_head = Node3D.new()
	_head.position = Vector3(0, 0.62, -0.03)
	_torso.add_child(_head)
	_add(_head, _head_mesh())
	_lamp = SpotLight3D.new()
	_lamp.position = Vector3(0, 0.14, -0.2)
	_lamp.rotation.x = 0.02
	_lamp.light_color = Color("fff0d2")
	_lamp.light_energy = 3.6
	_lamp.spot_range = 75.0
	_lamp.spot_angle = 38.0
	_lamp.spot_attenuation = 0.45
	_lamp.spot_angle_attenuation = 0.35
	_lamp.hide()
	_head.add_child(_lamp)


## The musher's headlamp.
func light_lamp(on: bool) -> void:
	_lamp.visible = on


func lamp_pose() -> Transform3D:
	return _lamp.global_transform


## Where the gangline ties on.
func bridle_point() -> Vector3:
	return _frame.global_transform * Vector3(0, 0.22, -1.1)


## `turn` is steering, right positive. `roll` is the sled's own tilt in radians.
func animate(dt: float, turn: float, roll: float, braking: float, speed: float) -> void:
	_clock += dt
	_lean = lerpf(_lean, turn, 1.0 - exp(-7.0 * dt))
	_crouch = lerpf(_crouch, clampf(braking + smoothstep(11.0, 16.0, speed) * 0.7, 0.0, 1.0), 1.0 - exp(-5.0 * dt))
	# Pivot around the runner that stays on the snow.
	var pivot := signf(roll) * HALF_TRACK
	_frame.transform = Transform3D(Basis(Vector3.BACK, -roll), Vector3(pivot, 0, 0)) * Transform3D(Basis.IDENTITY, Vector3(-pivot, 0, 0))
	var jiggle := sin(_clock * 17.0) * 0.006 * clampf(speed / 10.0, 0.0, 1.0)
	_musher.position.x = _lean * 0.09
	_musher.rotation.z = -_lean * 0.2 + roll * 0.6
	_legs.scale.y = 1.0 - _crouch * 0.16
	_torso.position = Vector3(0, 0.82 - _crouch * 0.13 + jiggle, _crouch * 0.05)
	_torso.rotation = Vector3(-0.2 - _crouch * 0.26, 0, -_lean * 0.16)
	_head.rotation = Vector3(0.14 + _crouch * 0.24, -_lean * 0.3, _lean * 0.12)


func _add(parent: Node3D, mesh: Mesh) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	parent.add_child(instance)


func _sled_mesh() -> ArrayMesh:
	var kit := MeshKit.new()
	for x: float in [-HALF_TRACK, HALF_TRACK]:
		# Runner with an upswept nose.
		kit.loft([
			[Vector3(x, 0.03, 1.12), 0.004, 0.004], [Vector3(x, 0.03, 1.1), 0.025, 0.02],
			[Vector3(x, 0.03, -0.75), 0.025, 0.02], [Vector3(x, 0.06, -0.95), 0.024, 0.02],
			[Vector3(x, 0.15, -1.1), 0.022, 0.02], [Vector3(x, 0.28, -1.16), 0.018, 0.018],
		], 6, WOOD)
		kit.box(Vector3(x, 0.07, 0.78), Vector3(0.085, 0.03, 0.36), Color("2b2d33"))
		for z: float in [-0.7, -0.15, 0.4]:
			kit.rod(Vector3(x, 0.04, z), Vector3(x * 0.92, 0.27, z + 0.04), 0.017, WOOD_DARK)
		kit.rod(Vector3(x * 0.92, 0.27, -0.95), Vector3(x * 0.92, 0.27, 0.46), 0.017, WOOD)
		# Rails sweep up from the nose to the handlebar.
		kit.rod(Vector3(x * 0.92, 0.29, -0.85), Vector3(x * 0.95, 0.62, 0.36), 0.014, WOOD)
		kit.rod(Vector3(x, 0.04, 0.42), Vector3(x * 0.92, 0.98, 0.56), 0.018, WOOD)
	for z: float in [-0.7, -0.15, 0.4]:
		kit.rod(Vector3(-0.25, 0.27, z + 0.04), Vector3(0.25, 0.27, z + 0.04), 0.017, WOOD_DARK)
	for i in 5:
		kit.box(Vector3(-0.2 + i * 0.1, 0.29, -0.22), Vector3(0.055, 0.014, 1.36), WOOD)
	# Handlebar arch.
	kit.loft([
		[Vector3(-0.25, 0.95, 0.555), 0.018, 0.018], [Vector3(-0.21, 1.04, 0.57), 0.02, 0.02],
		[Vector3(0, 1.07, 0.575), 0.021, 0.021], [Vector3(0.21, 1.04, 0.57), 0.02, 0.02],
		[Vector3(0.25, 0.95, 0.555), 0.018, 0.018],
	], 6, Color("2b2d33"))
	# Brush bow at the nose.
	kit.loft([
		[Vector3(-0.27, 0.28, -1.14), 0.017, 0.017], [Vector3(-0.17, 0.3, -1.27), 0.018, 0.018],
		[Vector3(0, 0.3, -1.32), 0.018, 0.018], [Vector3(0.17, 0.3, -1.27), 0.018, 0.018],
		[Vector3(0.27, 0.28, -1.14), 0.017, 0.017],
	], 6, WOOD_DARK)
	# Sled bag with a lashed bedroll.
	kit.loft([
		[Vector3(0, 0.36, -0.86), 0.05, 0.03], [Vector3(0, 0.38, -0.8), 0.18, 0.08],
		[Vector3(0, 0.43, -0.4), 0.215, 0.13], [Vector3(0, 0.48, 0.1), 0.22, 0.18],
		[Vector3(0, 0.5, 0.34), 0.2, 0.19], [Vector3(0, 0.5, 0.38), 0.02, 0.02],
	], 10, Color("a8402f"))
	for z: float in [-0.45, 0.02]:
		kit.loft([[Vector3(0, 0.44 + z * 0.08, z), 0.226, 0.155 + z * 0.06], [Vector3(0, 0.44 + z * 0.08, z + 0.035), 0.226, 0.157 + z * 0.06]], 10, Color("2b2d33"))
	kit.loft([
		[Vector3(-0.23, 0.7, 0.2), 0.01, 0.01], [Vector3(-0.22, 0.7, 0.2), 0.075, 0.075],
		[Vector3(0.22, 0.7, 0.2), 0.075, 0.075], [Vector3(0.23, 0.7, 0.2), 0.01, 0.01],
	], 9, TRIM)
	return kit.build()


func _legs_mesh() -> ArrayMesh:
	var kit := MeshKit.new()
	for x: float in [-1.0, 1.0]:
		kit.loft([
			[Vector3(x * 0.1, 0.88, 0.0), 0.11, 0.12], [Vector3(x * 0.15, 0.48, -0.05), 0.085, 0.09],
			[Vector3(x * 0.24, 0.2, 0.03), 0.07, 0.075],
		], 8, Color("2f343d"), Vector3.FORWARD)
		kit.loft([[Vector3(x * 0.24, 0.27, 0.03), 0.083, 0.088], [Vector3(x * 0.255, 0.04, 0.03), 0.072, 0.085]], 8, Color("4a3a2c"), Vector3.FORWARD)
		kit.ball(Vector3(x * 0.255, 0.045, -0.04), Vector3(0.065, 0.055, 0.14), Color("4a3a2c"))
	return kit.build()


func _torso_mesh() -> ArrayMesh:
	var kit := MeshKit.new()
	kit.loft([
		[Vector3(0, -0.2, 0), 0.215, 0.17], [Vector3(0, -0.14, 0), 0.22, 0.175],
		[Vector3(0, -0.13, 0), 0.215, 0.17], [Vector3(0, 0.1, 0), 0.2, 0.155],
		[Vector3(0, 0.34, 0), 0.23, 0.16], [Vector3(0, 0.46, 0), 0.19, 0.135], [Vector3(0, 0.54, 0), 0.09, 0.085],
	], 12, func(t: float, _n: Vector3) -> Color: return FUR if t < 0.2 else PARKA, Vector3.FORWARD)
	kit.loft([[Vector3(0, 0.255, 0), 0.226, 0.165], [Vector3(0, 0.3, 0), 0.232, 0.168]], 12, TRIM, Vector3.FORWARD)
	for x: float in [-1.0, 1.0]:
		kit.loft([
			[Vector3(x * 0.2, 0.42, 0), 0.085, 0.085], [Vector3(x * 0.29, 0.2, -0.05), 0.075, 0.08],
			[Vector3(x * 0.235, 0.12, -0.18), 0.066, 0.066], [Vector3(x * 0.17, 0.13, -0.27), 0.06, 0.06],
		], 8, PARKA)
		kit.loft([[Vector3(x * 0.175, 0.13, -0.255), 0.068, 0.068], [Vector3(x * 0.165, 0.13, -0.285), 0.068, 0.068]], 8, FUR)
		kit.ball(Vector3(x * 0.15, 0.13, -0.33), Vector3(0.055, 0.06, 0.075), Color("4a3a2c"))
	return kit.build()


func _head_mesh() -> ArrayMesh:
	var kit := MeshKit.new()
	kit.ball(Vector3(0, 0.02, -0.02), Vector3(0.095, 0.115, 0.1), Color("c98f6d"), 6, 10)
	kit.ball(Vector3(0, 0.035, 0.03), Vector3(0.14, 0.155, 0.13), PARKA, 7, 12)
	# Fur ruff around the hood opening.
	var ruff := []
	for i in 13:
		var a := TAU * i / 12.0
		ruff.append([Vector3(cos(a) * 0.115, 0.03 + sin(a) * 0.13, -0.075), 0.036, 0.036])
	kit.loft(ruff, 6, FUR, Vector3.FORWARD)
	kit.box(Vector3(0, 0.045, -0.115), Vector3(0.15, 0.05, 0.03), Color("20242c"))
	return kit.build()
