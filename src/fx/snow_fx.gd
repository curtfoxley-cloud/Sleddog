class_name SnowFx
extends Node3D
## Falling snow, runner spray, paw kicks, breath, and the tracks left behind.

const TRACKS := 420
const TRACK_STEP := 0.55

var _fall: CPUParticles3D
## Snow that the wind drags along the ground.
var _drift: CPUParticles3D
var _wind := Vector2.ZERO
var _lite := false
var _ink: StandardMaterial3D
var _spray: Array[CPUParticles3D] = []
var _paws: CPUParticles3D
var _burst: CPUParticles3D
var _breath: CPUParticles3D
var _tracks: MultiMesh
var _next_track := 0
var _last_track := Vector2.INF


func _ready() -> void:
	_lite = OS.has_feature("mobile") or OS.has_feature("web")
	var lite := _lite
	for i in 2:
		var spray := _emitter(60 if lite else 130, 0.7, 0.13, 0.34)
		spray.spread = 38.0
		spray.gravity = Vector3(0, -5.0, 0)
		spray.scale_amount_curve = _swell()
		_spray.append(spray)
	_paws = _emitter(50 if lite else 90, 0.55, 0.11, 0.6)
	_paws.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_paws.emission_box_extents = Vector3(0.5, 0.03, 1.5)
	_paws.spread = 35.0
	_paws.gravity = Vector3(0, -6.0, 0)
	_burst = _emitter(70, 1.0, 0.26, 0.75)
	_burst.one_shot = true
	_burst.explosiveness = 0.95
	_burst.direction = Vector3.UP
	_burst.spread = 75.0
	_burst.initial_velocity_min = 1.5
	_burst.initial_velocity_max = 5.0
	_burst.gravity = Vector3(0, -6.0, 0)
	_burst.scale_amount_curve = _swell()
	_breath = _emitter(28, 0.9, 0.2, 0.2)
	_breath.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	_breath.initial_velocity_min = 0.1
	_breath.initial_velocity_max = 0.4
	_breath.direction = Vector3.UP
	_breath.gravity = Vector3(0, 0.3, 0)
	_breath.scale_amount_curve = _swell()
	_breath.emitting = true

	var groove := PlaneMesh.new()
	groove.size = Vector2(0.075, 1.0)
	_ink = StandardMaterial3D.new()
	_ink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	groove.material = _ink
	_tracks = MultiMesh.new()
	_tracks.transform_format = MultiMesh.TRANSFORM_3D
	_tracks.mesh = groove
	_tracks.instance_count = TRACKS
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = _tracks
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.custom_aabb = AABB(Vector3(-1e5, -1e4, -1e5), Vector3(2e5, 2e4, 2e5))
	add_child(instance)
	clear_tracks()
	set_weather(Conditions.new(), Color.WHITE)


## Rebuilds the falling snow or rain. `paint` tints everything that takes no light.
func set_weather(conditions: Conditions, paint: Color) -> void:
	_ink.albedo_color = Color(Color(0.42, 0.55, 0.76) * paint, 0.5)
	for emitter: CPUParticles3D in _spray + [_paws, _burst, _breath] as Array[CPUParticles3D]:
		var material: StandardMaterial3D = emitter.mesh.surface_get_material(0)
		material.albedo_color = Color(Color(0.97, 0.98, 1.0) * paint, material.albedo_color.a)
	for old: CPUParticles3D in [_fall, _drift]:
		if old:
			old.queue_free()
	_fall = null
	_drift = null
	_wind = conditions.wind
	var kind := conditions.kind()
	var speed := _wind.length()
	var blow := Vector3(_wind.x, 0, _wind.y)
	var rain: bool = kind.has("rain")
	# A few ice crystals hang in the air on any clear day.
	var amount := lerpf(0.35, 2.4, kind["flakes"]) if not rain else 1.5
	var life := 0.9 if rain else lerpf(5.0, 1.0, smoothstep(3.0, 12.0, speed))
	_fall = _emitter(int((220 if _lite else 420) * amount), life, 0.03, 0.9)
	_fall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	# A storm packs its snow into the space that the camera sees.
	var thick: bool = rain or kind["flakes"] > 0.8
	_fall.emission_box_extents = Vector3(11, 5, 11) if thick else Vector3(17, 6, 17)
	_fall.gravity = Vector3.ZERO
	_fall.preprocess = life
	var push := blow * 0.8 + (Vector3.DOWN * 11.0 if rain else Vector3(0.7, -0.9 - speed * 0.12, 0.2))
	_fall.direction = push.normalized()
	_fall.spread = 3.0 if rain else lerpf(28.0, 10.0, smoothstep(3.0, 12.0, speed))
	_fall.initial_velocity_min = push.length() * 0.8
	_fall.initial_velocity_max = push.length() * 1.25
	var quad: QuadMesh = _fall.mesh
	var flake: StandardMaterial3D = quad.material
	flake.albedo_color = Color(paint, 0.4 if rain else 0.9)
	if rain:
		quad.size = Vector2(0.018, 0.5)
		flake.albedo_texture = null
		flake.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	elif kind["flakes"] > 0.8:
		quad.size = Vector2.ONE * 0.13
	elif kind["flakes"] > 0.2:
		quad.size = Vector2.ONE * 0.08
	_fall.emitting = true
	if speed > 7.0:
		_drift = _emitter(90 if _lite else 220, 1.5, 1.5, 0.3)
		_drift.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		_drift.emission_box_extents = Vector3(17, 0.12, 17)
		_drift.gravity = Vector3.ZERO
		_drift.direction = blow.normalized()
		_drift.spread = 5.0
		_drift.initial_velocity_min = speed * 0.8
		_drift.initial_velocity_max = speed * 1.3
		_drift.mesh.size = Vector2(1.7, 0.5)
		_drift.mesh.material.albedo_color = Color(paint, 0.3)
		_drift.emitting = true


