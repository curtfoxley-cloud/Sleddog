extends Node
## Best time for each race, and the trail choices, kept on the device.

const PATH := "user://records.json"

## What the player picked for new trails. Empty means that the seed decides.
var region := &""
var weather := &""
var time := &""
## Tests turn this off.
var saving := true
var _best := {}
var _last := {}


func _ready() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Dictionary:
		if data.get("best") is Dictionary:
			_best = data["best"]
		if data.get("last") is Dictionary:
			_last = data["last"]
		if data.get("choices") is Dictionary:
			region = StringName(str(data["choices"].get("region", "")))
			weather = StringName(str(data["choices"].get("weather", "")))
			time = StringName(str(data["choices"].get("time", "")))


## Best time in seconds, or 0.0 if this race has not been finished. `key` comes
## from TrailPlan.key().
func best_for(key: String) -> float:
	return float(_best.get(key, 0.0))


## Stores the time if it beats the old one. Returns true for a new best.
func submit(key: String, seconds: float) -> bool:
	var old := best_for(key)
	if old > 0.0 and seconds >= old:
		return false
	_best[key] = seconds
	_save()
	return true


## The race to open with. The first one ever is a clear morning in Alaska.
func last_plan() -> TrailPlan:
	if _last.is_empty():
		return TrailPlan.create(2026, &"interior", &"clear", &"morning")
	return TrailPlan.create(int(_last.get("seed", 2026)), StringName(str(_last.get("region", ""))), StringName(str(_last.get("weather", ""))), StringName(str(_last.get("time", ""))))


func remember_plan(plan: TrailPlan) -> void:
	_last = {"seed": plan.trail_seed, "region": plan.region, "weather": plan.weather, "time": plan.time}
	_save()


func remember_choices(p_region: StringName, p_weather: StringName, p_time: StringName) -> void:
	region = p_region
	weather = p_weather
	time = p_time
	_save()


func _save() -> void:
	if not saving:
		return
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save records: %s" % error_string(FileAccess.get_open_error()))
		return
	var choices := {"region": region, "weather": weather, "time": time}
	file.store_string(JSON.stringify({"version": 2, "last": _last, "choices": choices, "best": _best}))
