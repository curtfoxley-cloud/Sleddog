extends SceneTree
## Checks the dogs, the team, and the kennel.
## Run: godot --headless --path . --script res://tests/dog_tests.gd

const DT := 1.0 / 60.0
const SAVE := "user://test_kennel.json"

var _failures := 0
var _tuning: SledTuning = load("res://data/standard_sled.tres")
var _course: Course
var _terrain: Terrain


func _initialize() -> void:
	_course = CourseGenerator.new().generate(2026)
	_terrain = Terrain.new(_course)
	_terrain.build()
	_test_generation()
	_test_roles()
	_test_lineup()
	_test_every_stat_matters()
	_test_every_position_matters()
	_test_traits()
	_test_attention()
	_test_growth()
	_test_care()
	_test_saves()
	_test_team_sizes()
	print("FAILED: %d" % _failures if _failures else "ALL PASSED")
	quit(1 if _failures else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		print("  FAIL  ", what)


func _average(changes := {}) -> DogProfile:
	var dog := DogProfile.new()
	dog.bond = 50.0
	dog.experience = 50.0
	for key in DogProfile.STATS:
		dog.stats[key] = 50.0
		dog.potential[key] = 80.0
	for key: StringName in changes:
		if key in DogProfile.STATS:
			dog.stats[key] = changes[key]
		else:
			dog.set(key, changes[key])
	return dog


func _team(size: int, changes := {}, only_role := &"") -> Array[DogProfile]:
	var out: Array[DogProfile] = []
	for i in size:
		out.append(_average(changes if only_role == &"" or TeamRoles.role(i, size) == only_role else {}))
	return out


## Seconds to finish the test trail.
func _race(dogs: Array[DogProfile], temperature := -15.0, dice := 1) -> float:
	var team := TeamDrive.new(dogs, temperature)
	team.set_seed(dice)
	var sim := SledSim.new(_course, _terrain, _tuning, team)
	sim.held = false
	var driver := AutoDriver.new()
	driver.push = true
	var clock := 0.0
	while sim.s < _course.finish_s and clock < 400.0:
		driver.drive(sim, DT)
		sim.step(DT)
		clock += DT
	return clock


func _test_generation() -> void:
	var breeds := {}
	var traits := {}
	var looks := {}
	var means := {}
	var count := 600
	for i in count:
		var dog := DogGenerator.generate(i)
		breeds[dog.breed] = breeds.get(dog.breed, 0) + 1
		_check(dog.traits.size() >= 1 and dog.traits.size() <= 3, "a dog has one to three traits")
		for a in dog.traits:
			traits[a] = true
			for b in dog.traits:
				_check(a == b or not DogTraits.clash(a, b), "traits do not clash")
		looks[JSON.stringify(dog.look.to_dict())] = true
		for key in DogProfile.STATS:
			means[key] = means.get(key, 0.0) + dog.stats[key] / count
			_check(dog.potential[key] >= dog.stats[key], "potential is never below the stat")
	_check(breeds.size() == DogBreeds.TABLE.size(), "every breed appears")
	_check(traits.size() == DogTraits.TABLE.size(), "every trait appears")
	_check(looks.size() == count, "every dog looks different (%d of %d)" % [looks.size(), count])
	for key: StringName in means:
		_check(absf(means[key] - 50.0) < 7.0, "average %s is near 50 (%.1f)" % [key, means[key]])
	var same := JSON.stringify(DogGenerator.generate(77).to_dict()) == JSON.stringify(DogGenerator.generate(77).to_dict())
	_check(same, "one seed gives one dog")
	print("dogs: %d, %s" % [count, breeds])


func _test_roles() -> void:
	var expected := {4: "lead lead wheel wheel", 6: "lead lead swing swing wheel wheel", 8: "lead lead swing swing team team wheel wheel", 10: "lead lead swing swing team team team team wheel wheel"}
	for size: int in expected:
		var got := []
		for i in size:
			got.append(TeamRoles.role(i, size))
		_check(" ".join(got) == expected[size], "roles for %d dogs" % size)
	for role: StringName in TeamRoles.TABLE:
		var total := 0.0
		for weight: float in TeamRoles.TABLE[role]["needs"].values():
			total += weight
		_check(is_equal_approx(total, 1.0), "%s weights add up" % role)
	for rating: float in TeamRoles.rate(_team(8)).values():
		_check(is_equal_approx(rating, 50.0), "average dogs rate 50 (%f)" % rating)


func _test_lineup() -> void:
	var kennel := Kennel.create(5)
	_check(kennel.dogs.size() == 12 and kennel.lineup.size() == 4, "a new kennel has 12 dogs and a team of 4")
	var leaders := kennel.lineup.slice(0, 2)
	var wheels := kennel.lineup.slice(-2)
	for size: int in [6, 8, 10, 8, 4, 10, 4]:
		kennel.resize_team(size)
		var seen := {}
		for id in kennel.lineup:
			seen[id] = true
		_check(kennel.lineup.size() == size and seen.size() == size, "team of %d has %d different dogs" % [size, size])
		_check(kennel.lineup.slice(0, 2) == leaders and kennel.lineup.slice(-2) == wheels, "leaders and wheel dogs stay put")
	var spare := kennel.dogs[7]
	kennel.assign(0, spare)
	_check(kennel.lineup[0] == spare.id and kennel.lineup.size() == 4, "a spare dog takes the slot")
	var other := kennel.lineup[3]
	kennel.assign(0, kennel.find(other))
	_check(kennel.lineup[0] == other and kennel.lineup[3] == spare.id, "two team dogs trade places")
	kennel.resize_team(8)
	var before := TeamRoles.overall(kennel.team())
	kennel.pick_best()
	var picked := {}
	for id in kennel.lineup:
		picked[id] = true
	_check(picked.size() == 8 and TeamRoles.overall(kennel.team()) > before, "the best team is better and has no dog twice")


func _test_every_stat_matters() -> void:
	var normal := _race(_team(4))
	for key: StringName in [&"strength", &"endurance", &"speed", &"recovery"]:
		var weak := _race(_team(4, {key: 25.0}))
		var strong := _race(_team(4, {key: 80.0}))
		_check(strong < normal and normal < weak, "%s changes the race (%.1f, %.1f, %.1f s)" % [key, weak, normal, strong])
		print("%-10s 25: %.1f s, 50: %.1f s, 80: %.1f s" % [key, weak, normal, strong])
	var thin := _race(_team(4, {&"cold": 20.0}), -36.0)
	var furry := _race(_team(4, {&"cold": 85.0}), -36.0)
	_check(furry < thin, "thick coats win in deep cold (%.1f, %.1f s)" % [furry, thin])
	_check(TeamDrive.chill(_average({&"cold": 90.0}), -6.0) > TeamDrive.chill(_average({&"cold": 50.0}), -6.0), "thick coats run hot on a mild day")
	print("cold at -36: 20: %.1f s, 85: %.1f s" % [thin, furry])


func _test_every_position_matters() -> void:
	var base := TeamDrive.new(_team(8)).tuned(_tuning)
	_check(is_equal_approx(TeamDrive.new(_team(4)).tuned(_tuning).hike_speed, _tuning.hike_speed), "average dogs keep the standard pace")
	var guide := {&"focus": 85.0, &"experience": 85.0}
	var lead := TeamDrive.new(_team(8, guide, &"lead")).tuned(_tuning)
	var wheel := TeamDrive.new(_team(8, guide, &"wheel")).tuned(_tuning)
	_check(lead.trail_sense > base.trail_sense and is_equal_approx(wheel.trail_sense, base.trail_sense), "a wise dog helps in lead, not at wheel")
	var strong := {&"strength": 85.0}
	var pulls := {}
	for role: StringName in TeamRoles.TABLE:
		pulls[role] = TeamDrive.new(_team(8, strong, role)).tuned(_tuning).hike_pull
	_check(pulls[&"wheel"] > pulls[&"lead"] and pulls[&"team"] > pulls[&"swing"], "strength counts most at wheel and team")
	_check(TeamDrive.new(_team(8, strong, &"wheel")).tuned(_tuning).tip_rate < base.tip_rate, "strong wheel dogs steady the sled")
	_check(TeamDrive.new(_team(8, {&"agility": 85.0}, &"swing")).tuned(_tuning).steer_response > base.steer_response, "agile swing dogs turn the team")


func _test_traits() -> void:
	var answers := {}
	for id: StringName in [&"eager", &"stubborn", &"independent"]:
		var traits: Array[StringName] = [id]
		var team := TeamDrive.new(_team(4, {&"traits": traits}))
		var clock := 0.0
		while team.hike() < 0.95:
			team.step_answers(DT, 1.0)
			clock += DT
		answers[id] = clock
	_check(answers[&"eager"] < answers[&"independent"] and answers[&"independent"] < answers[&"stubborn"], "eager dogs answer first and stubborn dogs last (%s)" % answers)
	var plain := _average()
	var drains := {}
	for id: StringName in [&"steady", &"independent"]:
		var traits: Array[StringName] = [id]
		drains[id] = TeamDrive.new(_team(4, {&"traits": traits})).runners[0].drain
	_check(drains[&"steady"] < drains[&"independent"], "steady dogs spend less")
	_check(plain.trait_factor("drain") == 1.0, "no traits, no change")
	var competitive: Array[StringName] = [&"competitive"]
	var racer := TeamDrive.new(_team(4, {&"traits": competitive}))
	_check(racer.pace(0.2, 100.0) > racer.pace(0.2, 900.0), "competitive dogs speed up near the finish")
	var vocal: Array[StringName] = [&"vocal"]
	var singer := TeamDrive.new(_team(4, {&"traits": vocal}))
	singer.step_stamina(1.0, 0.05, false, 0.2)
	var quiet := TeamDrive.new(_team(4))
	quiet.step_stamina(1.0, 0.05, false, 0.2)
	_check(singer.mean_stamina() > quiet.mean_stamina(), "a howl saves stamina off the line")


func _looks(changes: Dictionary, warn: bool) -> int:
	var total := 0
	for dice in 60:
		var team := TeamDrive.new(_team(4, changes))
		team.set_seed(dice)
		for sighting in _course.sightings:
			if warn:
				team._call_cooldown = 0.0
				team.call_on_by()
			team.step_attention(DT, _course, sighting["s"] - 10.0)
			for runner in team.runners:
				total += 1 if runner.distracted > 0.0 else 0
				runner.distracted = 0.0
	return total


func _test_attention() -> void:
	_check(_course.sightings.size() >= 3, "wildlife waits beside the trail")
	var normal := _looks({}, false)
	var sharp := _looks({&"focus": 85.0}, false)
	var curious: Array[StringName] = [&"curious"]
	var nosy := _looks({&"traits": curious}, false)
	var warned := _looks({}, true)
	_check(sharp < normal and normal < nosy, "focus and curiosity change how often dogs look (%d, %d, %d)" % [sharp, normal, nosy])
	_check(warned < normal, "an early call keeps their eyes on the trail (%d of %d)" % [warned, normal])
	var waits := {}
	for bond: float in [10.0, 95.0]:
		var team := TeamDrive.new(_team(4, {&"bond": bond}))
		team.runners[0].distracted = 3.0
		_check(team.any_distracted() and team.wander() == 0.0 or team.look_side != 0.0, "a dog looks away")
		_check(team.call_on_by() and not team.call_on_by(), "the call has a cooldown")
		waits[bond] = team.runners[0].distracted
	_check(waits[95.0] < waits[10.0] and waits[10.0] < 3.0, "a bonded dog comes back sooner (%s)" % waits)
	print("looks in 60 races: focused %d, average %d, curious %d, called %d" % [sharp, normal, nosy, warned])


func _result(good := true) -> Dictionary:
	return {"seed": 1, "time": 170.0 if good else 220.0, "par": 180.0, "previous_best": 0.0, "metres": 2100.0, "temperature": -15.0, "spills": 0}


func _test_growth() -> void:
	var kennel := Kennel.create(9)
	var dog := kennel.team()[1]
	var idle := kennel.dogs[6]
	var before := dog.stats.duplicate()
	var before_idle := idle.stats.duplicate()
	dog.path = &"sprint"
	idle.energy = 0.3
	var gained := kennel.finish_race(_result())
	_check(gained.size() == 4 and gained[1]["dog"] == dog, "each racing dog reports its gains")
	_check(dog.stats[&"speed"] > before[&"speed"] and dog.bond > 44.0 and dog.runs == 1, "a race teaches the dog and builds the bond")
	_check(idle.stats == before_idle and idle.energy > 0.3, "a dog that stays home rests")
	_check(dog.energy < 1.0 and kennel.day == 2, "a race costs energy and a day")
	for i in 400:
		kennel.finish_race(_result(i % 2 == 0))
	for each in kennel.team():
		for key in DogProfile.STATS:
			_check(each.stats[key] <= each.potential[key] + 0.001, "%s stays under its ceiling" % key)
		_check(each.bond <= 100.0 and each.experience <= 100.0 and each.energy >= 0.2, "limits hold after 400 races")
		_check(each.history.size() <= DogProfile.HISTORY, "history stays short")
	kennel = Kennel.create(9)
	var runs := 0
	dog = kennel.team()[1]
	while dog.specialty() == "" and runs < 200:
		kennel.finish_race(_result())
		runs += 1
		dog.path = &"sprint"
	_check(runs > 5 and runs < 60, "a young sprinter earns the title in a fair time (%d races)" % runs)
	print("sprint specialist after %d races, speed %.0f, bond %.0f" % [runs, dog.stats[&"speed"], dog.bond])
	for key: StringName in DogProfile.PATHS:
		var pupil := _average({&"path": key})
		kennel.dogs = [pupil] as Array[DogProfile]
		kennel.training_day()
		var best := &""
		for each in DogProfile.STATS:
			if best == &"" or pupil.stats[each] > pupil.stats[best]:
				best = each
		_check(key == &"all_round" or DogProfile.PATHS[key]["stats"][best] >= 2.5, "%s training builds the right stat (%s)" % [key, best])


func _test_care() -> void:
	var kennel := Kennel.create(3)
	var dog := kennel.dogs[5]
	var before := dog.bond
	for kind: StringName in Kennel.CARE:
		_check(kennel.care(dog, kind) != "" and kennel.care(dog, kind) == "", "%s works once a day" % kind)
	_check(dog.bond > before, "care builds the bond")
	kennel.rest_day()
	_check(kennel.care(dog, &"pet") != "", "a new day allows it again")


func _test_saves() -> void:
	var store: GDScript = load("res://src/core/kennel_store.gd")
	for each in [SAVE, SAVE + ".old", SAVE + ".new"]:
		DirAccess.remove_absolute(each)
	var kennel := Kennel.create(21)
	kennel.resize_team(8)
	kennel.dogs[4].path = &"cold"
	kennel.finish_race(_result())
	kennel.care(kennel.dogs[2], &"pet")
	store.write(kennel, SAVE)
	var back: Kennel = store.read(SAVE)
	_check(back != null and JSON.stringify(back.to_dict()) == JSON.stringify(Kennel.from_dict(JSON.parse_string(JSON.stringify(kennel.to_dict()))).to_dict()), "a saved kennel loads the same")
	_check(back.lineup == kennel.lineup and back.day == 2 and back.dogs[4].path == &"cold" and back.dogs[2].cared == kennel.dogs[2].cared, "team, day, training, and care are saved")
	_check(back.dogs[0].look.back.to_html() == kennel.dogs[0].look.back.to_html() and back.dogs[7].look.pattern == kennel.dogs[7].look.pattern, "looks are saved")
	store.write(kennel, SAVE)
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	file.store_string("{\"dogs\": [")
	file.close()
	_check(store.read(SAVE) != null, "a broken file falls back to the last good one")
	_check(Kennel.from_dict({"version": 99, "dogs": [], "lineup": []}) == null, "a save from a later version is refused")
	var odd := kennel.to_dict()
	odd["lineup"] = [1, 1, 500, 2]
	_check(Kennel.from_dict(odd).lineup.size() == 4, "a bad lineup is repaired")
	for each in [SAVE, SAVE + ".old", SAVE + ".new"]:
		DirAccess.remove_absolute(each)


func _test_team_sizes() -> void:
	var last := 999.0
	for size: int in TeamRoles.SIZES:
		var time := _race(_team(size))
		_check(time < last, "%d dogs are faster than fewer" % size)
		last = time
		print("team of %d: %.1f s (par %.0f)" % [size, time, _course.par_time * TeamRoles.PAR[size]])
	var kennel := Kennel.create(4)
	print("founders: %.1f s" % _race(kennel.team()))
	kennel.pick_best()
	_check(_race(kennel.team()) <= _race(Kennel.create(4).team()) + 3.0, "the best four keep up with the founders")
	print("best four: %.1f s, %s" % [_race(kennel.team()), kennel.team().map(func(dog: DogProfile) -> String: return dog.dog_name)])
