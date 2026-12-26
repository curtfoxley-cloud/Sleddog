class_name ChaseCamera
extends Camera3D
## Follows from behind and above. It lags into turns, widens with speed, and
## shakes on impact.

## Distance behind, height above, and look-ahead distance.
const VIEWS := [Vector3(5.2, 4.0, 6.5), Vector3(4.2, 2.3, 7.5), Vector3(8.5, 5.0, 5.0)]

var view := 0
var _yaw := 0.0
var _height := 0.0
var _push := 0.0
var _roll := 0.0
var _shake := 0.0
var _clock := 0.0


func _ready() -> void:
	near = 0.1
	far = 2600.0
	fov = 62.0


func next_view() -> void:
	view = (view + 1) % VIEWS.size()


func shake(strength: float) -> void:
	_shake = maxf(_shake, strength)


func snap(sim: SledSim) -> void:
	_yaw = sim.yaw
	_height = sim.height
	_shake = 0.0


func follow(dt: float, sim: SledSim, at: Vector3, yaw: float) -> void:
	_clock += dt
	var speed := sim.speed()
	var heading := yaw
	if speed > 2.0 and sim.spilled <= 0.0:
		var travel := atan2(-sim.velocity.x, -sim.velocity.y)
		heading = lerp_angle(yaw, travel, 0.5)
	# Lead the eye a little way into the turn.
	heading += clampf(sim.line_curvature * 2.4, -0.2, 0.2)
	_yaw = lerp_angle(_yaw, heading, 1.0 - exp(-4.2 * dt))
	_height = lerpf(_height, at.y, 1.0 - exp(-9.0 * dt))
	var rush := smoothstep(6.0, 17.0, speed)
	_push = lerpf(_push, rush, 1.0 - exp(-2.5 * dt))
	var frame: Vector3 = VIEWS[view]
	var back := frame.x + _push * 0.7
	var forward := Course.forward(_yaw)
	var plan := Vector2(at.x, at.z) - forward * back
	var y := maxf(_height + frame.y, sim.ground.height_at(plan) + 0.9)
	position = Vector3(plan.x, y, plan.y)
	var ahead := Vector2(at.x, at.z) + forward * frame.z
	var goal := Vector3(ahead.x, lerpf(_height, sim.ground.height_at(ahead), 0.55) + 0.75, ahead.y)
	look_at(goal)
	_roll = lerpf(_roll, clampf(sim.yaw_rate * 0.045, -0.05, 0.05), 1.0 - exp(-4.0 * dt))
	rotate_object_local(Vector3.BACK, _roll)
	_shake = move_toward(_shake, 0.0, dt * 1.7)
	var tremble := _shake * _shake * 0.05 + _push * 0.0012
	rotate_object_local(Vector3.RIGHT, sin(_clock * 47.0) * tremble)
	rotate_object_local(Vector3.UP, sin(_clock * 39.0 + 1.3) * tremble)
	fov = lerpf(60.0, 75.0, _push)
