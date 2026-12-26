extends Node
## One place that turns keyboard, gamepad, and touch into race intent.
##
## Gameplay code reads the properties here and never asks which device was used.
## Bindings live in a table so a later remapping screen can edit them.

const DEADZONE := 0.16

const KEYS := {
	&"steer_left": [KEY_A, KEY_LEFT],
	&"steer_right": [KEY_D, KEY_RIGHT],
	&"hike": [KEY_W, KEY_UP],
	&"brake": [KEY_S, KEY_DOWN],
	&"boost": [KEY_SPACE, KEY_SHIFT],
	&"new_trail": [KEY_N],
	&"restart": [KEY_R],
	&"pause": [KEY_ESCAPE, KEY_P],
	&"camera": [KEY_C],
	&"on_by": [KEY_E, KEY_Q],
}
const BUTTONS := {
	&"steer_left": [JOY_BUTTON_DPAD_LEFT],
	&"steer_right": [JOY_BUTTON_DPAD_RIGHT],
	&"hike": [JOY_BUTTON_A],
	&"brake": [JOY_BUTTON_B],
	&"boost": [JOY_BUTTON_RIGHT_SHOULDER],
	&"new_trail": [JOY_BUTTON_X],
	&"restart": [JOY_BUTTON_Y],
	&"pause": [JOY_BUTTON_START],
	&"camera": [JOY_BUTTON_BACK],
	# X also asks for a new trail, but only when no race is running.
	&"on_by": [JOY_BUTTON_X],
}
const AXES := {
	&"steer_left": [JOY_AXIS_LEFT_X, -1.0],
	&"steer_right": [JOY_AXIS_LEFT_X, 1.0],
	&"hike": [JOY_AXIS_TRIGGER_RIGHT, 1.0],
	&"brake": [JOY_AXIS_TRIGGER_LEFT, 1.0],
}

enum Device { KEYBOARD, GAMEPAD, TOUCH }

## The device used most recently. The HUD uses it to pick button names.
var device := Device.KEYBOARD
## Written by the on-screen controls.
var touch_steer := 0.0
var touch_hike := false
var touch_brake := false
var touch_boost := false
var touch_on_by := false

var steer: float:
	get: return clampf(Input.get_axis(&"steer_left", &"steer_right") + touch_steer, -1.0, 1.0)
var hike: float:
	get: return 1.0 if touch_hike else Input.get_action_strength(&"hike")
var brake: float:
	get: return 1.0 if touch_brake else Input.get_action_strength(&"brake")
var boost: bool:
	get: return touch_boost or Input.is_action_pressed(&"boost")


## True once for each press. Read it from _physics_process.
func take_on_by() -> bool:
	var out := touch_on_by or Input.is_action_just_pressed(&"on_by")
	touch_on_by = false
	return out


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if DisplayServer.is_touchscreen_available():
		device = Device.TOUCH
	if OS.has_feature("mobile"):
		# Phones are small, so text and buttons grow.
		get_tree().root.content_scale_factor = 1.2
	for action: StringName in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, DEADZONE)
		for key: Key in KEYS[action]:
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
		for button: JoyButton in BUTTONS[action]:
			var event := InputEventJoypadButton.new()
			event.button_index = button
			event.device = -1
			InputMap.action_add_event(action, event)
		if AXES.has(action):
			var event := InputEventJoypadMotion.new()
			event.axis = AXES[action][0]
			event.axis_value = AXES[action][1]
			event.device = -1
			InputMap.action_add_event(action, event)


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		device = Device.TOUCH
	elif event is InputEventKey:
		device = Device.KEYBOARD
	elif event is InputEventJoypadButton:
		device = Device.GAMEPAD
	elif event is InputEventJoypadMotion and absf(event.axis_value) > 0.4:
		device = Device.GAMEPAD


func clear_touch() -> void:
	touch_steer = 0.0
	touch_hike = false
	touch_brake = false
	touch_boost = false
	touch_on_by = false
