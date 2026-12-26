class_name Menus
extends Control
## Title, loading, pause, and finish screens. Emits what the player chose.

signal race_pressed
signal new_trail_pressed
signal restart_pressed
signal resume_pressed
signal pause_pressed
signal kennel_pressed
## The player picked what new trails should be like. Empty names mean "any".
signal trail_chosen(region: StringName, weather: StringName, time: StringName)

const KEYBOARD_HELP := "Steer A D    Hike W    Boost Space    Brake S    On by E"
const GAMEPAD_HELP := "Steer left stick    Hike RT    Boost RB    Brake LT    On by X"
const TOUCH_HELP := "Left thumb steers. Right thumb runs the team."

var _title: Control
var _title_place: Label
var _title_info: Label
var _title_help: Label
var _race_button: Button
var _loading: Control
var _loading_bar: ProgressBar
var _pause: Control
var _resume_button: Button
var _finish: Control
var _finish_head: Label
var _finish_time: Label
var _finish_note: Label
var _again_button: Button
var _gains: Control
var _gain_rows: VBoxContainer
var _pause_button: Button
var _setup: TrailSetup
var _crash: Control
var _crash_button: Button
var _crash_text: Label


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_build_title()
	_build_loading()
	_build_pause()
	_build_finish()
	_build_crash()
	_setup = TrailSetup.new()
	add_child(_setup)
	_setup.done.connect(func(region: StringName, weather: StringName, time: StringName) -> void: trail_chosen.emit(region, weather, time))
	_setup.cancelled.connect(func() -> void:
		_setup.hide()
		_title.show()
		_race_button.grab_focus())
	_pause_button = UiKit.button("II")
	_pause_button.custom_minimum_size = Vector2(72, 66)
	_pause_button.focus_mode = Control.FOCUS_NONE
	_pause_button.pressed.connect(func() -> void: pause_pressed.emit())
	add_child(_pause_button)
	_pause_button.set_anchors_and_offsets_preset(PRESET_TOP_RIGHT, PRESET_MODE_MINSIZE, 24)
	hide_all()


func _process(_delta: float) -> void:
	if _title.visible:
		_title_help.text = [KEYBOARD_HELP, GAMEPAD_HELP, TOUCH_HELP][GameInput.device]


func hide_all() -> void:
	for screen: Control in [_title, _loading, _pause, _finish, _pause_button, _setup, _crash]:
		screen.hide()


func show_loading(progress: float) -> void:
	if not _loading.visible:
		hide_all()
		_loading.show()
	_loading_bar.value = progress


func show_title(plan: TrailPlan, course: Course, par: float, best: float, team: Array[DogProfile]) -> void:
	hide_all()
	_title_place.text = Regions.rule(plan.region)["name"]
	_title_info.text = "%s,  %s,  %d °C\n" % [Weather.TIMES[plan.time]["name"], course.conditions.kind()["name"].to_lower(), int(course.conditions.temperature)]
	_title_info.text += course.conditions.kind()["note"]
	_title_info.text += "\nTrail %d,  %.1f km,  par %s" % [plan.trail_seed, course.race_length() / 1000.0, UiKit.clock(par)]
	if best > 0.0:
		_title_info.text += ",  best %s" % UiKit.clock(best)
	var leaders := "%s and %s lead" % [team[0].dog_name, team[1].dog_name]
	var worn := team.filter(func(dog: DogProfile) -> bool: return dog.energy <= 0.5).size()
	_title_info.text += "\n%d dogs. %s." % [team.size(), leaders]
	if worn:
		_title_info.text += " %d need%s rest." % [worn, "s" if worn == 1 else ""]
	_crash_button.visible = CrashReport.waiting()
	_title.show()
	_race_button.grab_focus()


func show_racing() -> void:
	hide_all()
	_pause_button.show()


func show_pause() -> void:
	hide_all()
	_pause.show()
	_resume_button.grab_focus()


func show_finish(time: float, par: float, previous_best: float, learned: Array[Dictionary]) -> void:
	hide_all()
	var beat_par := time <= par
	var is_best := previous_best <= 0.0 or time < previous_best
	_finish_head.text = "New best" if is_best and previous_best > 0.0 else ("You beat par" if beat_par else "Finished")
	_finish_time.text = UiKit.clock(time)
	var gap := absf(time - par)
	_finish_note.text = "%.2f s %s par" % [gap, "under" if beat_par else "over"]
	if previous_best > 0.0:
		_finish_note.text += "\n%.2f s %s your old best" % [absf(time - previous_best), "under" if is_best else "over"]
	_show_gains(learned)
	_finish.show()
	# The player may still be pressing Hike or Boost. Wait before a button can
	# take that press.
	await get_tree().create_timer(0.9).timeout
	if _finish.visible:
		_again_button.grab_focus()


