class_name Race
extends Node3D
## Runs one trail from loading to the finish. The simulation steps at a fixed
## rate. Everything on screen is drawn between the last two steps.

enum Phase { LOADING, TITLE, COUNTDOWN, RACING, FINISHED, KENNEL }

const COUNTDOWN := 3.0

var phase := Phase.LOADING
var plan: TrailPlan
var course: Course
var terrain: Terrain
var sim: SledSim
var time := 0.0
## Set this to let the computer drive. Tests and captures use it. Computer runs
## are not saved as records, and the dogs learn nothing from them.
var driver: AutoDriver

var _world: WorldBuilder
var _sled: Sled
var _team: DogTeam
var _camera: ChaseCamera
var _fx: SnowFx
var _audio: SledAudio
var _sky: Atmosphere
var _noise: NoiseTexture2D
var _hud: RaceHud
var _menus: Menus
var _touch: TouchControls
var _kennel: KennelScreen
var _yard: KennelYard
var _wildlife: Wildlife
## Forks that the player has been told about.
var _forks_called := 0
var _gust_called := -1000.0
## Par for this trail and this size of team.
var _par := 0.0
var _spills := 0
var _bark_wait := 0.0
var _countdown := 0.0
## Seconds until the next line in the race log.
var _note_wait := 0.0
var _coast := 0.0
var _title_clock := 0.0
var _camera_blend := 0.0

var _from := Vector2.ZERO
var _from_yaw := 0.0
var _from_height := 0.0


func _ready() -> void:
	CrashReport.keep_last()
	_build_stage()
	Graphics.fit(get_window())
	get_window().size_changed.connect(func() -> void: Graphics.fit(get_window()))
	var last := Records.last_plan()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--trail="):
			last.trail_seed = int(arg.get_slice("=", 1))
		for key: String in ["region", "weather", "time"]:
			if arg.begins_with("--%s=" % key):
				last.set(key, StringName(arg.get_slice("=", 1)))
	load_trail(TrailPlan.create(last.trail_seed, last.region, last.weather, last.time))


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

	_sky = Atmosphere.new(_noise)
	add_child(_sky)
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
	_menus.kennel_pressed.connect(open_kennel)
	_menus.trail_chosen.connect(func(region: StringName, weather: StringName, time_of_day: StringName) -> void:
		Records.remember_choices(region, weather, time_of_day)
		new_trail())
	_kennel = KennelScreen.new()
	layer.add_child(_kennel)
	_kennel.closed.connect(close_kennel)
	_kennel.dog_picked.connect(func(index: int) -> void:
		_yard.fill(KennelStore.kennel.dogs)
		_yard.look_at_dog(index))
	_kennel.cared.connect(func(kind: StringName) -> void:
		_yard.react(kind)
		if kind != &"feed":
			_audio.voice(&"bark", _yard.focus_size()))


func load_trail(p_plan: TrailPlan) -> void:
	phase = Phase.LOADING
	Graphics.pace(true)
	plan = p_plan
	_set_race_ui(false)
	_menus.show_loading(0.0)
	if _world:
		_world.queue_free()
		_world = null
		_wildlife.queue_free()
		_wildlife = null
	sim = null
	_hud.sim = null
	await get_tree().process_frame
	await get_tree().process_frame
	course = plan.build()
	terrain = Terrain.new(course)
	await _run_steps(terrain.build_steps(), 0.05, 0.4)
	_world = WorldBuilder.new(terrain, _noise, _sky)
	add_child(_world)
	await _run_steps(_world.build_steps(), 0.4, 1.0)
	if driver == null:
		Records.remember_plan(plan)
	_wildlife = Wildlife.new(terrain)
	add_child(_wildlife)
	_dress_for_weather()
	_show_title()


func _dress_for_weather() -> void:
	_sky.apply(course.conditions)
	_fx.set_weather(course.conditions, _sky.paint)
	_audio.set_weather(course.conditions)
	_sled.light_lamp(course.conditions.time == &"night")


func _show_title() -> void:
	_reset_run()
	phase = Phase.TITLE
	Graphics.pace(false)
	_title_clock = 0.0
	_menus.show_title(plan, course, _par, Records.best_for(plan.key()), KennelStore.kennel.team())


func _run_steps(steps: Array[Callable], from: float, to: float) -> void:
	var frame_began := Time.get_ticks_msec()
	for i in steps.size():
		steps[i].call()
		if Time.get_ticks_msec() - frame_began > 30:
			_menus.show_loading(lerpf(from, to, float(i + 1) / steps.size()))
			await get_tree().process_frame
			frame_began = Time.get_ticks_msec()


