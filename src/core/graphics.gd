class_name Graphics
extends RefCounted
## How much work the picture may cost. A phone gives up what a small screen hides,
## so that it stays cool. Everything else draws in full.

## Lines of 3D picture on a phone. Text and buttons stay at full sharpness.
const PHONE_LINES := 800.0
const RACE_FPS := 60
## Menus barely move.
const MENU_FPS := 30

static var _phone := -1


static func phone() -> bool:
	if _phone < 0:
		var small := OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios")
		# Tests and captures pass --phone-graphics to see what a phone draws.
		_phone = 1 if small or "--phone-graphics" in OS.get_cmdline_user_args() else 0
	return _phone == 1


## Phones with fast screens would otherwise draw 120 frames a second.
static func pace(racing: bool) -> void:
	if phone():
		Engine.max_fps = RACE_FPS if racing else MENU_FPS


static func fit(window: Window) -> void:
	if phone():
		window.scaling_3d_scale = clampf(PHONE_LINES / maxf(minf(window.size.x, window.size.y), 1.0), 0.5, 1.0)
