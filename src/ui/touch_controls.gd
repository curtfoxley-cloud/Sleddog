class_name TouchControls
extends Control
## Two-thumb controls. Drag anywhere on the left half to steer. The right thumb
## holds Hike, Boost, or Brake.

const STEER_REACH := 105.0

var _steer_finger := -1
var _steer_origin := Vector2.ZERO
var _steer_now := Vector2.ZERO
## Finger index to pad name.
var _held := {}
## Shows the On By pad while a dog looks away.
var calling := false:
	set(value):
		if calling != value:
			calling = value
			queue_redraw()


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


func _pads() -> Dictionary:
	var corner := size - Vector2(40, 34)
	var pads := {
		&"hike": [corner - Vector2(95, 105), 88.0, "HIKE", UiKit.ORANGE],
		&"boost": [corner - Vector2(82, 292), 64.0, "BOOST", UiKit.GOLD],
		&"brake": [corner - Vector2(278, 78), 68.0, "BRAKE", UiKit.ICE],
	}
	if calling:
		pads[&"on_by"] = [corner - Vector2(262, 262), 70.0, "ON BY", UiKit.SNOW]
	return pads


func reset() -> void:
	_steer_finger = -1
	_held.clear()
	GameInput.clear_touch()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var at: Vector2 = make_input_local(event).position
		if event.pressed:
			var pad := _pad_at(at)
			if pad != &"":
				_held[event.index] = pad
				if pad == &"on_by":
					GameInput.touch_on_by = true
			elif at.x < size.x * 0.5 and _steer_finger < 0:
				_steer_finger = event.index
				_steer_origin = at
				_steer_now = at
		else:
			_held.erase(event.index)
			if event.index == _steer_finger:
				_steer_finger = -1
	elif event is InputEventScreenDrag:
		var at: Vector2 = make_input_local(event).position
		if event.index == _steer_finger:
			_steer_now = at
			# The origin follows a long drag, so reversing is always quick.
			var reach := at.x - _steer_origin.x
			if absf(reach) > STEER_REACH:
				_steer_origin.x = at.x - signf(reach) * STEER_REACH
		elif _held.has(event.index):
			var pad := _pad_at(at)
			if pad != &"":
				_held[event.index] = pad
	else:
		return
	_publish()


func _publish() -> void:
	var held := _held.values()
	GameInput.touch_steer = clampf((_steer_now.x - _steer_origin.x) / STEER_REACH, -1.0, 1.0) if _steer_finger >= 0 else 0.0
	GameInput.touch_hike = &"hike" in held
	GameInput.touch_boost = &"boost" in held
	GameInput.touch_brake = &"brake" in held
	queue_redraw()


func _pad_at(at: Vector2) -> StringName:
	var pads := _pads()
	for pad: StringName in pads:
		if at.distance_to(pads[pad][0]) < pads[pad][1] * 1.15:
			return pad
	return &""


func _draw() -> void:
	var pads := _pads()
	for pad: StringName in pads:
		var down: bool = pad in _held.values()
		var center: Vector2 = pads[pad][0]
		var radius: float = pads[pad][1]
		var color: Color = pads[pad][3]
		draw_circle(center, radius, Color(color if down else UiKit.INK, 0.75 if down else 0.42), true, -1.0, true)
		draw_arc(center, radius, 0, TAU, 48, Color(color, 0.95), 4.0, true)
		var font_size := int(radius * 0.42)
		var wide := UiKit.BOLD.get_string_size(pads[pad][2], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(UiKit.BOLD, center + Vector2(-wide * 0.5, font_size * 0.34), pads[pad][2], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, UiKit.INK if down else UiKit.SNOW)
	var steering := _steer_finger >= 0
	var home := _steer_origin if steering else Vector2(190, size.y - 170)
	draw_arc(home, STEER_REACH * 0.8, 0, TAU, 48, Color(UiKit.INK, 0.7 if steering else 0.5), 5.0, true)
	var knob := home + Vector2(GameInput.touch_steer * STEER_REACH * 0.8, 0)
	draw_circle(knob, 38.0, Color(UiKit.INK, 0.8 if steering else 0.5), true, -1.0, true)
	draw_arc(knob, 38.0, 0, TAU, 32, UiKit.SNOW, 3.0, true)
