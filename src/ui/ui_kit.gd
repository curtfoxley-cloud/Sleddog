class_name UiKit
extends RefCounted
## Shared fonts, colours, and widget styles.

const BOLD := preload("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
const MEDIUM := preload("res://assets/fonts/BarlowCondensed-Medium.ttf")
const SNOW := Color("f7fafe")
const INK := Color("14233a")
const ORANGE := Color("ff7a2f")
const GOLD := Color("ffc861")
const RED := Color("f0503c")
const ICE := Color("a9d8f5")


static func label(text: String, size: int, color := SNOW, font: Font = MEDIUM) -> Label:
	var out := Label.new()
	out.text = text
	out.add_theme_font_override("font", font)
	out.add_theme_font_size_override("font_size", size)
	out.add_theme_color_override("font_color", color)
	return out


static func button(text: String, main := false) -> Button:
	var out := Button.new()
	out.text = text
	out.custom_minimum_size = Vector2(250, 66)
	out.add_theme_font_override("font", BOLD)
	out.add_theme_font_size_override("font_size", 32)
	var base := ORANGE if main else Color(INK, 0.82)
	var text_color := INK if main else SNOW
	for state in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		out.add_theme_color_override(state, text_color)
	out.add_theme_stylebox_override("normal", _box(base))
	out.add_theme_stylebox_override("hover", _box(base.lightened(0.14)))
	out.add_theme_stylebox_override("pressed", _box(base.darkened(0.12)))
	var focus := _box(Color.TRANSPARENT)
	focus.draw_center = false
	focus.border_color = SNOW
	focus.set_border_width_all(4)
	out.add_theme_stylebox_override("focus", focus)
	return out


## A shorter button for toolbars and lists.
static func small_button(text: String, main := false, wide := 0.0) -> Button:
	var out := button(text, main)
	out.custom_minimum_size = Vector2(wide, 54)
	out.add_theme_font_size_override("font_size", 26)
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var box: StyleBoxFlat = out.get_theme_stylebox(state).duplicate() if state != "disabled" else _box(Color(INK, 0.45))
		box.content_margin_left = 16
		box.content_margin_right = 16
		out.add_theme_stylebox_override(state, box)
	out.add_theme_color_override("font_disabled_color", Color(SNOW, 0.6))
	return out


## Shows a button as picked or not.
static func mark(target: Button, picked: bool) -> void:
	var box: StyleBoxFlat = target.get_theme_stylebox("normal").duplicate()
	box.bg_color = Color("35608f") if picked else Color(INK, 0.82)
	target.add_theme_stylebox_override("normal", box)
	var over: StyleBoxFlat = box.duplicate()
	over.bg_color = box.bg_color.lightened(0.14)
	target.add_theme_stylebox_override("hover", over)


static func panel(color: Color, padding := 30) -> PanelContainer:
	var out := PanelContainer.new()
	var box := _box(color)
	box.set_content_margin_all(padding)
	out.add_theme_stylebox_override("panel", box)
	return out


static func clock(seconds: float) -> String:
	var hundredths := int(seconds * 100.0)
	return "%d:%02d.%02d" % [hundredths / 6000, hundredths / 100 % 60, hundredths % 100]


static func _box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(8)
	box.content_margin_left = 24
	box.content_margin_right = 24
	return box
