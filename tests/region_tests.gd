extends SceneTree
## Checks the regions, the terrain kinds, and the weather.
## Run: godot --headless --path . --script res://tests/region_tests.gd
##
## Add `-- trails=60 races=4` to change how many seeds each region gets, and
## `region=yukon` to check one region.

const DT := 1.0 / 60.0

var _failures := 0
var _tuning: SledTuning = load("res://data/standard_sled.tres")


func _initialize() -> void:
	var trails := 40
	var races := 3
	var regions := Regions.TABLE.keys()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("trails="):
			trails = int(arg.get_slice("=", 1))
		elif arg.begins_with("races="):
			races = int(arg.get_slice("=", 1))
		elif arg.begins_with("region="):
			regions = [StringName(arg.get_slice("=", 1))]
	for region: StringName in regions:
		_test_trails(region, trails)
		_test_races(region, races)
		_test_reckless(region)
	if regions.size() > 1 or regions[0] == Regions.DEFAULT:
		_test_plans()
		_test_weather()
		_test_bridge()
		_test_fork()
		_test_bad_ice()
	print("FAILED: %d" % _failures if _failures else "ALL PASSED")
	quit(1 if _failures else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		print("  FAIL  ", what)


func _sim(course: Course) -> SledSim:
	var terrain := Terrain.new(course)
	terrain.build()
	var sim := SledSim.new(course, terrain, _tuning)
	sim.held = false
	return sim


## The first trail in a region that has a segment of this kind, past the start.
func _find(region: StringName, kind: StringName) -> Array:
	for trail_seed in range(1, 60):
		var course := CourseGenerator.new().generate(trail_seed, region)
		for segment in course.segments:
			if segment["kind"] == kind and segment["start"] > 140.0:
				return [course, segment]
	_check(false, "%s has a %s" % [region, kind])
	return []


func _test_trails(region: StringName, count: int) -> void:
	var kinds := {}
	var longest := 0.0
	var began := Time.get_ticks_msec()
	for i in count:
		var course := CourseGenerator.new().generate(i * 7919 + 1, region)
		_check(course != null, "%s seed %d makes a trail" % [region, i])
		if course == null:
			continue
		_check(CourseGenerator.validate(course).is_empty(), "%s seed %d is valid" % [region, i])
		longest = maxf(longest, course.race_length())
		for segment in course.segments:
			kinds[segment["kind"]] = kinds.get(segment["kind"], 0) + 1
	for kind: StringName in Regions.rule(region)["segments"]:
		_check(kinds.has(kind), "%s has %s" % [region, kind])
	print("%s: %d trails, %.0f ms each, longest %.0f m, %s" % [region, count, float(Time.get_ticks_msec() - began) / count, longest, kinds])


## Every region is driven in different weather, on both sides of each island.
func _test_races(region: StringName, count: int) -> void:
	var weathers: Array = Regions.rule(region)["weather"].keys()
	for i in count:
		var plan := TrailPlan.create(i * 104729 + 3, region, weathers[(i * 3 + 1) % weathers.size()])
		var began := Time.get_ticks_msec()
		var course := plan.build()
		var sim := _sim(course)
		var built := Time.get_ticks_msec() - began
		var driver := AutoDriver.new()
		driver.route = 1.0 if i % 2 else -1.0
		var clock := 0.0
		var tally := {}
		var top := 0.0
		var off := 0.0
		while sim.s < course.finish_s and clock < 700.0:
			driver.drive(sim, DT)
			sim.step(DT)
			clock += DT
			top = maxf(top, sim.speed())
			off += sim.powder * DT
			for event in sim.events:
				var title: String = SledSim.Event.keys()[event[0]]
				tally[title] = tally.get(title, 0) + 1
			sim.events.clear()
		_check(sim.s >= course.finish_s, "%s finishes" % plan.key())
		_check(tally.get("HIT", 0) <= 3, "%s can be driven cleanly (%s)" % [plan.key(), tally])
		_check(clock > course.par_time * 0.8 and clock < course.par_time * 1.25, "%s has a fair par" % plan.key())
		print("  %s: %.1f km in %.0f s, par %.0f s, top %.1f m/s, %.1f s off trail, stamina %.2f, %s, built in %d ms" % [plan.key(), course.race_length() / 1000.0, clock, course.par_time, top, off, sim.stamina, tally, built])


## Steers at random and never brakes. Nothing on the trail may hold the sled.
func _test_reckless(region: StringName) -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var longest := 0.0
	var clock := 0.0
	for trail_seed in [11, 12, 13]:
		var sim := _sim(TrailPlan.create(trail_seed, region).build())
		var furthest := 0.0
		var waiting := 0.0
		var hold := 0.0
		while sim.s < sim.course.finish_s and waiting < 15.0:
			hold -= DT
			if hold <= 0.0:
				hold = dice.randf_range(0.3, 1.6)
				sim.steer = [-1.0, -0.4, 0.0, 0.0, 0.4, 1.0][dice.randi() % 6]
				sim.boost = dice.randf() < 0.3
			sim.hike = 1.0
			sim.step(DT)
			sim.events.clear()
			clock += DT
			waiting += DT
			if sim.s > furthest + 1.0:
				furthest = sim.s
				longest = maxf(longest, waiting)
				waiting = 0.0
		_check(sim.s >= sim.course.finish_s, "%s trail %d never holds a reckless sled (stopped at %.0f m, %s)" % [region, trail_seed, sim.s, sim.course.segment_at(sim.s)["kind"]])
	print("  reckless: %.0f s in all, longest stop %.1f s" % [clock, longest])


func _test_plans() -> void:
	var seen := {}
	var lights := 0
	var nights := 0
	for i in 400:
		var plan := TrailPlan.create(i)
		_check(plan.key() == TrailPlan.create(i).key(), "a seed always gives the same plan")
		for each: StringName in [plan.region, plan.weather, plan.time]:
			seen[each] = true
		if plan.time == &"night":
			nights += 1
			lights += 1 if Conditions.roll(i, plan.region, plan.weather, plan.time).aurora else 0
	_check(seen.size() == Regions.TABLE.size() + Weather.KINDS.size() + Weather.TIMES.size(), "every region, weather, and time appears")
	_check(lights > 0 and lights < nights / 2, "northern lights are an occasional sight (%d of %d nights)" % [lights, nights])
	var fixed := TrailPlan.create(12, &"yukon", &"blizzard", &"night")
	_check(fixed.key() == "yukon-12-blizzard-night", "a player's choices are kept")
	var a := fixed.build()
	var b := fixed.build()
	_check(a.points == b.points and a.obstacles == b.obstacles and a.conditions.wind == b.conditions.wind, "one plan gives one race")


## The same trail and driver in each kind of weather.
func _test_weather() -> void:
	var found := _find(&"nwt", &"lake")
	if found.is_empty():
		return
	var course: Course = found[0]
	var terrain := Terrain.new(course)
	terrain.build()
	var times := {}
	var pars := {}
	for weather: StringName in Weather.KINDS:
		course.conditions = Conditions.roll(5, &"nwt", weather, &"day")
		pars[weather] = CourseGenerator.estimate_par(course)
		var sim := SledSim.new(course, terrain, _tuning)
		sim.held = false
		var driver := AutoDriver.new()
		var clock := 0.0
		while sim.s < course.finish_s and clock < 900.0:
			driver.drive(sim, DT)
			sim.step(DT)
			clock += DT
		times[weather] = clock
		print("  weather %s: %.0f s, par %.0f s, %d °C, wind %.0f m/s" % [weather, clock, pars[weather], course.conditions.temperature, course.conditions.wind.length()])
	_check(times[&"blizzard"] > times[&"heavy_snow"] and times[&"heavy_snow"] > times[&"light_snow"], "worse snow is slower")
	_check(pars[&"blizzard"] > pars[&"clear"] + 5.0, "par allows for a blizzard")
	course.conditions = Conditions.roll(5, &"nwt", &"freezing_rain", &"day")
	var glazed := SledSim.new(course, terrain, _tuning)
	course.conditions = Conditions.new()
	var firm := SledSim.new(course, terrain, _tuning).grip()
	course.conditions = Conditions.roll(5, &"nwt", &"freezing_rain", &"day")
	_check(glazed.grip() < firm * 0.8, "freezing rain takes grip away")

	# Hands off, on open tundra, with the wind across the trail.
	var drift := {}
	for blow: float in [-14.0, 0.0, 14.0]:
		course.conditions = Conditions.new()
		for segment in course.segments:
			if segment["kind"] == &"lake":
				var sim := SledSim.new(course, terrain, _tuning)
				sim.held = false
				sim.place_at(segment["start"] + 40.0, 0.0)
				sim.velocity = Course.forward(sim.yaw) * 9.0
				course.conditions.wind = Course.right(sim.yaw) * blow
				for i in 180:
					sim.step(DT)
				drift[blow] = sim.lateral
				break
	print("  drift in 3 s: ", drift)
	_check(drift[14.0] > drift[0.0] + 0.25 and drift[-14.0] < drift[0.0] - 0.25, "wind pushes the sled across a lake")


func _test_bridge() -> void:
	var found := _find(&"yukon", &"bridge")
	if found.is_empty():
		return
	var course: Course = found[0]
	var bridge := course.bridges[0]
	var sim := _sim(course)
	var middle: float = bridge["start"] + bridge["length"] * 0.5
	var at := course.point_at(middle)
	_check(absf(sim.ground.height_at(at) - course.height_at(middle)) < 0.01, "the deck is level with the trail")
	_check(sim.ground.land_at(at) < course.height_at(middle) - 3.0, "there is a ravine under the deck")
	for steer: float in [-1.0, -0.4, 0.4, 1.0]:
		sim.place_at(bridge["start"] - 12.0, 0.0)
		sim.velocity = Course.forward(sim.yaw) * 12.0
		var clock := 0.0
		var fell := false
		while sim.s < bridge["start"] + bridge["length"] + 6.0 and clock < 20.0:
			sim.steer = steer if clock < 4.0 else 0.0
			sim.step(DT)
			clock += DT
			fell = fell or sim.height < course.height_at(sim.s) - 1.5
		_check(not fell and clock < 20.0, "rails keep the sled on the bridge at steer %.1f (%.1f s)" % [steer, clock])


func _test_fork() -> void:
	var found := _find(&"interior", &"fork")
	if found.is_empty():
		return
	var course: Course = found[0]
	var fork := course.forks[0]
	var middle: float = fork["start"] + fork["length"] * 0.5
	var ice: float = fork["ice_side"]
	_check(course.surface_at(middle, ice) == Course.Surface.ICE and course.surface_at(middle, -ice) == Course.Surface.PACKED, "one route is ice and the other is packed")
	var sim := _sim(course)
	var times := {}
	for side: float in [ice, -ice]:
		sim.place_at(fork["start"] - 20.0, 0.0)
		sim.velocity = Course.forward(sim.yaw) * 9.0
		sim.stamina = 1.0
		var driver := AutoDriver.new()
		driver.route = side
		var clock := 0.0
		var strayed := false
		while sim.s < fork["start"] + fork["length"] + 10.0 and clock < 60.0:
			driver.drive(sim, DT)
			sim.step(DT)
			clock += DT
			if absf(sim.s - middle) < 20.0:
				strayed = strayed or sim.lateral * side < course.islands[int(sim.s)]
		times[side] = clock
		_check(not strayed, "the %s route can be held" % ("ice" if side == ice else "packed"))
	print("  fork: ice %.1f s, packed %.1f s" % [times[ice], times[-ice]])
	_check(times[ice] < times[-ice], "a clean run on the ice is faster")


func _test_bad_ice() -> void:
	var found := _find(&"minnesota", &"lake")
	if found.is_empty():
		return
	var sim := _sim(found[0])
	for kind: Course.Obstacle in [Course.Obstacle.THIN_ICE, Course.Obstacle.CRACK]:
		var tried := false
		for item in sim.course.obstacles:
			if item["kind"] != kind or tried:
				continue
			tried = true
			sim.stamina = 1.0
			sim.place_at(item["s"] - 9.0, item["lateral"] + (item["side"] if kind == Course.Obstacle.CRACK else 0.0))
			sim.velocity = Course.forward(sim.yaw) * 11.0
			sim.events.clear()
			for i in 240:
				sim.step(DT)
			var want := SledSim.Event.BREAK if kind == Course.Obstacle.THIN_ICE else SledSim.Event.CRACK
			_check(sim.events.any(func(event: Array) -> bool: return event[0] == want), "bad ice is felt")
			_check(sim.s > item["s"] + 5.0, "bad ice never holds the sled")