func clear_tracks() -> void:
	for i in TRACKS:
		_tracks.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	_last_track = Vector2.INF


func burst(at: Vector3, strength: float) -> void:
	_burst.position = at
	_burst.scale = Vector3.ONE * lerpf(0.6, 1.3, strength)
	_burst.restart()


func follow(sim: SledSim, at: Vector2, yaw: float, team: DogTeam, view: Vector3) -> void:
	# Emit upwind and ahead, so that the flakes fill the view as they arrive.
	var lead := Vector3(sim.velocity.x, 0, sim.velocity.y) * minf(_fall.lifetime * 0.5, 0.9) - Vector3(_wind.x, 0, _wind.y) * _fall.lifetime * 0.35
	var front := Course.forward(yaw) * 6.0
	_fall.position = view + Vector3(front.x, 2.0, front.y) + lead
	if _drift:
		var ahead := at + sim.velocity * 0.8 - _wind * 0.6 + Course.forward(yaw) * 7.0
		_drift.position = sim.ground.to_world(ahead, 0.25)
		_drift.emitting = sim.wind.length() > 3.5
	var speed := sim.speed()
	var forward := Course.forward(yaw)
	var right := Course.right(yaw)
	var touching := not sim.airborne and speed > 2.5
	var throw := clampf(speed / 16.0, 0.0, 1.0) + absf(sim.slide) * 0.35 + sim.brake * 0.6 + maxf(sim.powder, sim.soft * 0.7) * 0.7
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var spray := _spray[i]
		spray.position = sim.ground.to_world(at - forward * 0.8 + right * side * Sled.HALF_TRACK, 0.05)
		var outward := right * (side * 0.5 + clampf(sim.slide, -3.0, 3.0) * 0.6)
		var out := -forward * 0.5 + outward
		spray.direction = Vector3(out.x, 0.7, out.y).normalized()
		spray.initial_velocity_min = speed * 0.08
		spray.initial_velocity_max = 0.6 + speed * 0.12 + throw * 1.6
		spray.scale_amount_max = 0.7 + throw * 0.8
		spray.emitting = touching and (throw > 0.3 and not (sim.on_ice and sim.brake < 0.1))
	var middle := team.dogs[0].position.lerp(team.dogs[-1].position, 0.5)
	_paws.emission_box_extents.z = maxf((team.reach() - DogTeam.WHEEL) * 0.5 + 0.5, 1.5)
	_paws.position = middle + Vector3(0, 0.06, 0)
	_paws.rotation.y = yaw
	_paws.direction = Vector3(0, 0.8, 0.5)
	_paws.initial_velocity_min = speed * 0.07
	_paws.initial_velocity_max = speed * 0.2
	_paws.emitting = speed > 4.0 and not sim.on_ice
	var mouths := PackedVector3Array()
	for dog in team.dogs:
		mouths.append(dog.muzzle_point())
	_breath.emission_points = mouths

	if sim.airborne or sim.on_ice or sim.spilled > 0.0:
		_last_track = Vector2.INF
	elif _last_track == Vector2.INF:
		_last_track = at
	elif at.distance_to(_last_track) >= TRACK_STEP:
		for side: float in [-1.0, 1.0]:
			_lay_track(sim.ground, at.lerp(_last_track, 0.5) - forward * 0.4 + right * side * Sled.HALF_TRACK, at - _last_track)
		_last_track = at


func _lay_track(ground: Terrain, p: Vector2, along: Vector2) -> void:
	var length := along.length()
	along /= length
	var ahead := ground.to_world(p + along * 0.3)
	var behind := ground.to_world(p - along * 0.3)
	var across := Vector2(-along.y, along.x) * 0.3
	var z := (behind - ahead).normalized()
	var x := (ground.to_world(p + across) - ground.to_world(p - across)).normalized()
	var y := z.cross(x).normalized()
	_tracks.set_instance_transform(_next_track, Transform3D(Basis(y.cross(z).normalized(), y, z * length * 1.03), ground.to_world(p, 0.022)))
	_next_track = (_next_track + 1) % TRACKS


func _emitter(count: int, life: float, size: float, alpha: float) -> CPUParticles3D:
	var emitter := CPUParticles3D.new()
	emitter.amount = count
	emitter.lifetime = life
	emitter.local_coords = false
	emitter.emitting = false
	emitter.scale_amount_min = 0.5
	emitter.scale_amount_max = 1.2
	emitter.lifetime_randomness = 0.4
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = _puff()
	material.albedo_color = Color(0.97, 0.98, 1.0, alpha)
	quad.material = material
	emitter.mesh = quad
	var fade := Gradient.new()
	fade.colors = [Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)]
	fade.offsets = [0.0, 0.12, 1.0]
	emitter.color_ramp = fade
	emitter.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(emitter)
	return emitter


static func _swell() -> Curve:
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.35))
	curve.add_point(Vector2(1, 1.0))
	return curve


static var _puff_texture: GradientTexture2D

static func _puff() -> GradientTexture2D:
	if _puff_texture == null:
		var gradient := Gradient.new()
		gradient.colors = [Color.WHITE, Color(1, 1, 1, 0.5), Color(1, 1, 1, 0)]
		gradient.offsets = [0.0, 0.4, 1.0]
		_puff_texture = GradientTexture2D.new()
		_puff_texture.gradient = gradient
		_puff_texture.fill = GradientTexture2D.FILL_RADIAL
		_puff_texture.fill_from = Vector2(0.5, 0.5)
		_puff_texture.fill_to = Vector2(1.0, 0.5)
		_puff_texture.width = 32
		_puff_texture.height = 32
	return _puff_texture
