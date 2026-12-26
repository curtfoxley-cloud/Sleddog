class_name DogTeam
extends Node3D
## Places the dogs ahead of the sled and draws the lines between them.
##
## The dogs run along the arc that the sled is about to take, so the leaders
## enter a turn first. In a long team, the front rows follow the trail itself.

## Wheel dogs run this far ahead of the sled. Each pair adds a row.
const WHEEL := 3.17
const ROW := 2.02
const ASIDE := 0.48
const DODGE_RANGE := 4.5

var dogs: Array[Dog] = []
var profiles: Array[DogProfile] = []
## Distance ahead of the sled origin, then offset from the gangline.
var places: Array[Vector2] = []

var _dodge := PackedFloat32Array()
var _yaws := PackedFloat32Array()
var _drift := 0.0
var _tugs: Array[MeshInstance3D] = []
var _necks: Array[MeshInstance3D] = []
var _gang: Array[MeshInstance3D] = []


## Puts a team in harness, front pair first. Does nothing if it already is.
func hitch(team: Array[DogProfile]) -> void:
	if team == profiles:
		return
	for child in get_children():
		child.queue_free()
	profiles = team.duplicate()
	dogs.clear()
	places.clear()
	_tugs.clear()
	_necks.clear()
	_gang.clear()
	_dodge.resize(team.size())
	_dodge.fill(0.0)
	_yaws.resize(team.size())
	var rows := team.size() / 2
	for i in team.size():
		var dog := Dog.new()
		add_child(dog)
		dog.setup(team[i].look, fposmod(i * 0.37 + i / 2 * 0.25, 1.0))
		dog.spirit = lerpf(0.35, 1.7, team[i].temperament / 100.0)
		dogs.append(dog)
		# Dogs never line up perfectly.
		var stagger := 0.05 * sin(i * 2.4)
		places.append(Vector2(WHEEL + (rows - 1 - i / 2) * ROW + stagger, -ASIDE if i % 2 == 0 else ASIDE))
		_tugs.append(_line(0.011, Color("3a3f4a")))
		_necks.append(_line(0.008, Color("3a3f4a")))
	for i in rows:
		_gang.append(_line(0.016, Color("c8372d")))


## Distance from the sled to the leaders.
func reach() -> float:
	return places[0].x if places else WHEEL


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
		var runner := sim.team.runners[i]
		var ahead_by := places[i].x
		var bend := heading + sim.line_curvature * ahead_by * 0.5
		var facing := heading + sim.line_curvature * ahead_by
		var center := at + Course.forward(bend) * ahead_by
		var guide := smoothstep(4.5, 9.0, ahead_by) * 0.85 * (1.0 - sim.powder)
		if guide > 0.0:
			var along := sim.course.locate(at, sim.s).x + ahead_by
			center = center.lerp(_line_point(sim, along), guide)
			facing = lerp_angle(facing, sim.course.yaw_at(along), guide)
		var p := center + Course.right(facing) * places[i].y
		var over := _avoid(i, dt, sim, p, facing)
		p += Course.right(facing) * _dodge[i]
		dog.position = ground.to_world(p)
		_yaws[i] = lerp_angle(_yaws[i], facing - _dodge[i] * 0.12, 1.0 - exp(-12.0 * dt))
		var ahead := Course.forward(facing) * 0.4
		var pitch := atan2(ground.height_at(p + ahead) - ground.height_at(p - ahead), 0.8)
		dog.rotation = Vector3(pitch, _yaws[i], 0)
		dog.leap = lerpf(dog.leap, over, 1.0 - exp(-14.0 * dt))
		dog.pace = speed
		dog.effort = 1.0 if sim.boosting else runner.drive * 0.7
		dog.fatigue = 1.0 - smoothstep(0.0, 0.45, runner.stamina)
		dog.distracted = 1.0 if runner.distracted > 0.0 else 0.0
		dog.look_side = sim.team.look_side
		dog.animate(dt)
		if i % 2 == 0:
			spine.append(ground.to_world(center, 0.42))
	for row in _gang.size():
		_stretch(_gang[row], bridle if row == _gang.size() - 1 else spine[row + 1], spine[row])
	for i in dogs.size():
		var row := i / 2
		var behind := bridle if row == spine.size() - 1 else spine[row + 1]
		_stretch(_tugs[i], dogs[i].tug_point(), spine[row].lerp(behind, 0.58))
		_stretch(_necks[i], dogs[i].collar_point(), spine[row])


## Snaps the smoothed parts after the sled is placed somewhere new.
func snap(yaw: float) -> void:
	_drift = 0.0
	for i in dogs.size():
		_yaws[i] = yaw
		_dodge[i] = 0.0
		dogs[i].leap = 0.0


## Everyone shakes the snow off after a spill.
func shake_off() -> void:
	for i in dogs.size():
		dogs[i].gesture(&"shake", 0.7 + 0.1 * (i % 3))


## Vocal dogs howl. Returns the first one, or null.
func howl() -> Dog:
	var first: Dog = null
	for i in dogs.size():
		if &"vocal" in profiles[i].traits:
			dogs[i].gesture(&"howl", 1.7)
			first = first if first else dogs[i]
	return first


## Dogs step around rocks and trunks, and jump logs. Returns the leap height.
func _avoid(i: int, dt: float, sim: SledSim, p: Vector2, facing: float) -> float:
	var push := 0.0
	var leap := 0.0
	var forward := Course.forward(facing)
	var right := Course.right(facing)
	for item in sim.ground.colliders_near(sim.s + places[i].x):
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


## The middle of the team runs a little inside the sled's own line.
func _line_point(sim: SledSim, along: float) -> Vector2:
	var lane := sim.course.lane_at(along, sim.lateral)
	return sim.course.offset_point(along, lane.x + (sim.lateral - lane.x) * 0.7)
