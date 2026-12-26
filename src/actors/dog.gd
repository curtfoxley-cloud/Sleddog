class_name Dog
extends Node3D
## One sled dog: a jointed model and the gait that drives it.
##
## The origin is on the snow under the dog. The dog faces -Z.

const HEAD := Vector3(0, 0.56, -0.35)
const TAIL := Vector3(0, 0.56, 0.38)
const SHOULDER := Vector3(0.1, 0.44, -0.27)
const HIP := Vector3(0.1, 0.46, 0.27)

## Offsets in the stride cycle, as [front left, front right, hind left, hind right].
const TROT := [0.0, 0.5, 0.5, 0.0]
const GALLOP := [0.0, 0.12, 0.52, 0.62]

var look: DogLook
## Ground speed in m/s. The race sets this each frame.
var pace := 0.0
## 0 calm, 1 leaning hard into the harness.
var effort := 0.0
## 0 fresh, 1 worn out. Tired dogs drop their heads.
var fatigue := 0.0
## Height above the snow during a leap.
var leap := 0.0
## 1 while the dog looks at something beside the trail. `look_side` is 1 for right.
var distracted := 0.0
var look_side := 1.0
## Where a resting dog turns its head, radians, left positive.
var gaze := 0.0
## 1 sits the dog down.
var sit := 0.0
## How wildly the dog lunges at the start. Fiery dogs lunge more.
var spirit := 1.0

var _body: Node3D
var _head: Node3D
var _tail: Node3D
var _uppers: Array[Node3D] = []
var _lowers: Array[Node3D] = []
var _phase := 0.0
var _clock := 0.0
var _mood := 0.0
var _turned := 0.0
var _gesture := &""
var _gesture_time := 0.0
var _gesture_length := 1.0
var _patches := FastNoiseLite.new()


func setup(p_look: DogLook, start_phase: float) -> void:
	look = p_look
	_phase = start_phase
	_mood = start_phase * 9.0
	_clock = start_phase * 5.0
	scale = Vector3.ONE * look.size
	_patches.seed = look.patch_seed
	_patches.frequency = 1.0
	_body = _joint(self, Vector3.ZERO)
	_mesh(_body, _torso())
	_head = _joint(_body, HEAD)
	_mesh(_head, _head_mesh())
	_tail = _joint(_body, TAIL)
	_mesh(_tail, _tail_mesh())
	var front_upper := _limb([[Vector3(0, 0.05, 0.01), 0.055, 0.085], [Vector3(0, -0.07, 0.015), 0.055, 0.072], [Vector3(0, -0.21, 0.02), 0.04, 0.046]], 0.0)
	var front_lower := _limb([[Vector3(0, 0.02, 0), 0.038, 0.044], [Vector3(0, -0.12, 0), 0.032, 0.034], [Vector3(0, -0.18, -0.005), 0.034, 0.038], [Vector3(0, -0.2, -0.03), 0.044, 0.06], [Vector3(0, -0.23, -0.035), 0.042, 0.058], [Vector3(0, -0.235, -0.035), 0.0, 0.0]], 0.6)
	var hind_upper := _limb([[Vector3(0, 0.06, 0.0), 0.06, 0.12], [Vector3(0, -0.07, -0.01), 0.064, 0.115], [Vector3(0, -0.21, 0.045), 0.042, 0.056]], 0.0)
	var hind_lower := _limb([[Vector3(0, 0.025, 0), 0.04, 0.052], [Vector3(0, -0.07, 0.04), 0.032, 0.038], [Vector3(0, -0.19, 0.005), 0.032, 0.036], [Vector3(0, -0.215, -0.02), 0.043, 0.06], [Vector3(0, -0.25, -0.025), 0.041, 0.058], [Vector3(0, -0.255, -0.025), 0.0, 0.0]], 0.6)
	for i in 4:
		var front := i < 2
		var at := SHOULDER if front else HIP
		at.x *= -1.0 if i % 2 == 0 else 1.0
		var upper := _joint(_body, at)
		_mesh(upper, front_upper if front else hind_upper)
		var lower := _joint(upper, Vector3(0, -0.21, 0.02 if front else 0.045))
		_mesh(lower, front_lower if front else hind_lower)
		_uppers.append(upper)
		_lowers.append(lower)


