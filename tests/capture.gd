extends SceneTree
## Plays a race with the auto driver and saves frames as images.
## Run: godot --fixed-fps 60 --path . --script res://tests/capture.gd -- --trail=2026 --out=/tmp/shots --at=2,10,30

# Race uses autoloads, which do not exist yet when this script compiles. So the
# phases are named here instead of read from Race.Phase.
const TITLE := 1
const FINISHED := 4

var _out := "/tmp/shots"
var _at := PackedFloat64Array([1.0, 8.0, 20.0, 40.0])
var _title := true
var _finish := false
## Segment kinds to jump to, each with an offset in metres, like creek+20.
var _spots := PackedStringArray()
var _touch := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.get_slice("=", 1)
		elif arg.begins_with("--at="):
			_at = arg.get_slice("=", 1).split_floats(",")
		elif arg == "--no-title":
			_title = false
		elif arg.begins_with("--spots="):
			_spots = arg.get_slice("=", 1).split(",")
		elif arg == "--touch":
			_touch = true
		elif arg == "--finish":
			_finish = true
	# Frames between shots are not drawn. This needs --fixed-fps to keep time.
	RenderingServer.render_loop_enabled = false
	DirAccess.make_dir_recursive_absolute(_out)
	_capture()


func _capture() -> void:
	var race: Node = load("res://src/race/race.tscn").instantiate()
	root.add_child(race)
	race.set("driver", AutoDriver.new())
	while race.get("phase") != TITLE:
		await process_frame
	if _title:
		for i in 6:
			await process_frame
		await _save("title")
	if _touch:
		root.get_node("GameInput").set("device", 2)
	race.call("start_countdown")
	race.set("_countdown", 0.05)
	race.set("_camera_blend", 1.0)
	for when in _at:
		# Skip drawing between the moments that we want to see.
		while race.get("time") < when and race.get("phase") != FINISHED:
			await process_frame
		await _save("t%05.1f" % when)
	for spot in _spots:
		var sim: SledSim = race.get("sim")
		var kind := StringName(spot.get_slice("+", 0))
		for segment in sim.course.segments:
			if segment["kind"] == kind:
				sim.place_at(segment["start"] + spot.get_slice("+", 1).to_float() - 30.0, 0.0)
				sim.velocity = Course.forward(sim.yaw) * 11.0
				break
		if kind == &"log":
			for item in sim.course.obstacles:
				if item["kind"] == Course.Obstacle.LOG:
					sim.place_at(item["s"] - 24.0, 0.0)
					break
		if kind == &"spill":
			sim.tip = 1.3
		for i in 60:
			await process_frame
		await _save(spot)
	if _finish:
		while race.get("phase") != FINISHED:
			await process_frame
		for i in 30:
			await process_frame
		await _save("finish")
	quit()


func _save(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, name])
	print("saved ", name)
	RenderingServer.render_loop_enabled = false
