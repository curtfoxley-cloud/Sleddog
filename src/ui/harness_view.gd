class_name HarnessView
extends Control
## The team seen from above: leaders at the top, the sled at the bottom. Each
## place is a button.

signal picked(slot: int)

const BOX := Vector2(196, 66)

var _team: Array[DogProfile] = []
var _slots: Array[Button] = []


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	resized.connect(_lay_out)


func show_team(team: Array[DogProfile], chosen: int) -> void:
	if _slots.size() != team.size():
		for slot in _slots:
			remove_child(slot)
			slot.queue_free()
		_slots.clear()
		for i in team.size():
			var button := UiKit.small_button("")
			button.pressed.connect(picked.emit.bind(i))
			add_child(button)
			_slots.append(button)
			var line := HBoxContainer.new()
			line.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 7)
			line.add_theme_constant_override("separation", 8)
			line.mouse_filter = MOUSE_FILTER_IGNORE
			button.add_child(line)
			line.add_child(DogBadge.new(null, 48))
			var title := UiKit.label("", 25, UiKit.SNOW, UiKit.BOLD)
			title.size_flags_horizontal = SIZE_EXPAND_FILL
			title.size_flags_vertical = SIZE_EXPAND_FILL
			title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			title.clip_text = true
			line.add_child(title)
			var fit := UiKit.label("", 25)
			fit.size_flags_vertical = SIZE_SHRINK_CENTER
			line.add_child(fit)
	_team = team
	for i in team.size():
		var line := _slots[i].get_child(0)
		(line.get_child(0) as DogBadge).look = team[i].look
		(line.get_child(1) as Label).text = team[i].dog_name
		(line.get_child(2) as Label).text = str(roundi(TeamRoles.fit(team[i], TeamRoles.role(i, team.size()))))
		UiKit.mark(_slots[i], i == chosen)
	_lay_out()


func focus(slot: int) -> void:
	_slots[slot].grab_focus()


func _row_height() -> float:
	return minf((size.y - 70.0) / maxi(_slots.size() / 2, 1), 118.0)


func _box() -> Vector2:
	return Vector2(clampf((size.x - 116.0) * 0.5, 140.0, BOX.x), BOX.y)


func _top() -> float:
	return maxf((size.y - 70.0 - _row_height() * _slots.size() / 2) * 0.5, 0.0)


func _lay_out() -> void:
	var box := _box()
	for i in _slots.size():
		_slots[i].size = box
		var x := size.x * 0.5 + (-52.0 - box.x if i % 2 == 0 else 52.0)
		_slots[i].position = Vector2(x, _top() + (i / 2 + 0.5) * _row_height() - box.y * 0.5)
	queue_redraw()


func _draw() -> void:
	if _slots.is_empty():
		return
	draw_style_box(_plate(), Rect2(Vector2.ZERO, size))
	var middle := size.x * 0.5
	var rows := _slots.size() / 2
	var end := _top() + rows * _row_height() + 12.0
	draw_line(Vector2(middle, _top() + _row_height() * 0.5), Vector2(middle, end), Color("e0604f"), 5.0, true)
	for row in rows:
		var y := _top() + (row + 0.5) * _row_height()
		for side: float in [-1.0, 1.0]:
			draw_line(Vector2(middle + side * 52, y), Vector2(middle, y + _row_height() * 0.4), Color(UiKit.SNOW, 0.7), 3.0, true)
		var title: String = TeamRoles.TABLE[TeamRoles.role(row * 2, _slots.size())]["name"]
		var wide := UiKit.BOLD.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x
		draw_style_box(_plate(1.0), Rect2(middle - wide * 0.5 - 8, y - 17, wide + 16, 32))
		draw_string(UiKit.BOLD, Vector2(middle - wide * 0.5, y + 7), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 23, UiKit.GOLD)
	# The sled.
	for x: float in [-15.0, 15.0]:
		draw_line(Vector2(middle + x, end + 8), Vector2(middle + x, end + 46), Color("b98a55"), 5.0, true)
	draw_line(Vector2(middle, end), Vector2(middle - 15, end + 10), Color("b98a55"), 5.0, true)
	draw_line(Vector2(middle, end), Vector2(middle + 15, end + 10), Color("b98a55"), 5.0, true)
	draw_rect(Rect2(middle - 12, end + 14, 24, 24), Color("a8402f"))


func _plate(opacity := 0.72) -> StyleBoxFlat:
	var out := StyleBoxFlat.new()
	out.bg_color = Color(UiKit.INK, opacity)
	out.set_corner_radius_all(8)
	return out