## Plays a short movement: howl, bow, eat, shake, or nuzzle.
func gesture(kind: StringName, seconds: float) -> void:
	_gesture = kind
	_gesture_time = seconds
	_gesture_length = seconds


func is_busy() -> bool:
	return _gesture_time > 0.0


## World position where the tug line meets the harness.
func tug_point() -> Vector3:
	return _body.global_transform * Vector3(0, 0.6, 0.3)


func collar_point() -> Vector3:
	return _body.global_transform * Vector3(0, 0.62, -0.36)


func muzzle_point() -> Vector3:
	return _head.global_transform * Vector3(0, 0.12, -0.42)


func animate(dt: float) -> void:
	_clock += dt
	var moving := smoothstep(0.2, 1.5, pace)
	var gallop := smoothstep(7.0, 9.5, pace)
	var stride := lerpf(1.7, 4.2, smoothstep(2.0, 13.0, pace)) * look.stride * look.size
	_phase = fposmod(_phase + pace / stride * dt, 1.0)
	var cycle := _phase * TAU

	var reach := lerpf(0.0, lerpf(0.5, 0.85, gallop), moving)
	for i in 4:
		var offset := lerpf(TROT[i], GALLOP[i], gallop)
		var a := (_phase + offset) * TAU
		var front := i < 2
		var swing := sin(a) * reach
		# The joint folds while the leg swings forward, then straightens to push.
		var fold := maxf(cos(a), 0.0) * reach * (1.7 if front else 1.4)
		if front:
			_uppers[i].rotation.x = swing + 0.05
			_lowers[i].rotation.x = -fold
		else:
			_uppers[i].rotation.x = swing - 0.12 - effort * 0.12
			_lowers[i].rotation.x = fold * 0.35 + 0.1 - fold * 0.9
		if leap > 0.02:
			var tuck := clampf(leap * 2.0, 0.0, 1.0)
			_uppers[i].rotation.x = lerpf(_uppers[i].rotation.x, 0.9 if front else -0.9, tuck)
			_lowers[i].rotation.x = lerpf(_lowers[i].rotation.x, -0.6 if front else 0.5, tuck)

	var bob := lerpf(absf(sin(cycle)) * 0.018, sin(cycle + 0.6) * 0.045, gallop) * moving
	var rock := lerpf(0.01 * sin(cycle * 2.0), 0.11 * sin(cycle + 2.1), gallop) * moving
	# Eager dogs lunge against the line while they wait for the start.
	var waiting := (1.0 - moving) * (1.0 - fatigue)
	var lunge := maxf(sin(_clock * 5.2 + _mood) * sin(_clock * 0.9 + _mood * 2.0), 0.0) * waiting * (1.0 - sit) * spirit
	_body.position = Vector3(0, bob - 0.02 * effort + lunge * 0.07 + leap, -lunge * 0.05)
	_body.rotation = Vector3(rock - effort * 0.05 * moving + lunge * 0.16, 0, 0)

	var droop := 0.32 * fatigue + 0.18 * gallop
	var glance := sin(_clock * 0.7 + _mood) * sin(_clock * 0.31 + _mood * 3.0)
	_head.rotation = Vector3(-droop - rock * 0.7 + sin(_clock * 9.0 + _mood) * 0.018, glance * lerpf(0.75, 0.12, moving), 0)
	var wag := sin(_clock * 11.0 + _mood) * lerpf(0.4, 0.08, moving)
	_tail.rotation = Vector3(lerpf(0.0, 0.55, gallop) * (1.2 - look.tail_curl) + bob * 3.0 + fatigue * 0.5, wag, 0)
	_turned = lerpf(_turned, distracted, 1.0 - exp(-7.0 * dt))
	_head.rotation.y += -look_side * _turned * 0.95 + gaze * (1.0 - moving)
	_head.rotation.x += _turned * 0.3
	_pose_sit(sit * (1.0 - moving))
	_pose_gesture(dt)


