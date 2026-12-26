class_name Race
extends Node3D
## Runs one trail from loading to the finish. The simulation steps at a fixed
## rate. Everything on screen is drawn between the last two steps.

enum Phase { LOADING, TITLE, COUNTDOWN, RACING, FINISHED }

const COUNTDOWN := 3.0

var phase := Phase.LOADING
var course: Course
var terrain: Terrain
var sim: SledSim
var time := 0.0
## Set this to let the computer drive. Tests and captures use it. Computer runs
## are not saved as records.
var driver: AutoDriver

var _world: WorldBuilder
var _sled: Sled
var _team: DogTeam
var _camera: ChaseCamera
var _fx: SnowFx
var _audio: SledAudio
var _sun: DirectionalLight3D
var _noise: NoiseTexture2D
var _hud: RaceHud
var _menus: Menus
var _touch: TouchControls
var _countdown := 0.0
var _coast := 0.0
var _title_clock := 0.0
var _camera_blend := 0.0

var _from := Vector2.ZERO
var _from_yaw := 0.0
var _from_height := 0.0


func _ready() -> void:
	_build_stage()
	var trail_seed := Records.last_seed
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--trail="):
			trail_seed = int(arg.get_slice("=", 1))
	load_trail(trail_seed if trail_seed > 0 else 2026)


# --- Setup ------------------------------------------------------------------

func _build_stage() -> void:
	var texture := FastNoiseLite.new()
	texture.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	texture.frequency = 0.022
	texture.fractal_octaves = 4
	_noise = NoiseTexture2D.new()
	_noise.noise = texture
	_noise.seamless = true
	_noise.width = 256
	_noise.height = 256
	_noise.generate_mipmaps = true

	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://shaders/winter_sky.gdshader")
	sky_material.set_shader_parameter("noise", _noise)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = Sky.new()
	environment.sky.sky_material = sky_material
	environment.sky.radiance_size = Sky.RADIANCE_SIZE_64
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("9fbbe6")
	environment.ambient_light_energy = 0.5
	environment.fog_enabled = true
	environment.fog_light_color = Color("c3cfe6")
	environment.fog_density = 0.0036
	environment.fog_sun_scatter = 0.25
	environment.fog_sky_affect = 0.0
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 1.6
	var holder := WorldEnvironment.new()
	holder.environment = environment
	add_child(holder)

	_sun = DirectionalLight3D.new()
	_sun.light_color = Color("ffd9ae")
	_sun.light_energy = 0.92
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_split_1 = 0.22
	_sun.directional_shadow_max_distance = 80.0
	_sun.shadow_bias = 0.05
	_sun.shadow_normal_bias = 1.5
	add_child(_sun)
	# A low sun ahead and to the right gives long shadows across the trail.
	_sun.look_at_from_position(Vector3(0.75, 0.36, -0.62), Vector3.ZERO)

	_sled = Sled.new()
	add_child(_sled)
	_team = DogTeam.new()
	add_child(_team)
	_fx = SnowFx.new()
	add_child(_fx)
	_audio = SledAudio.new()
	add_child(_audio)
	_camera = ChaseCamera.new()
	add_child(_camera)
	_camera.make_current()

	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = RaceHud.new()
	layer.add_child(_hud)
	_touch = TouchControls.new()
	layer.add_child(_touch)
	_menus = Menus.new()
	layer.add_child(_menus)
	_menus.race_pressed.connect(start_countdown)
	_menus.restart_pressed.connect(restart)
	_menus.new_trail_pressed.connect(new_trail)
	_menus.pause_pressed.connect(set_paused.bind(true))
	_menus.resume_pressed.connect(set_paused.bind(false))


func load_trail(trail_seed: int) -> void:
	phase = Phase.LOADING
	_set_race_ui(false)
	_menus.show_loading(0.0)
	if _world:
		_world.queue_free()
		_world = null
	sim = null
	_hud.sim = null
	await get_tree().process_frame
	await get_tree().process_frame
	course = CourseGenerator.new().generate(trail_seed)
	terrain = Terrain.new(course)
	await _run_steps(terrain.build_steps(), 0.05, 0.4)
	_world = WorldBuilder.new(terrain, _noise)
	add_child(_world)
	await _run_steps(_world.build_steps(), 0.4, 1.0)
	if driver == null:
		Records.remember_seed(trail_seed)
	sim = SledSim.new(course, terrain, load("res://data/standard_sled.tres"))
	_hud.sim = sim
	_reset_run()
	phase = Phase.TITLE
	_title_clock = 0.0
	_menus.show_title(course, Records.best_for(trail_seed))


