class_name DogLook
extends Resource
## How one dog looks and moves.

const COLORS: Array[StringName] = [&"back", &"side", &"belly", &"mask", &"harness", &"eyes", &"other_eye"]
const NUMBERS: Array[StringName] = [&"size", &"build", &"fur", &"ear_size", &"tail_curl", &"tail_tip", &"socks", &"stride"]

@export var back := Color("3b4048")
@export var side := Color("7d8088")
@export var belly := Color("f1eee8")
@export var mask := Color("f4f1ec")
@export var harness := Color("c8372d")
@export var eyes := Color("7fb7e6")
## The right eye. Clear means that both eyes match.
@export var other_eye := Color.TRANSPARENT
## How the back colour lies on the coat.
@export_enum("saddle", "blanket", "sable", "solid", "patches") var pattern := "saddle"
@export_enum("husky", "open", "blaze", "dark") var face := "husky"
## Ears stand up. Tipped ears fold over at the end.
@export var tipped_ears := false
@export var patch_seed := 0
@export_range(0.85, 1.15) var size := 1.0
## Width of the body. Low is a lean runner. High is a heavy puller.
@export_range(0.85, 1.15) var build := 1.0
@export_range(0.85, 1.2) var fur := 1.0
@export_range(0.75, 1.3) var ear_size := 1.0
## 1 holds the tail in a full curl over the back. 0 lets it stream behind.
@export_range(0.0, 1.0) var tail_curl := 0.7
## 1 gives a pale tip. 0 keeps the tail the colour of the back.
@export_range(0.0, 1.0) var tail_tip := 1.0
## How pale the legs are.
@export_range(0.0, 1.0) var socks := 0.6
@export_range(0.85, 1.15) var stride := 1.0


func to_dict() -> Dictionary:
	var out := {"pattern": pattern, "face": face, "tipped_ears": tipped_ears, "patch_seed": patch_seed}
	for key in COLORS:
		out[key] = (get(key) as Color).to_html()
	for key in NUMBERS:
		out[key] = snappedf(get(key), 0.001)
	return out


static func from_dict(data: Dictionary) -> DogLook:
	var out := DogLook.new()
	for key in COLORS:
		out.set(key, Color.from_string(str(data.get(key, "")), out.get(key)))
	for key in NUMBERS:
		out.set(key, float(data.get(key, out.get(key))))
	out.pattern = str(data.get("pattern", out.pattern))
	out.face = str(data.get("face", out.face))
	out.tipped_ears = bool(data.get("tipped_ears", false))
	out.patch_seed = int(data.get("patch_seed", 0))
	return out
