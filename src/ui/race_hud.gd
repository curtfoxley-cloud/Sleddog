class_name RaceHud
extends Control
## In-race readouts, drawn directly: clock, speed, stamina, trail progress, and
## the next sharp turn.

var sim: SledSim
var time := 0.0
var best := 0.0
var par := 0.0
var _flash := 0.0
var _message := ""
var _message_color := UiKit.SNOW
var _message_life := 0.0
var _turn := {}
var _stamina := 1.0


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE


## Shows one short line in the upper middle of the screen.
func say(text: String, color := UiKit.SNOW, seconds := 1.3) -> void:
	_message = text
	_message_color = color
	_message_life = seconds


func _process(delta: float) -> void:
	_message_life -= delta
	_flash += delta
	if sim:
		_stamina = lerpf(_stamina, sim.stamina, 1.0 - exp(-8.0 * delta))
		_turn = sim.course.next_sharp_turn(sim.s, 75.0)
	queue_redraw()


func _draw() -> void:
	if sim == null:
		return
	var middle := size.x * 0.5
	_text(UiKit.clock(time), Vector2(middle, 62), 56, UiKit.SNOW, HORIZONTAL_ALIGNMENT_CENTER, UiKit.BOLD)
	var goal := "Best %s" % UiKit.clock(best) if best > 0.0 else "Par %s" % UiKit.clock(par)
	_text(goal, Vector2(middle, 92), 26, UiKit.SNOW, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_progress(Vector2(34, 44))
	_draw_team(Vector2(middle, size.y - 46))
	_draw_dogs(Vector2(middle - minf(size.x * 0.32, 420.0) * 0.5 - 26.0, size.y - 46))
	if not _turn.is_empty():
		_draw_turn(Vector2(middle, 158), _turn["turn"], _turn["distance"])
	# Below the turn arrow on a short phone screen.
	var line := maxf(size.y * 0.34, 282.0)
	if _message_life > 0.0:
		var fade := clampf(_message_life * 3.0, 0.0, 1.0)
		_text(_message, Vector2(middle, line), 64, Color(_message_color, fade), HORIZONTAL_ALIGNMENT_CENTER, UiKit.BOLD)
	if sim.team.any_distracted() and GameInput.device != GameInput.Device.TOUCH:
		_text("%s: On by!" % ("X" if GameInput.device == GameInput.Device.GAMEPAD else "E"), Vector2(middle, line + 44), 34, UiKit.SNOW, HORIZONTAL_ALIGNMENT_CENTER, UiKit.BOLD)


func _draw_progress(at: Vector2) -> void:
	var left := maxf(sim.course.finish_s - sim.s, 0.0)
	var done := clampf(1.0 - left / sim.course.race_length(), 0.0, 1.0)
	var wide := minf(size.x * 0.24, 300.0)
	_text("%d m to go" % (roundi(left / 10.0) * 10), at + Vector2(0, 6), 28, UiKit.SNOW, HORIZONTAL_ALIGNMENT_LEFT)
	var y := at.y + 26.0
	draw_line(Vector2(at.x, y), Vector2(at.x + wide, y), Color(UiKit.INK, 0.55), 7.0, true)
	draw_line(Vector2(at.x, y), Vector2(at.x + wide * done, y), UiKit.SNOW, 7.0, true)
	draw_circle(Vector2(at.x + wide * done, y), 8.0, UiKit.ORANGE, true, -1.0, true)


## Stamina sits low in the middle, close to where the eyes already are.
func _draw_team(at: Vector2) -> void:
	var wide := minf(size.x * 0.32, 420.0)
	var bar := Rect2(at.x - wide * 0.5, at.y - 9.0, wide, 18.0)
	var tired := sim.stamina < sim.tuning.tired_below
	var color := UiKit.ICE.lerp(UiKit.GOLD, 1.0 - smoothstep(0.25, 0.6, _stamina))
	if tired:
		color = UiKit.RED.lerp(UiKit.GOLD, 0.5 + 0.5 * sin(_flash * 9.0))
	_bar(bar.grow(4.0), Color(UiKit.INK, 0.6))
	if _stamina > 0.02:
		_bar(Rect2(bar.position, Vector2(wide * _stamina, bar.size.y)), color)
	# Boost locks when the team is spent. This notch is where it returns.
	var notch := bar.position.x + wide * sim.tuning.tired_below
	draw_line(Vector2(notch, bar.position.y - 3.0), Vector2(notch, bar.end.y + 3.0), Color(UiKit.SNOW, 0.8), 2.0)
	var state := "Dogs are tired. Ease off." if tired else ("Boost!" if sim.boosting else "Stamina")
	_text(state, Vector2(bar.position.x, bar.position.y - 14.0), 26, UiKit.SNOW, HORIZONTAL_ALIGNMENT_LEFT)
	_text("%d km/h" % roundi(sim.speed() * 3.6), Vector2(bar.end.x, bar.position.y - 14.0), 34, UiKit.SNOW, HORIZONTAL_ALIGNMENT_RIGHT, UiKit.BOLD)


## The team from above, facing right. Each dog fades from blue to red as it tires.
## A gold ring marks a dog that is looking away.
func _draw_dogs(front: Vector2) -> void:
	for i in sim.team.runners.size():
		var runner := sim.team.runners[i]
		var at := front + Vector2(-(i / 2) * 27.0 - 10.0, -9.0 if i % 2 == 0 else 9.0)
		var color := UiKit.RED.lerp(UiKit.GOLD, smoothstep(0.05, 0.3, runner.stamina)).lerp(UiKit.ICE, smoothstep(0.3, 0.6, runner.stamina))
		_bar(Rect2(at - Vector2(13, 7), Vector2(24, 14)), Color(UiKit.INK, 0.6))
		_bar(Rect2(at - Vector2(10, 4), Vector2(18, 8)), color)
		if runner.distracted > 0.0:
			draw_arc(at + Vector2(-1, 0), 13.0, 0, TAU, 24, UiKit.GOLD, 3.0, true)


func _draw_turn(at: Vector2, turn: float, distance: float) -> void:
	var side := -1.0 if turn > 0.0 else 1.0
	var tight := absf(turn) > 1.9
	var near := 1.0 - smoothstep(18.0, 60.0, distance)
	var color := UiKit.GOLD.lerp(UiKit.RED, near if tight else near * 0.4)
	var path := PackedVector2Array()
	var sweep := minf(absf(turn), 2.6)
	for i in 13:
		var a := sweep * i / 12.0
		path.append(at + Vector2(side * (1.0 - cos(a)) * 24.0 - side * 12.0, 22.0 - sin(a) * 34.0))
	var tip := path[-1]
	var along := (path[-1] - path[-2]).normalized()
	var across := Vector2(-along.y, along.x)
	draw_polyline(path, Color(UiKit.INK, 0.65), 17.0, true)
	draw_polyline(path, color, 9.0, true)
	draw_colored_polygon(PackedVector2Array([tip + along * 20.0, tip + across * 15.0, tip - across * 15.0]), color)
	_text("%d m" % (roundi(distance / 5.0) * 5), at + Vector2(0, 56), 26, color, HORIZONTAL_ALIGNMENT_CENTER, UiKit.BOLD)


func _bar(rect: Rect2, color: Color) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(int(minf(rect.size.y, rect.size.x) * 0.5))
	draw_style_box(box, rect)


## Text with a dark outline, so it reads over bright snow.
func _text(text: String, at: Vector2, font_size: int, color: Color, align: HorizontalAlignment, font: Font = UiKit.MEDIUM) -> void:
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		at.x -= wide * 0.5
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		at.x -= wide
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, maxi(font_size / 4, 7), Color(UiKit.INK, 0.72 * color.a))
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
