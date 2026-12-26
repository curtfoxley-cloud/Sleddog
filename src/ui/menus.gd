class_name Menus
extends Control
## Title, loading, pause, and finish screens. Emits what the player chose.

signal race_pressed
signal new_trail_pressed
signal restart_pressed
signal resume_pressed
signal pause_pressed

const KEYBOARD_HELP := "Steer A D    Hike W    Boost Space    Brake S"
const GAMEPAD_HELP := "Steer left stick    Hike RT    Boost RB    Brake LT"
const TOUCH_HELP := "Left thumb steers. Right thumb runs the team."

var _title: Control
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
var _pause_button: Button


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	_build_title()
	_build_loading()
	_build_pause()
	_build_finish()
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
	for screen: Control in [_title, _loading, _pause, _finish, _pause_button]:
		screen.hide()


func show_loading(progress: float) -> void:
	if not _loading.visible:
		hide_all()
		_loading.show()
	_loading_bar.value = progress


func show_title(course: Course, best: float) -> void:
	hide_all()
	_title_info.text = "Trail %d,  %.1f km\nPar %s" % [course.trail_seed, course.race_length() / 1000.0, UiKit.clock(course.par_time)]
	if best > 0.0:
		_title_info.text += ",  best %s" % UiKit.clock(best)
	_title.show()
	_race_button.grab_focus()


func show_racing() -> void:
	hide_all()
	_pause_button.show()


func show_pause() -> void:
	hide_all()
	_pause.show()
	_resume_button.grab_focus()


func show_finish(time: float, par: float, previous_best: float) -> void:
	hide_all()
	var beat_par := time <= par
	var is_best := previous_best <= 0.0 or time < previous_best
	_finish_head.text = "New best" if is_best and previous_best > 0.0 else ("You beat par" if beat_par else "Finished")
	_finish_time.text = UiKit.clock(time)
	var gap := absf(time - par)
	_finish_note.text = "%.2f s %s par" % [gap, "under" if beat_par else "over"]
	if previous_best > 0.0:
		_finish_note.text += "\n%.2f s %s your old best" % [absf(time - previous_best), "under" if is_best else "over"]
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
	_title_info = UiKit.label("", 30)
	column.add_child(_title_info)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	column.add_child(row)
	_race_button = UiKit.button("Race", true)
	_race_button.pressed.connect(func() -> void: race_pressed.emit())
	row.add_child(_race_button)
	var fresh := UiKit.button("New trail")
	fresh.pressed.connect(func() -> void: new_trail_pressed.emit())
	row.add_child(fresh)
	_title_help = UiKit.label("", 28)
	column.add_child(_title_help)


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

