extends SceneTree
## Headless checks. Run: godot --headless --path . --script res://tests/run_tests.gd
##
## Add `-- trails=200 races=12` to change how many seeds are covered.

const DT := 1.0 / 60.0

var _failures := 0
var _tuning: SledTuning = load("res://data/standard_sled.tres")


func _initialize() -> void:
	var trails := 120
	var races := 8
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("trails="):
			trails = int(arg.get_slice("=", 1))
		elif arg.begins_with("races="):
			races = int(arg.get_slice("=", 1))
	_test_trails(trails)
	_test_same_seed()
	_test_controls()
	_test_stamina()
	_test_crash()
	_test_never_stuck()
	_test_jump()
	_test_spill()
	_test_races(races)
	_test_crash_report()
	print("FAILED: %d" % _failures if _failures else "ALL PASSED")
	quit(1 if _failures else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		print("  FAIL  ", what)


func _ready_sim(trail_seed: int) -> SledSim:
	var course := CourseGenerator.new().generate(trail_seed)
	var terrain := Terrain.new(course)
	terrain.build()
	var sim := SledSim.new(course, terrain, _tuning)
	sim.held = false
	return sim


func _test_trails(count: int) -> void:
	var kinds := {}
	var obstacles := 0
	var began := Time.get_ticks_msec()
	for i in count:
		var course := CourseGenerator.new().generate(i * 7919 + 1)
		_check(course != null, "seed %d makes a trail" % i)
		if course == null:
			continue
		var problems := CourseGenerator.validate(course)
		_check(problems.is_empty(), "seed %d: %s" % [i, ", ".join(problems)])
		obstacles += course.obstacles.size()
		for segment in course.segments:
			kinds[segment["kind"]] = kinds.get(segment["kind"], 0) + 1
	_check(kinds.size() == Regions.rule(Regions.DEFAULT)["segments"].size(), "every segment kind appears")
	print("trails: %d, %.1f obstacles each, %.0f ms each, %s" % [count, float(obstacles) / count, float(Time.get_ticks_msec() - began) / count, kinds])


func _test_same_seed() -> void:
	var a := CourseGenerator.new().generate(4242)
	var b := CourseGenerator.new().generate(4242)
	var c := CourseGenerator.new().generate(4243)
	_check(a.points == b.points and a.heights == b.heights and a.obstacles == b.obstacles, "one seed gives one trail")
	_check(a.points != c.points, "another seed gives another trail")


func _run(sim: SledSim, seconds: float) -> void:
	for i in int(seconds / DT):
		sim.step(DT)


func _test_controls() -> void:
	var sim := _ready_sim(1)
	_run(sim, 6.0)
	var trot := sim.speed()
	_check(absf(trot - _tuning.trot_speed) < 1.5, "the team trots with no input (%.1f m/s)" % trot)
	sim.hike = 1.0
	_run(sim, 4.0)
	var hike := sim.speed()
	_check(hike > trot + 3.0, "hike is faster than a trot (%.1f m/s)" % hike)
	sim.hike = 0.0
	sim.brake = 1.0
	_run(sim, 3.0)
	_check(sim.speed() < 0.2, "the brake stops the sled (%.2f m/s)" % sim.speed())

	for side: float in [-1.0, 1.0]:
		sim = _ready_sim(1)
		_run(sim, 3.0)
		var before := sim.lateral
		sim.steer = side
		_run(sim, 0.7)
		_check((sim.lateral - before) * side > 0.4, "steer %+d moves the sled that way (%.2f m)" % [int(side), sim.lateral - before])


func _test_stamina() -> void:
	var sim := _ready_sim(1)
	sim.boost = true
	_run(sim, 4.0)
	_check(sim.stamina < 0.75 and sim.speed() > _tuning.hike_speed, "boost is fast and costs stamina (%.2f left, %.1f m/s)" % [sim.stamina, sim.speed()])
	var low := sim.stamina
	sim.boost = false
	_run(sim, 4.0)
	_check(sim.stamina > low, "trotting rests the dogs")


func _test_crash() -> void:
	var sim := _ready_sim(1)
	var rock: Dictionary
	for item in sim.course.obstacles:
		if item["kind"] == Course.Obstacle.ROCK:
			rock = item
			break
	sim.place_at(rock["s"] - 8.0, rock["lateral"])
	sim.velocity = Course.forward(sim.yaw) * 11.0
	var hit := false
	for i in 90:
		sim.step(DT)
		for event in sim.events:
			hit = hit or event[0] == SledSim.Event.HIT
		sim.events.clear()
		var gap: float = sim.position.distance_to(rock["a"])
		_check(gap > rock["radius"], "the sled stays out of the rock")
	_check(hit, "hitting a rock counts as a hit")
	_run(sim, 6.0)
	_check(sim.s > rock["s"], "the team gets going again after a crash")


## Runs into logs, rocks, and trunks in every way a player might, and checks that
## the sled always gets past within a few seconds.
func _test_never_stuck() -> void:
	var tried := 0
	var stuck := 0
	var longest := 0.0
	for trail_seed in [1, 77, 2026]:
		var sim := _ready_sim(trail_seed)
		for item in sim.course.obstacles:
			if item["kind"] == Course.Obstacle.DRIFT:
				continue
			var side := signf(sim.course.locate(item["b"], item["s"]).y)
			for into: float in [0.0, 0.8, 2.0, 3.5]:
				for steer: float in [0.0, side, -side]:
					for hike: float in [0.0, 1.0]:
						sim.stamina = 1.0
						sim.place_at(item["s"] - 6.0, item["lateral"] + side * into)
						sim.velocity = Course.forward(sim.yaw) * 9.0
						sim.hike = hike
						var clock := 0.0
						while sim.s < item["s"] + 4.0 and clock < 12.0:
							# Players hold a turn for a while, then let go.
							sim.steer = steer if clock < 3.0 else 0.0
							sim.step(DT)
							clock += DT
						sim.events.clear()
						tried += 1
						stuck += 1 if clock >= 12.0 else 0
						longest = maxf(longest, clock)
	print("obstacle hits: %d, longest %.1f s to get past" % [tried, longest])
	_check(stuck == 0, "the sled never stays stuck (%d of %d did)" % [stuck, tried])


func _test_jump() -> void:
	var sim := _ready_sim(2026)
	for segment in sim.course.segments:
		if segment["kind"] == &"rollers":
			sim.place_at(segment["start"], 0.0)
			break
	sim.velocity = Course.forward(sim.yaw) * 15.0
	sim.boost = true
	var landings := 0
	for i in 420:
		sim.step(DT)
		_check(sim.height >= sim.ground.height_at(sim.position) - 0.001, "the sled stays above the snow")
		for event in sim.events:
			landings += 1 if event[0] == SledSim.Event.LAND else 0
		sim.events.clear()
	_check(landings > 0, "boosting over rollers leaves the ground and lands")


func _test_spill() -> void:
	var sim := _ready_sim(1)
	sim.tip = 1.2
	sim.velocity = Course.forward(sim.yaw) * 10.0
	sim.step(DT)
	_check(sim.spilled > 0.0, "a full tip spills the sled")
	_run(sim, _tuning.spill_time + 2.0)
	_check(sim.spilled <= 0.0 and sim.speed() > 2.0, "the team gets going again after a spill")


func _test_races(count: int) -> void:
	for i in count:
		var began := Time.get_ticks_msec()
		var sim := _ready_sim(i * 104729 + 3)
		var built := Time.get_ticks_msec() - began
		var driver := AutoDriver.new()
		var clock := 0.0
		var tally := {SledSim.Event.HIT: 0, SledSim.Event.SPILL: 0, SledSim.Event.LAND: 0}
		var top := 0.0
		var off := 0.0
		while sim.s < sim.course.finish_s and clock < 400.0:
			driver.drive(sim, DT)
			sim.step(DT)
			clock += DT
			top = maxf(top, sim.speed())
			off += sim.powder * DT
			for event in sim.events:
				if tally.has(event[0]):
					tally[event[0]] += 1
			sim.events.clear()
		_check(sim.s >= sim.course.finish_s, "race %d finishes" % i)
		_check(tally[SledSim.Event.HIT] <= 3, "race %d can be driven without a crash-fest (%d hits)" % [i, tally[SledSim.Event.HIT]])
		print("race %d: %.0f s, par %.0f s, top %.1f m/s, hits %d, spills %d, landings %d, %.1f s in powder, stamina %.2f, built in %d ms" % [i, clock, sim.course.par_time, top, tally[SledSim.Event.HIT], tally[SledSim.Event.SPILL], tally[SledSim.Event.LAND], off, sim.stamina, built])


## A small tombstone, written with Android's own tombstone.proto.
func _test_crash_report() -> void:
	const TOMBSTONE := "CAESC3NhbXN1bmcvdDJzKGQwjgFSIwgLEgdTSUdTRUdWGAEiC1NFR1ZfTUFQRVJSQAFIkICAgLAPehoKGG51bGwgcG9pbnRlciBkZXJlZmVyZW5jZYIBiAEIjgESggEIjgESC0dMVGhyZWFkIDc3IkIIoOUHEJCAgICwj4CAtAEiDmdsRHJhd0VsZW1lbnRzMiEvdmVuZG9yL2xpYjY0L2VnbC9saWJHTEVTX21hbGkuc28iLAiZATInL2RhdGEvYXBwL2xpYi9hcm02NC9saWJnb2RvdF9hbmRyb2lkLnNvggEqCGQSJghkEgRtYWluIhwIASIMd3JvbmdfdGhyZWFkMgoveC9saWJjLnNvoAGDAQ=="
	var bytes := Marshalls.base64_to_raw(TOMBSTONE)
	var text := CrashReport.tombstone(bytes)
	_check("SIGSEGV SEGV_MAPERR at 0x7b00000010, after 131 s" in text, "a crash report names the signal")
	_check("null pointer dereference" in text, "a crash report gives the cause")
	_check("GLThread 77" in text and "libGLES_mali.so +0x1f2a0 glDrawElements" in text, "a crash report lists the calls")
	_check("wrong_thread" not in text, "a crash report skips the other threads")
	# A file that was cut short must not hang or fail.
	for length in bytes.size():
		CrashReport.tombstone(bytes.slice(0, length))
