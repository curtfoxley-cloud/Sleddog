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
var _kennel := false
var _team := 4
## Frames drawn before each picture. Falling snow needs about 60 to fill the air.
var _settle := 5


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
		elif arg == "--kennel":
			_kennel = true
		elif arg.begins_with("--team="):
			_team = int(arg.get_slice("=", 1))
		elif arg.begins_with("--settle="):
			_settle = int(arg.get_slice("=", 1))
		elif arg == "--phone":
			root.content_scale_factor = 1.2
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
	# The autoloads load their files on the first frame.
	await process_frame
	var dogs := Kennel.create(5)
	dogs.resize_team(_team)
	root.get_node("KennelStore").set("kennel", dogs)
	root.add_child(race)
	for store in ["KennelStore", "Records"]:
		root.get_node(store).set("saving", false)
	race.set("driver", AutoDriver.new())
	while race.get("phase") != TITLE:
		await process_frame
	if _kennel:
		await _visit_kennel(race)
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
		if kind == &"sea":
			# The spot on the trail where the shore is closest.
			var ground: Terrain = sim.ground
			var best := INF
			for i in range(100, int(sim.course.finish_s), 5):
				for side: float in [-1.0, 1.0]:
					for off in range(20, 90, 5):
						if off < best and ground.land_at(sim.course.offset_point(i, side * off)) < ground.sea_level:
							best = off
							sim.place_at(i - 25.0, 0.0)
			print("shore is %.0f m away" % best)
		if kind == &"log":
			for item in sim.course.obstacles:
				if item["kind"] == Course.Obstacle.LOG:
					sim.place_at(item["s"] - 24.0, 0.0)
					break
		if kind == &"wildlife":
			var seen: Dictionary = sim.course.sightings[1]
			sim.team.set_seed(3)
			sim.place_at(seen["s"] - 32.0, 0.0)
			for runner in sim.team.runners:
				runner.notice = 0.6
		if kind == &"spill":
			sim.tip = 1.3
		for i in 60:
			await process_frame
		await _save(spot)
	if _finish:
		var last: SledSim = race.get("sim")
		last.place_at(last.course.finish_s - 30.0, 0.0)
		race.set("driver", null)
		while race.get("phase") != FINISHED:
			await process_frame
		for i in 30:
			await process_frame
		await _save("finish")
	quit()


func _visit_kennel(race: Node) -> void:
	race.call("open_kennel")
	var screen: Node = race.find_children("*", "KennelScreen", true, false)[0]
	for shot: Array in [["dog", 0], ["pet", 2], ["other", 9]]:
		screen.call("_pick_dog", shot[1])
		for i in 150:
			await process_frame
		if shot[0] == "pet":
			screen.call("_give", &"pet")
			for i in 50:
				await process_frame
		await _save("kennel_" + shot[0])
	screen.call("_show_tab", true)
	for i in 260:
		await process_frame
	await _save("kennel_team")
	screen.hide()
	await _save("kennel_yard")
	screen.show()
	race.call("close_kennel")


func _save(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in _settle:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [_out, name])
	print("saved ", name)
	RenderingServer.render_loop_enabled = false
