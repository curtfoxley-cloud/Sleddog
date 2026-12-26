extends SceneTree
## Walks the real race scene through title, countdown, pause, restart, finish,
## and a new trail. Run: godot --headless --fixed-fps 60 --path . --script res://tests/flow_test.gd

const TITLE := 1
const COUNTDOWN := 2
const RACING := 3
const FINISHED := 4

var _failures := 0


func _initialize() -> void:
	_walk()


func _check(ok: bool, what: String) -> void:
	print("  ok    " if ok else "  FAIL  ", what)
	_failures += 0 if ok else 1


func _until(race: Node, phase: int, frames: int) -> bool:
	for i in frames:
		if race.get("phase") == phase:
			return true
		await process_frame
	return false


func _walk() -> void:
	var race: Node = load("res://src/race/race.tscn").instantiate()
	race.set("driver", AutoDriver.new())
	root.add_child(race)
	_check(await _until(race, TITLE, 600), "the trail loads and the title shows")
	var first: int = race.get("course").trail_seed
	race.call("start_countdown")
	_check(race.get("time") == 0.0 and race.get("sim").held, "the sled holds during the countdown")
	_check(await _until(race, RACING, 300), "the countdown ends")
	for i in 120:
		await process_frame
	race.call("set_paused", true)
	var paused_at: float = race.get("time")
	for i in 60:
		await process_frame
	_check(paused_at > 1.0 and race.get("time") == paused_at, "pause stops the clock")
	race.call("set_paused", false)
	for i in 30:
		await process_frame
	_check(race.get("time") > paused_at, "resume starts the clock again")
	race.call("restart")
	_check(race.get("phase") == COUNTDOWN and race.get("time") == 0.0, "restart goes back to the line")
	await _until(race, RACING, 300)
	_check(await _until(race, FINISHED, 60 * 300), "the race reaches the finish")
	var time: float = race.get("time")
	for i in 400:
		await process_frame
	_check(race.get("time") == time, "the clock stops at the finish")
	_check(race.get("sim").speed() < 0.5, "the team pulls up after the finish")
	race.call("new_trail")
	await process_frame
	_check(await _until(race, TITLE, 600), "a new trail loads")
	_check(race.get("course").trail_seed != first, "the new trail has a new seed")
	print("FAILED: %d" % _failures if _failures else "ALL PASSED")
	quit(1 if _failures else 0)
