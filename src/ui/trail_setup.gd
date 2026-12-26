class_name TrailSetup
extends Control
## Lets the player choose the region, weather, and time of day for new trails.

signal done(region: StringName, weather: StringName, time: StringName)
signal cancelled

const ANY := &""

var _picked := {&"region": ANY, &"weather": ANY, &"time": ANY}
## Group name to {choice: Button}.
var _buttons := {}
var _note: Label
var _go: Button


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _ready() -> void:
	var shade := ColorRect.new()
	shade.color = Color(UiKit.INK, 0.72)
	shade.set_anchors_preset(PRESET_FULL_RECT)
	add_child(shade)
	var frame := MarginContainer.new()
	frame.set_anchors_preset(PRESET_FULL_RECT)
	for side: String in ["left", "right"]:
		frame.add_theme_constant_override("margin_" + side, 56)
	for side: String in ["top", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 26)
	add_child(frame)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 8)
	frame.add_child(column)
	column.add_child(UiKit.label("Choose a trail", 46, UiKit.SNOW, UiKit.BOLD))
	_add_group(column, &"region", "Region", Regions.TABLE)
	_add_group(column, &"weather", "Weather", Weather.KINDS)
	_add_group(column, &"time", "Time of day", Weather.TIMES)
	_note = UiKit.label("", 28, UiKit.GOLD)
	_note.custom_minimum_size.y = 40
	_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	column.add_child(_note)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	_go = UiKit.button("Make this trail", true)
	_go.pressed.connect(func() -> void: done.emit(_picked[&"region"], _picked[&"weather"], _picked[&"time"]))
	row.add_child(_go)
	var back := UiKit.button("Back")
	back.pressed.connect(func() -> void: cancelled.emit())
	row.add_child(back)


func open(region: StringName, weather: StringName, time: StringName) -> void:
	_pick(&"region", region)
	_pick(&"weather", weather)
	_pick(&"time", time)
	_note.text = "Any lets each new trail surprise you."
	show()
	_buttons[&"region"][_picked[&"region"]].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()


func _add_group(column: VBoxContainer, group: StringName, title: String, table: Dictionary) -> void:
	column.add_child(UiKit.label(title, 26))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	column.add_child(flow)
	_buttons[group] = {}
	for key: StringName in [ANY] + table.keys():
		var text: String = "Any" if key == ANY else table[key].get("short", table[key]["name"])
		var each := UiKit.small_button(text)
		each.pressed.connect(func() -> void:
			_pick(group, key)
			_note.text = _describe(group, key))
		flow.add_child(each)
		_buttons[group][key] = each


func _pick(group: StringName, key: StringName) -> void:
	_picked[group] = key if _buttons[group].has(key) else ANY
	for each: StringName in _buttons[group]:
		UiKit.mark(_buttons[group][each], each == _picked[group])


func _describe(group: StringName, key: StringName) -> String:
	if key == ANY:
		return "Any lets each new trail surprise you."
	match group:
		&"region": return "%s. %s" % [Regions.TABLE[key]["name"], Regions.TABLE[key]["about"]]
		&"weather": return Weather.KINDS[key]["note"]
	return "Headlamps on. You may see the northern lights." if key == &"night" else "%s light." % Weather.TIMES[key]["name"]