func _run_steps(steps: Array[Callable], from: float, to: float) -> void:
	var frame_began := Time.get_ticks_msec()
	for i in steps.size():
		steps[i].call()
		if Time.get_ticks_msec() - frame_began > 30:
			_menus.show_loading(lerpf(from, to, float(i + 1) / steps.size()))
			await get_tree().process_frame
			frame_began = Time.get_ticks_msec()


func _reset_run() -> void:
	sim.held = true
	sim.place_at(course.start_s, 0.0)
	sim.stamina = 1.0
	sim.events.clear()
	sim.steer = 0.0
	sim.hike = 0.0
	sim.brake = 0.0
	sim.boost = false
	time = 0.0
	_remember_pose()
	_team.snap(sim.yaw)
	_camera.snap(sim)
	_fx.clear_tracks()
	_hud.time = 0.0
	_hud.best = Records.best_for(course.trail_seed)


# --- Flow -------------------------------------------------------------------

func start_countdown() -> void:
	_reset_run()
	phase = Phase.COUNTDOWN
	_countdown = COUNTDOWN
	_menus.show_racing()
	_set_race_ui(true)
	_call_count()


func _call_count() -> void:
	_hud.say(str(ceili(_countdown)), UiKit.SNOW, 0.8)
	_audio.chime()


func restart() -> void:
	get_tree().paused = false
	_camera_blend = 1.0
	start_countdown()


func new_trail() -> void:
	get_tree().paused = false
	load_trail(randi_range(1, 99999))


func set_paused(paused: bool) -> void:
	if phase != Phase.COUNTDOWN and phase != Phase.RACING:
		return
	get_tree().paused = paused
	_set_race_ui(not paused)
	if paused:
		_menus.show_pause()
	else:
		_menus.show_racing()


func _set_race_ui(on: bool) -> void:
	_hud.visible = on
	_touch.visible = on and GameInput.device == GameInput.Device.TOUCH
	if not on:
		_touch.reset()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_GO_BACK_REQUEST]:
		if is_node_ready() and driver == null and not get_tree().paused:
			set_paused(true)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"camera"):
		_camera.next_view()
	elif event.is_action_pressed(&"pause"):
		set_paused(true)
	elif event.is_action_pressed(&"restart") and phase in [Phase.RACING, Phase.FINISHED]:
		restart()
	elif event.is_action_pressed(&"new_trail") and phase in [Phase.TITLE, Phase.FINISHED]:
		new_trail()


func _physics_process(delta: float) -> void:
	if sim == null:
		return
	_remember_pose()
	match phase:
		Phase.COUNTDOWN:
			var before := ceili(_countdown)
			_countdown -= delta
			if _countdown <= 0.0:
				phase = Phase.RACING
				sim.held = false
				_hud.say("Hike!", UiKit.GOLD, 1.0)
				_audio.chime(1.5)
			elif ceili(_countdown) != before:
				_call_count()
		Phase.RACING:
			if driver:
				driver.drive(sim, delta)
			else:
				sim.steer = GameInput.steer
				sim.hike = GameInput.hike
				sim.brake = GameInput.brake
				sim.boost = GameInput.boost
		Phase.FINISHED:
			_coast += delta
			sim.steer = 0.0
			sim.hike = 0.0
			sim.boost = false
			sim.brake = smoothstep(0.8, 3.0, _coast)
	var before_s := sim.s
	sim.step(delta)
	if phase == Phase.RACING:
		time += delta
		if sim.s >= course.finish_s:
			# Take back the part of the step that lies past the line.
			time -= delta * clampf((sim.s - course.finish_s) / maxf(sim.s - before_s, 0.001), 0.0, 1.0)
			_finish()
		_hud.time = time
	_read_events()


func _finish() -> void:
	phase = Phase.FINISHED
	_coast = 0.0
	var previous := Records.best_for(course.trail_seed)
	if driver == null:
		Records.submit(course.trail_seed, time)
	_audio.chime(2.0)
	_set_race_ui(false)
	_menus.show_finish(time, course.par_time, previous)


