class_name DogTeam
extends Node3D
## Places the dogs ahead of the sled and draws the lines between them.
##
## The dogs run along the arc that the sled is about to take, so the leaders
## enter a turn first.

const LOOKS: Array[DogLook] = [
	preload("res://data/dogs/denali.tres"), preload("res://data/dogs/juniper.tres"),
	preload("res://data/dogs/koda.tres"), preload("res://data/dogs/wren.tres"),
]
## Distance ahead of the sled origin, then offset from the gangline. Leaders first.
const PLACES: Array[Vector2] = [Vector2(5.25, -0.46), Vector2(5.15, 0.46), Vector2(3.2, -0.5), Vector2(3.15, 0.5)]
const DODGE_RANGE := 4.5

var dogs: Array[Dog] = []
var _dodge := PackedFloat32Array([0, 0, 0, 0])
var _yaws := PackedFloat32Array([0, 0, 0, 0])
var _drift := 0.0
var _tugs: Array[MeshInstance3D] = []
var _necks: Array[MeshInstance3D] = []
var _gang: Array[MeshInstance3D] = []


func _ready() -> void:
	for i in LOOKS.size():
		var dog := Dog.new()
		add_child(dog)
		dog.setup(LOOKS[i], [0.0, 0.37, 0.62, 0.21][i])
		dogs.append(dog)
		_tugs.append(_line(0.011, Color("3a3f4a")))
		_necks.append(_line(0.008, Color("3a3f4a")))
	for i in 2:
		_gang.append(_line(0.016, Color("c8372d")))


## Call once per frame. `at` and `yaw` are the interpolated sled pose.
func follow(dt: float, sim: SledSim, at: Vector2, yaw: float, bridle: Vector3) -> void:
	var ground := sim.ground
	var speed := sim.speed()
	# In a slide the dogs keep running the way that the sled is moving.
	var drift := 0.0
	if speed > 3.0 and sim.spilled <= 0.0:
		drift = clampf(Course.forward(yaw).angle_to(sim.velocity), -0.5, 0.5) * -0.6
	_drift = lerpf(_drift, drift, 1.0 - exp(-6.0 * dt))
	var heading := yaw + _drift
	var spine: Array[Vector3] = []
	for i in dogs.size():
		var dog := dogs[i]
		var bend := heading + sim.line_curvature * PLACES[i].x * 0.5
		var facing := heading + sim.line_curvature * PLACES[i].x
		var center := at + Course.forward(bend) * PLACES[i].x
		var p := center + Course.right(facing) * PLACES[i].y
		var over := _avoid(i, dt, sim, p, facing)
		p += Course.right(facing) * _dodge[i]
		dog.position = ground.to_world(p)
		_yaws[i] = lerp_angle(_yaws[i], facing - _dodge[i] * 0.12, 1.0 - exp(-12.0 * dt))
		var ahead := Course.forward(facing) * 0.4
		var pitch := atan2(ground.height_at(p + ahead) - ground.height_at(p - ahead), 0.8)
		dog.rotation = Vector3(pitch, _yaws[i], 0)
		dog.leap = lerpf(dog.leap, over, 1.0 - exp(-14.0 * dt))
		dog.pace = speed
		dog.effort = 1.0 if sim.boosting else sim.hike * 0.7
		dog.fatigue = 1.0 - smoothstep(0.0, 0.45, sim.stamina)
		dog.animate(dt)
		if i % 2 == 0:
			spine.append(ground.to_world(center, 0.42))
	_stretch(_gang[0], bridle, spine[1])
	_stretch(_gang[1], spine[1], spine[0])
	for i in dogs.size():
		var anchor := spine[i / 2]
		var back := spine[1].lerp(bridle, 0.55) if i >= 2 else spine[0].lerp(spine[1], 0.6)
		_stretch(_tugs[i], dogs[i].tug_point(), back)
		_stretch(_necks[i], dogs[i].collar_point(), anchor)


## Snaps the smoothed parts after the sled is placed somewhere new.
func snap(yaw: float) -> void:
	_drift = 0.0
	for i in dogs.size():
		_yaws[i] = yaw
		_dodge[i] = 0.0
		dogs[i].leap = 0.0


## Dogs step around rocks and trunks, and jump logs. Returns the leap height.
func _avoid(i: int, dt: float, sim: SledSim, p: Vector2, facing: float) -> float:
	var push := 0.0
	var leap := 0.0
	var forward := Course.forward(facing)
	var right := Course.right(facing)
	for item in sim.ground.colliders_near(sim.s + PLACES[i].x):
		var spot := p + right * _dodge[i]
		var nearest := Geometry2D.get_closest_point_to_segment(spot, item["a"], item["b"])
		var to: Vector2 = nearest - p
		var ahead := to.dot(forward)
		if absf(ahead) > DODGE_RANGE:
			continue
		var closeness := 1.0 - smoothstep(0.6, DODGE_RANGE, absf(ahead))
		if item["kind"] == Course.Obstacle.LOG:
			if spot.distance_to(nearest) < 1.5:
				leap = maxf(leap, 0.75 * (1.0 - smoothstep(0.1, 1.5, spot.distance_to(nearest))))
			continue
		var beside := to.dot(right)
		var room: float = item["radius"] + 0.38
		if absf(beside) < room:
			var away := -1.0 if beside > 0.0 else 1.0
			push += (away * room + beside) * closeness
	_dodge[i] = lerpf(_dodge[i], clampf(push, -2.2, 2.2), 1.0 - exp(-10.0 * dt))
	return leap


func _line(radius: float, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = MeshKit.new().rod(Vector3.ZERO, Vector3(0, 0, -1), radius, color, 4).build()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


func _stretch(line: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var span := to - from
	var length := maxf(span.length(), 0.01)
	var up := Vector3.RIGHT if absf(span.y) > length * 0.95 else Vector3.UP
	line.global_transform = Transform3D(Basis.looking_at(span, up) * Basis.from_scale(Vector3(1, 1, length)), from)