## Hips drop, the back tilts up, and the hind legs fold.
func _pose_sit(amount: float) -> void:
	if amount < 0.01:
		return
	_body.rotation.x += 0.62 * amount
	_body.position += Vector3(0, -0.05, -0.1) * amount
	_head.rotation.x -= 0.5 * amount
	for i in 4:
		if i < 2:
			_uppers[i].rotation.x = lerpf(_uppers[i].rotation.x, -0.62, amount)
			_lowers[i].rotation.x = lerpf(_lowers[i].rotation.x, 0.0, amount)
		else:
			_uppers[i].rotation.x = lerpf(_uppers[i].rotation.x, 1.13, amount)
			_lowers[i].rotation.x = lerpf(_lowers[i].rotation.x, -1.95, amount)
	_tail.rotation.x -= 0.9 * amount


func _pose_gesture(dt: float) -> void:
	if _gesture_time <= 0.0:
		return
	_gesture_time -= dt
	var t := 1.0 - _gesture_time / _gesture_length
	var amount := smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.82, 1.0, t))
	match _gesture:
		&"howl":
			_head.rotation.x = lerpf(_head.rotation.x, 0.95 + sin(_clock * 3.0) * 0.05, amount)
			_head.rotation.y *= 1.0 - amount
		&"bow":
			# Elbows down, rump up, tail going.
			_body.rotation.x -= 0.42 * amount
			_body.position.y -= 0.09 * amount
			for i in 2:
				_uppers[i].rotation.x = lerpf(_uppers[i].rotation.x, 1.25, amount)
				_lowers[i].rotation.x = lerpf(_lowers[i].rotation.x, 0.55, amount)
			for i in [2, 3]:
				_uppers[i].rotation.x += 0.42 * amount
			_head.rotation.x += 0.5 * amount
			_body.position.y += absf(sin(_clock * 9.0)) * 0.03 * amount
		&"eat":
			_head.rotation.x = lerpf(_head.rotation.x, -1.05 + sin(_clock * 14.0) * 0.07, amount)
			_head.rotation.y *= 1.0 - amount
			_body.rotation.x -= 0.1 * amount
		&"shake":
			var twist := sin(_clock * 34.0) * 0.28 * amount
			_body.rotation.z = twist
			_head.rotation.z = -twist * 1.3
		&"nuzzle":
			_head.rotation.x = lerpf(_head.rotation.x, 0.42 + sin(_clock * 5.0) * 0.12, amount)
			_head.rotation.z = sin(_clock * 2.6) * 0.3 * amount
			_body.rotation.z = sin(_clock * 2.6) * 0.05 * amount
	if _gesture != &"shake":
		_tail.rotation.y = lerpf(_tail.rotation.y, sin(_clock * 17.0) * 0.6, amount * (0.0 if _gesture == &"howl" else 1.0))
	if _gesture_time <= 0.0:
		_body.rotation.z = 0.0
		_head.rotation.z = 0.0


# --- Model ------------------------------------------------------------------

