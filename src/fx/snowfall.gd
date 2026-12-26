class_name Snowfall
extends MeshInstance3D
## One layer of snow, rain, or blowing drift around the camera. The shader does the
## moving. This class only tells it where the wind and the camera are.

var _look := ShaderMaterial.new()
var _box: Vector3
var _carried := Vector3.ZERO
var _alpha := 1.0
var _tint: Color
var _clock := 0.0


func _init(count: int, box: Vector3, size: float, shutter: float, tint: Color, puff: Texture2D) -> void:
	_box = box
	_tint = tint
	mesh = _flakes(count)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The flakes are always around the camera, whatever the mesh bounds say.
	custom_aabb = AABB(Vector3.ONE * -1e5, Vector3.ONE * 2e5)
	_look.shader = preload("res://shaders/snowfall.gdshader")
	material_override = _look
	_look.set_shader_parameter("box", box)
	_look.set_shader_parameter("size", size)
	_look.set_shader_parameter("shutter", shutter)
	_look.set_shader_parameter("tint", tint)
	_look.set_shader_parameter("puff", puff)


## `flow` is the motion of the snow and `travel` the motion of the camera, m/s.
func follow(delta: float, center: Vector3, flow: Vector3, travel: Vector3, strength := 1.0) -> void:
	_carried = (_carried + flow * delta).posmodv(_box)
	_clock = fmod(_clock + delta, 600.0)
	_look.set_shader_parameter("center", center)
	_look.set_shader_parameter("carried", _carried)
	_look.set_shader_parameter("rush", flow - travel)
	_look.set_shader_parameter("clock", _clock)
	if not is_equal_approx(strength, _alpha):
		_alpha = strength
		_look.set_shader_parameter("tint", Color(_tint, _tint.a * strength))


## Keeps large sheets away from the camera.
func keep_off(gone: float, full: float) -> void:
	_look.set_shader_parameter("near_fade", Vector2(gone, full))


## How far the layer extends from its center.
func reach() -> float:
	return minf(_box.x, _box.z) * 0.5


func light(from: Transform3D, power: float) -> void:
	_look.set_shader_parameter("lamp_at", from.origin)
	_look.set_shader_parameter("lamp_way", -from.basis.z.normalized())
	_look.set_shader_parameter("lamp", power)


static func _flakes(count: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = count
	var places := PackedVector3Array()
	var corners := PackedVector2Array()
	var rolls := PackedVector2Array()
	var indices := PackedInt32Array()
	for i in count:
		var place := Vector3(rng.randf(), rng.randf(), rng.randf())
		var roll := Vector2(rng.randf(), rng.randf())
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			places.append(place)
			corners.append(corner)
			rolls.append(roll)
		for n: int in [0, 1, 2, 0, 2, 3]:
			indices.append(i * 4 + n)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = places
	arrays[Mesh.ARRAY_TEX_UV] = corners
	arrays[Mesh.ARRAY_TEX_UV2] = rolls
	arrays[Mesh.ARRAY_INDEX] = indices
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out