func _build_title() -> void:
	_title = _screen()
	var fade := Gradient.new()
	fade.colors = [Color(UiKit.INK, 0.9), Color(UiKit.INK, 0.62), Color(UiKit.INK, 0.0)]
	fade.offsets = [0.0, 0.45, 1.0]
	var fade_texture := GradientTexture2D.new()
	fade_texture.gradient = fade
	fade_texture.width = 256
	fade_texture.height = 4
	var backdrop := TextureRect.new()
	backdrop.texture = fade_texture
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	backdrop.set_anchors_preset(PRESET_FULL_RECT)
	backdrop.anchor_right = 0.56
	_title.add_child(backdrop)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	_title.add_child(column)
	column.set_anchors_and_offsets_preset(PRESET_BOTTOM_LEFT, PRESET_MODE_MINSIZE, 56)
	column.grow_vertical = GROW_DIRECTION_BEGIN
	var name_label := UiKit.label("NORTHWIND", 124, UiKit.SNOW, UiKit.BOLD)
	column.add_child(name_label)
	_title_place = UiKit.label("", 44, UiKit.GOLD, UiKit.BOLD)
	column.add_child(_title_place)
	_title_info = UiKit.label("", 28)
	column.add_child(_title_info)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	_race_button = UiKit.button("Race", true)
	_race_button.pressed.connect(func() -> void: race_pressed.emit())
	row.add_child(_race_button)
	var fresh := UiKit.button("New trail")
	fresh.pressed.connect(func() -> void: new_trail_pressed.emit())
	row.add_child(fresh)
	var choose := UiKit.button("Choose trail")
	choose.pressed.connect(func() -> void:
		_title.hide()
		_setup.open(Records.region, Records.weather, Records.time))
	row.add_child(choose)
	var kennel := UiKit.button("Kennel")
	kennel.pressed.connect(func() -> void: kennel_pressed.emit())
	row.add_child(kennel)
	for each: Button in row.get_children():
		each.custom_minimum_size.x = 196
	_title_help = UiKit.label("", 28)
	column.add_child(_title_help)
	_crash_button = UiKit.small_button("Why did it crash?")
	_crash_button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_crash_button.pressed.connect(_show_crash)
	column.add_child(_crash_button)


func _build_loading() -> void:
	_loading = _screen()
	var back := ColorRect.new()
	back.color = Color("17243a")
	back.set_anchors_preset(PRESET_FULL_RECT)
	_loading.add_child(back)
	var column := _centered(_loading)
	var text := UiKit.label("Breaking trail", 44, UiKit.SNOW, UiKit.BOLD)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(text)
	_loading_bar = ProgressBar.new()
	_loading_bar.custom_minimum_size = Vector2(420, 12)
	_loading_bar.max_value = 1.0
	_loading_bar.step = 0.0
	_loading_bar.show_percentage = false
	var groove := StyleBoxFlat.new()
	groove.bg_color = Color("2c3f5e")
	groove.set_corner_radius_all(6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiKit.ORANGE
	fill.set_corner_radius_all(6)
	_loading_bar.add_theme_stylebox_override("background", groove)
	_loading_bar.add_theme_stylebox_override("fill", fill)
	column.add_child(_loading_bar)


func _build_pause() -> void:
	_pause = _screen()
	var shade := ColorRect.new()
	shade.color = Color(UiKit.INK, 0.55)
	shade.set_anchors_preset(PRESET_FULL_RECT)
	_pause.add_child(shade)
	var column := _centered(_pause)
	var text := UiKit.label("Paused", 64, UiKit.SNOW, UiKit.BOLD)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(text)
	_resume_button = UiKit.button("Resume", true)
	_resume_button.pressed.connect(func() -> void: resume_pressed.emit())
	column.add_child(_resume_button)
	_add_run_buttons(column)


func _build_finish() -> void:
	_finish = _screen()
	var panel := UiKit.panel(Color(UiKit.INK, 0.88), 34)
	_finish.add_child(panel)
	panel.set_anchors_and_offsets_preset(PRESET_CENTER_LEFT, PRESET_MODE_MINSIZE, 60)
	panel.grow_vertical = GROW_DIRECTION_BOTH
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)
	_finish_head = UiKit.label("", 40, UiKit.GOLD, UiKit.BOLD)
	column.add_child(_finish_head)
	_finish_time = UiKit.label("", 96, UiKit.SNOW, UiKit.BOLD)
	column.add_child(_finish_time)
	_finish_note = UiKit.label("", 30)
	column.add_child(_finish_note)
	_again_button = _add_run_buttons(column, true)
	var kennel := UiKit.button("Kennel")
	kennel.pressed.connect(func() -> void: kennel_pressed.emit())
	column.add_child(kennel)
	_gains = UiKit.panel(Color(UiKit.INK, 0.88), 24)
	_finish.add_child(_gains)
	_gains.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT, PRESET_MODE_MINSIZE, 60)
	_gains.grow_vertical = GROW_DIRECTION_BOTH
	_gains.grow_horizontal = GROW_DIRECTION_BEGIN
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	_gains.add_child(list)
	list.add_child(UiKit.label("What the dogs learned", 32, UiKit.GOLD, UiKit.BOLD))
	_gain_rows = VBoxContainer.new()
	_gain_rows.add_theme_constant_override("separation", 6)
	list.add_child(_gain_rows)