## Every run starts from the kennel as it is now: who is in harness, where, and how
## rested they are.
func _reset_run() -> void:
	var team := KennelStore.kennel.team()
	sim = SledSim.new(course, terrain, load("res://data/standard_sled.tres"), TeamDrive.new(team, course.conditions.temperature))
	_hud.sim = sim
	_team.hitch(team)
	_wildlife.reset()
	_par = course.par_time * TeamRoles.PAR[team.size()]
	_spills = 0
	_forks_called = 0
	_gust_called = -1000.0
	time = 0.0
	_remember_pose()
	_team.snap(sim.yaw)
	_camera.snap(sim)
	_fx.clear_tracks()
	_hud.time = 0.0
	_hud.par = _par
	_hud.best = Records.best_for(plan.key())


# --- Flow -------------------------------------------------------------------

func start_countdown() -> void:
	_reset_run()
	phase = Phase.COUNTDOWN
	Graphics.pace(true)
	_countdown = COUNTDOWN
	_menus.show_racing()
	_set_race_ui(true)
	_call_count()
	var singer := _team.howl()
	if singer:
		_audio.voice(&"howl", singer.look.size)


func _call_count() -> void:
	_hud.say(str(ceili(_countdown)), UiKit.SNOW, 0.8)
	_audio.chime()


func restart() -> void:
	get_tree().paused = false
	_camera_blend = 1.0
	start_countdown()


func new_trail() -> void:
	get_tree().paused = false
	load_trail(TrailPlan.create(randi_range(1, 99999), Records.region, Records.weather, Records.time))


func open_kennel() -> void:
	if _yard == null:
		_yard = KennelYard.new(_noise, _sky)
		add_child(_yard)
	phase = Phase.KENNEL
	Graphics.pace(false)
	_set_race_ui(false)
	_show_trail(false)
	_sky.apply_yard()
	_menus.hide_all()
	_yard.fill(KennelStore.kennel.dogs)
	_yard.enter()
	_kennel.open()


func close_kennel() -> void:
	_kennel.hide()
	_yard.hide()
	_show_trail(true)
	_camera.make_current()
	_dress_for_weather()
	_show_title()


func _show_trail(on: bool) -> void:
	for node: Node3D in [_world, _sled, _team, _fx, _wildlife]:
		node.visible = on


func set_paused(paused: bool) -> void:
	if phase != Phase.COUNTDOWN and phase != Phase.RACING:
		return
	get_tree().paused = paused
	Graphics.pace(not paused)
	_set_race_ui(not paused)
	_note_wait = 0.0
	if paused:
		CrashReport.clear_note()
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
	if sim == null or phase == Phase.KENNEL:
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
				sim.on_by = GameInput.take_on_by()
		Phase.FINISHED:
			_coast += delta
			sim.steer = 0.0
			sim.hike = 0.0
			sim.boost = false
			sim.brake = smoothstep(0.8, 3.0, _coast)
	if phase == Phase.RACING and Graphics.phone() and driver == null:
		_log_race(delta)
	var before_s := sim.s
	sim.step(delta)
	if phase == Phase.RACING:
		time += delta
		if sim.s >= course.finish_s:
			# Take back the part of the step that lies past the line.
			time -= delta * clampf((sim.s - course.finish_s) / maxf(sim.s - before_s, 0.001), 0.0, 1.0)
			_finish()
		_hud.time = time
		_call_ahead()
	_read_events()


## A phone cannot say what happened just before a crash, so the race leaves a trail.
func _log_race(delta: float) -> void:
	_note_wait -= delta
	if _note_wait > 0.0:
		return
	_note_wait = 1.0
	CrashReport.note({
		"trail": plan.key(), "at": roundi(sim.s), "side": snappedf(sim.lateral, 0.1), "time": roundi(time), "kmh": roundi(sim.speed() * 3.6),
		"steer": snappedf(sim.steer, 0.1), "tip": snappedf(sim.tip, 0.01), "spills": _spills, "fps": Engine.get_frames_per_second(),
		"mb": OS.get_static_memory_usage() / 1048576, "gpu_mb": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"view": [get_window().size.x, get_window().size.y], "saved": Time.get_datetime_string_from_system(true),
	})


## Names the routes before a fork, and warns when a strong wind meets open ground.
func _call_ahead() -> void:
	if _forks_called < course.forks.size() and course.forks[_forks_called]["start"] - sim.s < 25.0:
		var icy_left: bool = course.forks[_forks_called]["ice_side"] < 0.0
		_forks_called += 1
		_hud.say("Left: ice.  Right: trail." if icy_left else "Left: trail.  Right: ice.", UiKit.ICE, 3.0)
	elif sim.wind.length() > 9.0 and sim.s - _gust_called > 420.0:
		_gust_called = sim.s
		var across := sim.wind.dot(Course.right(sim.yaw))
		_hud.say("Wind from the left" if across > 5.0 else ("Wind from the right" if across < -5.0 else ("Headwind" if sim.wind.dot(Course.forward(sim.yaw)) < 0.0 else "Tailwind")), UiKit.SNOW, 1.6)


