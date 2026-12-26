class_name DogBadge
extends Control
## A small drawn portrait in the dog's own colours.

var look: DogLook:
	set(value):
		look = value
		queue_redraw()


func _init(p_look: DogLook = null, side := 46.0) -> void:
	look = p_look
	custom_minimum_size = Vector2(side, side)
	mouse_filter = MOUSE_FILTER_IGNORE
	size_flags_vertical = SIZE_SHRINK_CENTER


func _draw() -> void:
	if look == null:
		return
	var u := minf(size.x, size.y) / 100.0
	var middle := size * 0.5 + Vector2(0, 6) * u
	draw_circle(size * 0.5, 50.0 * u, Color("c9d8ec"), true, -1.0, true)
	for x: float in [-1.0, 1.0]:
		var tall := 34.0 * look.ear_size * (0.62 if look.tipped_ears else 1.0)
		_shape(middle, u, [Vector2(x * 31, -12), Vector2(x * (32 if look.tipped_ears else 27), -20 - tall), Vector2(x * 6, -25)], look.back)
	_oval(middle + Vector2(0, -2) * u, Vector2(32, 29) * u, look.back)
	match look.face:
		"open":
			_oval(middle + Vector2(0, 3) * u, Vector2(29, 24) * u, look.mask)
		"blaze":
			_shape(middle, u, [Vector2(-4, -29), Vector2(4, -29), Vector2(8, 12), Vector2(-8, 12)], look.mask)
		"husky":
			for x: float in [-1.0, 1.0]:
				_oval(middle + Vector2(x * 14, 0) * u, Vector2(14, 15) * u, look.mask)
	_oval(middle + Vector2(0, 17) * u, Vector2(16, 17) * u, look.back.darkened(0.3) if look.face == "dark" else look.mask)
	for x: float in [-1.0, 1.0]:
		var iris := look.other_eye if x > 0.0 and look.other_eye.a > 0.5 else look.eyes
		draw_circle(middle + Vector2(x * 13, -3) * u, 5.5 * u, Color("101014"), true, -1.0, true)
		draw_circle(middle + Vector2(x * 13, -3) * u, 3.6 * u, iris, true, -1.0, true)
	_oval(middle + Vector2(0, 12) * u, Vector2(6, 4.5) * u, Color("15151a"))


func _oval(at: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 24:
		points.append(at + Vector2.from_angle(TAU * i / 24.0) * radius)
	draw_colored_polygon(points, color)


func _shape(at: Vector2, unit: float, points: Array, color: Color) -> void:
	var out := PackedVector2Array()
	for p: Vector2 in points:
		out.append(at + p * unit)
	draw_colored_polygon(out, color)
