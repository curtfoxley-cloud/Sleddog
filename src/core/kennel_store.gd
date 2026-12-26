extends Node
## Keeps the kennel on the device. Everything that changes the kennel calls save().

const PATH := "user://kennel.json"

var kennel: Kennel
## Computer-driven runs turn this off so that tests never touch a player's save.
var saving := true


func _ready() -> void:
	kennel = read(PATH)
	if kennel == null:
		if FileAccess.file_exists(PATH):
			# Keep a file that this version cannot read. Someone may want it back.
			DirAccess.rename_absolute(PATH, PATH + ".unreadable")
		start_over()


func start_over() -> void:
	kennel = Kennel.create(randi())
	save()


func save() -> void:
	if saving:
		write(kennel, PATH)


static func read(path: String) -> Kennel:
	for each: String in [path, path + ".old"]:
		if FileAccess.file_exists(each):
			var json := JSON.new()
			if json.parse(FileAccess.get_file_as_string(each)) == OK and json.data is Dictionary:
				var out := Kennel.from_dict(json.data)
				if out:
					return out
	return null


## Writes beside the old file first. A crash part way leaves one good copy.
static func write(kennel: Kennel, path: String) -> void:
	# A browser stores files when one is closed, and does not notice a rename. It
	# stores them all at once, so writing straight over the old file is safe there.
	var direct := OS.has_feature("web")
	var file := FileAccess.open(path if direct else path + ".new", FileAccess.WRITE)
	if file == null:
		push_warning("Could not save the kennel: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(kennel.to_dict()))
	var failed := file.get_error()
	file.close()
	if failed != OK:
		push_warning("Could not save the kennel: %s" % error_string(failed))
		return
	if direct:
		return
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".old")
	DirAccess.rename_absolute(path + ".new", path)