func _joint(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node


func _mesh(parent: Node3D, mesh: Mesh) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	parent.add_child(instance)


## Coat colour at a point of the body. `t` runs from rump to chest.
func _coat(t: float, normal: Vector3) -> Color:
	var up := normal.y
	match look.pattern:
		"solid":
			return look.belly.lerp(look.back, smoothstep(-0.95, -0.55, up))
		"blanket":
			return look.belly.lerp(look.back, smoothstep(-0.35, 0.0, up))
		"sable":
			# Dark guard hairs along the spine that fade out down the sides.
			var flank := look.belly.lerp(look.side, smoothstep(-0.8, -0.3, up))
			return flank.lerp(look.back, smoothstep(0.55, 1.0, up) * 0.9)
		"patches":
			var spot := _patches.get_noise_3d(normal.x * 0.8, up * 0.6, t * 3.4)
			return look.belly.lerp(look.back, smoothstep(0.0, 0.1, spot + up * 0.12))
	var flank := look.belly.lerp(look.side, smoothstep(-0.55, -0.1, up))
	return flank.lerp(look.back, smoothstep(0.15, 0.6, up))


func _torso() -> ArrayMesh:
	var kit := MeshKit.new()
	var wide := look.build * look.fur
	var rings := [
		[Vector3(0, 0.51, 0.455), 0.0, 0.0], [Vector3(0, 0.51, 0.45), 0.03, 0.03], [Vector3(0, 0.505, 0.42), 0.095, 0.1],
		[Vector3(0, 0.49, 0.33), 0.135, 0.15], [Vector3(0, 0.485, 0.18), 0.138, 0.148],
		[Vector3(0, 0.475, 0.02), 0.15, 0.168], [Vector3(0, 0.46, -0.14), 0.165, 0.2],
		[Vector3(0, 0.465, -0.28), 0.165, 0.21], [Vector3(0, 0.5, -0.38), 0.135, 0.17],
		[Vector3(0, 0.53, -0.45), 0.07, 0.09], [Vector3(0, 0.54, -0.47), 0.01, 0.01],
	]
	for ring: Array in rings:
		ring[1] *= wide
		ring[2] *= look.fur
	# Patches need more rings to keep a clear edge.
	kit.loft(_finer(rings, 4) if look.pattern == "patches" else rings, 18, _coat)
	# Harness: a padded chest band and two straps that meet over the tail.
	var girth := 0.172 * wide + 0.002
	kit.loft([[Vector3(0, 0.464, -0.255), girth, 0.213 * look.fur + 0.002], [Vector3(0, 0.462, -0.2), girth, 0.212 * look.fur + 0.002]], 18, look.harness)
	for x: float in [-1.0, 1.0]:
		kit.rod(Vector3(x * 0.075, 0.43 + 0.212 * look.fur, -0.22), Vector3(0, 0.485 + 0.153 * look.fur, 0.3), 0.012, look.harness, 4)
	return kit.build()


func _head_mesh() -> ArrayMesh:
	var kit := MeshKit.new()
	# Neck with a thick ruff.
	var ruff := look.fur * look.fur
	kit.loft([
		[Vector3(0, -0.09, 0.08), 0.12 * ruff, 0.13 * ruff], [Vector3(0, -0.01, -0.01), 0.128 * ruff, 0.138 * ruff],
		[Vector3(0, 0.07, -0.09), 0.115 * ruff, 0.12 * ruff], [Vector3(0, 0.125, -0.15), 0.088, 0.085],
	], 14, _coat)
	# The muzzle and brows are pale. The crown keeps the back colour.
	var face := func(t: float, normal: Vector3) -> Color:
		match look.face:
			"open":
				return look.mask.lerp(look.back, smoothstep(0.75, 0.95, normal.y) * (1.0 - t))
			"dark":
				return look.back.lerp(look.back.darkened(0.45), smoothstep(0.5, 0.7, t))
			"blaze":
				var stripe := (1.0 - smoothstep(0.16, 0.34, absf(normal.x))) * smoothstep(-0.2, 0.3, normal.y)
				return look.back.lerp(look.mask, maxf(stripe, smoothstep(0.55, 0.7, t)))
		var crown := look.mask.lerp(look.back, smoothstep(0.25, 0.65, normal.y))
		return crown.lerp(look.mask, smoothstep(0.45, 0.62, t) * (0.85 if absf(normal.x) > 0.25 else 0.45))
	kit.loft([
		[Vector3(0, 0.155, -0.06), 0.01, 0.01], [Vector3(0, 0.155, -0.09), 0.075, 0.07],
		[Vector3(0, 0.16, -0.17), 0.108, 0.093], [Vector3(0, 0.155, -0.235), 0.096, 0.082],
		[Vector3(0, 0.14, -0.275), 0.062, 0.058], [Vector3(0, 0.13, -0.3), 0.05, 0.046],
		[Vector3(0, 0.125, -0.36), 0.044, 0.04], [Vector3(0, 0.122, -0.4), 0.034, 0.032], [Vector3(0, 0.122, -0.415), 0.0, 0.0],
	], 16, face)
	kit.ball(Vector3(0, 0.142, -0.406), Vector3(0.02, 0.015, 0.015), Color("15151a"), 4, 6)
	kit.ball(Vector3(0, 0.086, -0.36), Vector3(0.02, 0.007, 0.05), Color("d76a72"), 4, 6)
	for x: float in [-1.0, 1.0]:
		_eye(kit, x, look.other_eye if x > 0.0 and look.other_eye.a > 0.5 else look.eyes)
		var ear := Vector3(x * 0.066, 0.215, -0.14)
		var e := look.ear_size
		if look.tipped_ears:
			# The tip folds forward and out.
			kit.loft([[ear, 0.044 * e, 0.026], [ear + Vector3(x * 0.012, 0.055 * e, 0.0), 0.034 * e, 0.018], [ear + Vector3(x * 0.03, 0.075 * e, -0.016), 0.026 * e, 0.014], [ear + Vector3(x * 0.052, 0.045 * e, -0.045), 0.004, 0.004]], 6, look.back, Vector3.FORWARD)
			continue
		kit.loft([[ear, 0.042 * e, 0.026], [ear + Vector3(x * 0.006, 0.05 * e, 0.0), 0.031 * e, 0.018], [ear + Vector3(x * 0.01, 0.1 * e, 0.005), 0.003, 0.003]], 6, look.back, Vector3.FORWARD)
		kit.loft([[ear + Vector3(0, 0.005, -0.014), 0.022 * e, 0.012], [ear + Vector3(x * 0.01, 0.085 * e, -0.008), 0.004, 0.004]], 5, look.mask.lerp(Color("c99a94"), 0.5), Vector3.FORWARD)
	return kit.build()


## An eye a little wider than tall: a dark rim, the iris, the pupil, and a glint. Each one stands a little prouder
## than the last, so all of them show from the front and from the side.
func _eye(kit: MeshKit, x: float, iris: Color) -> void:
	var at := Vector3(x * 0.06, 0.182, -0.25)
	var out := Vector3(x * 0.52, 0.22, -0.82).normalized()
	kit.ball(at, Vector3(0.0235, 0.0168, 0.0235), Color("101014"), 7, 10)
	kit.ball(at + out * 0.0085, Vector3(0.0182, 0.0138, 0.0182), iris, 7, 10)
	kit.ball(at + out * 0.0175, Vector3(0.0108, 0.0104, 0.0108), Color("08080b"), 6, 8)
	kit.ball(at + out * 0.0258 + Vector3(0.003, 0.0052, 0), Vector3(0.0032, 0.0032, 0.0032), Color.WHITE, 4, 6)


func _tail_mesh() -> ArrayMesh:
	var rings := []
	var p := Vector3.ZERO
	var angle := lerpf(0.35, 1.0, look.tail_curl)
	const PARTS := 9
	for i in PARTS + 1:
		var t := float(i) / PARTS
		var radius := 0.032 + 0.05 * look.fur * look.fur * sin(PI * minf(t * 0.95 + 0.08, 1.0))
		rings.append([p, radius, radius])
		angle += lerpf(0.05, 0.36, look.tail_curl)
		p += Vector3(0, sin(angle), cos(angle)) * 0.052
	rings.append([p, 0.004, 0.004])
	var paint := func(t: float, normal: Vector3) -> Color:
		var pale := smoothstep(0.6, 0.9, t) * look.tail_tip
		return look.back.lerp(look.belly, clampf(pale + 0.35 * maxf(-normal.z, 0.0) * look.tail_tip, 0.0, 1.0))
	return MeshKit.new().loft(rings, 8, paint, Vector3.RIGHT).build()


func _limb(rings: Array, paleness: float) -> ArrayMesh:
	var paint := func(t: float, _normal: Vector3) -> Color:
		var upper := look.back if look.pattern in ["solid", "blanket"] else (look.belly if look.pattern == "patches" else look.side)
		return upper.lerp(look.belly, clampf(paleness + t * 0.45, 0.0, 1.0) * lerpf(0.35, 1.25, look.socks))
	return MeshKit.new().loft(rings, 7, paint, Vector3.FORWARD).build()


## Adds rings between the given ones along straight lines.
static func _finer(rings: Array, parts: int) -> Array:
	var out := []
	for i in rings.size() - 1:
		for n in parts:
			var t := float(n) / parts
			out.append([rings[i][0].lerp(rings[i + 1][0], t), lerpf(rings[i][1], rings[i + 1][1], t), lerpf(rings[i][2], rings[i + 1][2], t)])
	out.append(rings[-1])
	return out
