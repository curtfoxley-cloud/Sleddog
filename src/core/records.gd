extends Node
## Best time for each trail seed, kept on the device.

const PATH := "user://records.json"

var last_seed := 0
## Tests turn this off.
var saving := true
var _best := {}


func _ready() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if data is Dictionary:
		if data.get("best") is Dictionary:
			_best = data["best"]
		last_seed = int(data.get("last_seed", 0))


## Best time in seconds, or 0.0 if this trail has not been finished.
func best_for(trail_seed: int) -> float:
	return float(_best.get(str(trail_seed), 0.0))


## Stores the time if it beats the old one. Returns true for a new best.
func submit(trail_seed: int, time: float) -> bool:
	var old := best_for(trail_seed)
	if old > 0.0 and time >= old:
		return false
	_best[str(trail_seed)] = time
	_save()
	return true


func remember_seed(trail_seed: int) -> void:
	last_seed = trail_seed
	_save()


func _save() -> void:
	if not saving:
		return
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save records: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify({"version": 1, "last_seed": last_seed, "best": _best}))