## What Android says about the last crash. The player can copy it and send it on.
func _build_crash() -> void:
	_crash = _screen()
	var back := ColorRect.new()
	back.color = Color(UiKit.INK, 0.96)
	back.set_anchors_preset(PRESET_FULL_RECT)
	_crash.add_child(back)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	_crash.add_child(column)
	column.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 40)
	column.add_child(UiKit.label("Crash report", 40, UiKit.GOLD, UiKit.BOLD))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(scroll)
	_crash_text = UiKit.label("", 22)
	_crash_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_crash_text.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(_crash_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	var copy := UiKit.button("Copy report", true)
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(_crash_text.text)
		copy.text = "Copied")
	row.add_child(copy)
	var close := UiKit.button("Close")
	close.pressed.connect(func() -> void:
		CrashReport.dismiss()
		_crash.hide()
		_crash_button.hide()
		_title.show()
		_race_button.grab_focus())
	row.add_child(close)


func _show_crash() -> void:
	_title.hide()
	_crash_text.text = "Reading Android's records."
	_crash.show()
	await get_tree().process_frame
	await get_tree().process_frame
	_crash_text.text = CrashReport.read()


## One row for each dog: its two best gains, and the bond.
func _show_gains(learned: Array[Dictionary]) -> void:
	_gains.visible = not learned.is_empty()
	for child in _gain_rows.get_children():
		_gain_rows.remove_child(child)
		child.queue_free()
	for entry in learned:
		var dog: DogProfile = entry["dog"]
		var gains: Dictionary = entry["gains"]
		var keys := gains.keys()
		keys.sort_custom(func(a: StringName, b: StringName) -> bool: return gains[a] > gains[b])
		var parts := []
		for key: StringName in keys.slice(0, 2):
			if gains[key] >= 0.05:
				parts.append("%s +%.1f" % [DogProfile.STAT_NAMES[key].to_lower(), gains[key]])
		parts.append("bond +%.1f" % entry["bond"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.add_child(DogBadge.new(dog.look, 42))
		var title := UiKit.label(dog.dog_name, 26, UiKit.SNOW, UiKit.BOLD)
		title.custom_minimum_size.x = 100
		row.add_child(title)
		row.add_child(UiKit.label(",  ".join(parts), 24))
		_gain_rows.add_child(row)
	# Shrinks the panel after a smaller team.
	_gains.reset_size()
	_gains.set_anchors_and_offsets_preset(PRESET_CENTER_RIGHT, PRESET_MODE_MINSIZE, 60)


func _add_run_buttons(column: VBoxContainer, main := false) -> Button:
	var again := UiKit.button("Run it again", main)
	again.pressed.connect(func() -> void: restart_pressed.emit())
	column.add_child(again)
	var fresh := UiKit.button("New trail")
	fresh.pressed.connect(func() -> void: new_trail_pressed.emit())
	column.add_child(fresh)
	return again


func _screen() -> Control:
	var out := Control.new()
	out.set_anchors_preset(PRESET_FULL_RECT)
	out.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(out)
	return out


func _centered(parent: Control) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	parent.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)
	return column

