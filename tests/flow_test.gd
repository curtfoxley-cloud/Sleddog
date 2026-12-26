extends SceneTree
## Walks the real race scene through title, countdown, pause, restart, finish,
## a new trail, and the kennel. Run: godot --headless --fixed-fps 60 --path . --script res://tests/flow_test.gd

const TITLE := 1
const COUNTDOWN := 2
const RACING := 3
const FINISHED := 4
const KENNEL := 5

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


func _button(parent: Node, text: String) -> Button:
	for each: Button in parent.find_children("*", "Button", true, false):
		if each.text == text and each.is_visible_in_tree():
			return each
	return null


func _visit_kennel(race: Node) -> void:
	var store := root.get_node("KennelStore")
	store.set("kennel", Kennel.create(8))
	race.call("open_kennel")
	for i in 30:
		await process_frame
	var kennel: Kennel = store.get("kennel")
	_check(race.get("phase") == KENNEL and _button(race, "Pet") != null, "the kennel opens on a dog")
	var bond := kennel.dogs[0].bond
	_button(race, "Pet").pressed.emit()
	_check(kennel.dogs[0].bond > bond and _button(race, "Pet").disabled, "petting works once")
	_button(race, "Training: All-round").pressed.emit()
	_check(kennel.dogs[0].path == &"sprint", "the training focus changes")
	_button(race, "Team").pressed.emit()
	_button(race, "10").pressed.emit()
	_check(kennel.lineup.size() == 10, "the team grows to ten")
	_button(race, "Pick the best team").pressed.emit()
	_button(race, "Train a day").pressed.emit()
	_check(kennel.day == 2, "training takes a day")
	for i in 600:
		await process_frame
	_button(race, "To the trail").pressed.emit()
	_check(race.get("phase") == TITLE and race.get("sim").team.runners.size() == 10, "ten dogs are hitched")
	race.call("start_countdown")
	await _until(race, RACING, 300)
	for i in 300:
		await process_frame
	var sim: SledSim = race.get("sim")
	_check(sim.speed() > 3.0, "ten dogs pull the sled")
	# Finish as a player would, so that the dogs learn.
	sim.place_at(sim.course.finish_s - 4.0, 0.0)
	race.set("driver", null)
	_check(await _until(race, FINISHED, 600), "the big team finishes")
	_check(kennel.day == 3 and kennel.team()[0].runs == 1, "the race goes into each dog's history")
	_check(race.find_children("*", "DogBadge", true, false).size() >= 10, "the finish shows what each dog learned")
	race.call("restart")
	_check(race.get("sim").stamina < 1.0, "tired dogs start with less stamina")


func _choose_trail(race: Node) -> void:
	_button(race, "Choose trail").pressed.emit()
	await process_frame
	_check(_button(race, "Make this trail") != null, "the trail choices open")
	for choice: String in ["Yukon", "Blizzard", "Night"]:
		_button(race, choice).pressed.emit()
	_button(race, "Make this trail").pressed.emit()
	await process_frame
	_check(await _until(race, TITLE, 600), "the chosen trail loads")
	var course: Course = race.get("course")
	_check(course.region == &"yukon" and course.conditions.weather == &"blizzard" and course.conditions.time == &"night", "the trail matches the choices")
	_button(race, "New trail").pressed.emit()
	await process_frame
	await _until(race, TITLE, 600)
	_check(race.get("course").region == &"yukon", "the next new trail keeps the choices")


func _walk() -> void:
	var race: Node = load("res://src/race/race.tscn").instantiate()
	for store in ["KennelStore", "Records"]:
		root.get_node(store).set("saving", false)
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
	await _choose_trail(race)
	await _visit_kennel(race)
	print("FAILED: %d" % _failures if _failures else "ALL PASSED")
	quit(1 if _failures else 0)