func _finish() -> void:
	phase = Phase.FINISHED
	CrashReport.clear_note()
	_coast = 0.0
	var previous := Records.best_for(plan.key())
	var learned: Array[Dictionary] = []
	if driver == null:
		Records.submit(plan.key(), time)
		learned = KennelStore.kennel.finish_race({
			"seed": course.trail_seed, "time": time, "par": _par, "previous_best": previous,
			"metres": course.race_length(), "temperature": course.conditions.temperature, "spills": _spills,
		})
		KennelStore.save()
	_audio.chime(2.0)
	_set_race_ui(false)
	_menus.show_finish(time, _par, previous, learned)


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
			SledSim.Event.BREAK:
				_hud.say("Broke through!", UiKit.ICE)
				_camera.shake(0.8)
				_audio.crack(1.0)
				_audio.thud(0.7)
				_fx.burst(at, 1.0)
			SledSim.Event.CRACK:
				_camera.shake(0.35)
				_audio.crack(0.5)
			SledSim.Event.LAND:
				_camera.shake(0.25 + strength * 0.5)
				_audio.thud(strength * 0.6)
				_fx.burst(at, strength)
			SledSim.Event.SPILL:
				_spills += 1
				_hud.say("Tipped over", UiKit.RED)
				_camera.shake(1.0)
				_audio.thud(1.0)
				_fx.burst(at, 1.0)
			SledSim.Event.RECOVER:
				_remember_pose()
				if strength > 0.5:
					_team.shake_off()
			SledSim.Event.LOOK:
				var index: int = event[2]
				var seen: Dictionary = course.sightings[sim.team.last_sighting()]
				_hud.say("%s sees a %s" % [_team.profiles[index].dog_name, seen["kind"]], UiKit.GOLD, 1.6)
				_audio.voice(&"bark", _team.dogs[index].look.size)
			SledSim.Event.CALL:
				_hud.say("On by!", UiKit.SNOW, 0.8)
				_audio.whistle()
	sim.events.clear()


# --- Drawing ----------------------------------------------------------------

func _remember_pose() -> void:
	_from = sim.position
	_from_yaw = sim.yaw
	_from_height = sim.height


func _process(delta: float) -> void:
	if sim == null:
		return
	if phase == Phase.KENNEL:
		_audio.follow(delta, sim)
		return
	var t := Engine.get_physics_interpolation_fraction()
	var plan := _from.lerp(sim.position, t)
	var yaw := lerp_angle(_from_yaw, sim.yaw, t)
	var at := Vector3(plan.x, lerpf(_from_height, sim.height, t), plan.y)
	_pose_sled(delta, at, plan, yaw)
	_team.follow(delta, sim, plan, yaw, _sled.bridle_point())
	_fx.follow(delta, sim, plan, yaw, _team, _camera.position, _sled.lamp_pose())
	_audio.follow(delta, sim)
	_wildlife.follow(delta, sim)
	_touch.calling = phase == Phase.RACING and sim.team.any_distracted()
	_excite(delta)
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
	_sky.follow(_camera.position, sim.s)
	var mountains := _world.get_node_or_null("Mountains") as Node3D
	if mountains:
		mountains.position = Vector3(_camera.position.x, _camera.position.y * 0.94, _camera.position.z)


## Dogs bark while they wait at the line. Vocal and fiery teams bark more.
func _excite(delta: float) -> void:
	_bark_wait -= delta
	if _bark_wait > 0.0 or phase != Phase.COUNTDOWN:
		return
	var noise := 0.0
	for dog in _team.profiles:
		noise += dog.temperament / 100.0 + (1.0 if &"vocal" in dog.traits else 0.0)
	_bark_wait = randf_range(0.5, 1.6) / clampf(noise * 0.4, 0.5, 2.0)
	_audio.voice(&"bark", _team.dogs.pick_random().look.size)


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
	var reach := _team.reach()
	var eye := sim.position + forward * (reach + 2.9) - right * (1.7 + sway)
	var focus := sim.position + forward * (reach - 2.6) + right * 2.3
	_camera.position = terrain.to_world(eye, 0.95)
	_camera.look_at(terrain.to_world(focus, 0.95))
	_camera.fov = 50.0