func _read_events() -> void:
	for event in sim.events:
		var at := terrain.to_world(sim.position, 0.2)
		var strength: float = event[1]
		match event[0]:
			SledSim.Event.HIT:
				_camera.shake(0.4 + strength)
				_audio.thud(strength)
				_fx.burst(at, strength)
				if GameInput.device == GameInput.Device.TOUCH:
					Input.vibrate_handheld(60)
				else:
					Input.start_joy_vibration(0, 0.4, strength, 0.25)
			SledSim.Event.DRIFT:
				_camera.shake(0.45)
				_audio.thud(0.2)
				_fx.burst(at, 0.9)
			SledSim.Event.LAND:
				_camera.shake(0.25 + strength * 0.5)
				_audio.thud(strength * 0.6)
				_fx.burst(at, strength)
			SledSim.Event.SPILL:
				_hud.say("Tipped over", UiKit.RED)
				_camera.shake(1.0)
				_audio.thud(1.0)
				_fx.burst(at, 1.0)
			SledSim.Event.RECOVER:
				_remember_pose()
	sim.events.clear()


# --- Drawing ----------------------------------------------------------------

func _remember_pose() -> void:
	_from = sim.position
	_from_yaw = sim.yaw
	_from_height = sim.height


func _process(delta: float) -> void:
	if sim == null:
		return
	var t := Engine.get_physics_interpolation_fraction()
	var plan := _from.lerp(sim.position, t)
	var yaw := lerp_angle(_from_yaw, sim.yaw, t)
	var at := Vector3(plan.x, lerpf(_from_height, sim.height, t), plan.y)
	_pose_sled(delta, at, plan, yaw)
	_team.follow(delta, sim, plan, yaw, _sled.bridle_point())
	_fx.follow(sim, plan, yaw, _team, _camera.position)
	_audio.follow(delta, sim)
	_camera.follow(delta, sim, at, yaw)
	if phase == Phase.TITLE:
		_title_clock += delta
		_camera_blend = 0.0
		_title_view()
	elif _camera_blend < 1.0:
		# Swing from the title view to the chase view during the countdown.
		var chase := _camera.global_transform
		_title_view()
		_camera_blend = minf(_camera_blend + delta / 1.8, 1.0)
		_camera.global_transform = _camera.global_transform.interpolate_with(chase, smoothstep(0.0, 1.0, _camera_blend))
	var mountains := _world.get_node_or_null("Mountains") as Node3D
	if mountains:
		mountains.position = Vector3(_camera.position.x, _camera.position.y * 0.94, _camera.position.z)


func _pose_sled(delta: float, at: Vector3, plan: Vector2, yaw: float) -> void:
	var forward := Course.forward(yaw)
	var right := Course.right(yaw)
	var pitch := atan2(terrain.height_at(plan + forward) - terrain.height_at(plan - forward), 2.0)
	var bank := atan2(terrain.height_at(plan + right * 0.5) - terrain.height_at(plan - right * 0.5), 1.0)
	if sim.airborne:
		pitch = _sled.rotation.x + clampf(sim.climb_rate * 0.01, -0.02, 0.02)
	var smooth := 1.0 - exp(-14.0 * delta)
	_sled.position = at
	_sled.rotation = Vector3(lerpf(_sled.rotation.x, pitch, smooth), yaw, lerpf(_sled.rotation.z, bank, smooth))
	# A slide to the right lifts the left runner, and the sled rolls right.
	var tilt := sim.tip * sim.tip * 0.6
	if sim.spilled > 0.0:
		var since := sim.tuning.spill_time - sim.spilled
		tilt = lerpf(0.6, 1.45, smoothstep(0.0, 0.3, since)) * smoothstep(0.0, 0.45, sim.spilled)
	_sled.animate(delta, sim.steer, tilt * sim.tip_side, sim.brake, sim.speed())


## A slow look at the team from the front while they wait.
func _title_view() -> void:
	var forward := Course.forward(sim.yaw)
	var right := Course.right(sim.yaw)
	var sway := sin(_title_clock * 0.25) * 0.9
	var eye := sim.position + forward * 8.1 - right * (1.7 + sway)
	var focus := sim.position + forward * 2.6 + right * 2.3
	_camera.position = terrain.to_world(eye, 0.95)
	_camera.look_at(terrain.to_world(focus, 0.95))
	_camera.fov = 50.0
