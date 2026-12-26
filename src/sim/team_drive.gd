class_name TeamDrive
extends RefCounted
## The team as the sled feels it: stamina, answers to commands, and attention for
## each dog. SledSim steps it. It has no nodes.
##
## Fixed qualities, such as pace and handling, change a copy of the tuning once.
## Everything that moves during a race is worked out per dog here.

## A dog looks up when wildlife is this close, m.
const NOTICE := 24.0
const CALL_COOLDOWN := 3.0
const CALL_HOLDS := 3.0
const OPENING := 15.0
const LAST_STRETCH := 400.0

class Runner:
	var profile: DogProfile
	var role := &"team"
	var share := 1.0
	var stamina := 1.0
	## How hard the dog answers Hike right now, 0 to 1.
	var drive := 0.0
	## Seconds left of looking at something else.
	var distracted := 0.0
	var tired := false
	# Fixed for the race.
	var drain := 1.0
	var recover := 1.0
	var response := 4.0
	var floor_pace := 0.68
	var notice := 0.3
	var boost_pull := 1.0
	var boost_drain := 1.0
	var finish := 1.0

var runners: Array[Runner] = []
var ratings := {}
## Which side the team is looking at. Right is positive.
var look_side := 0.0
var calls := 0
var sightings_met := 0

var _next_sighting := 0
var _call_cooldown := 0.0
var _call_holds := 0.0
var _clock := 0.0
var _opening := 1.0
var _rng := RandomNumberGenerator.new()


## `dogs` holds one dog for each slot, front pair first.
func _init(dogs: Array[DogProfile], temperature := -15.0) -> void:
	var size := dogs.size()
	ratings = TeamRoles.rate(dogs)
	# More dogs share the load.
	var load_share := pow(0.95, size / 2 - 2)
	for i in size:
		var dog := dogs[i]
		var runner := Runner.new()
		runner.profile = dog
		runner.role = TeamRoles.role(i, size)
		runner.share = TeamRoles.PULL[runner.role] * factor(dog.stat(&"strength"), 0.4)
		runner.stamina = dog.start_stamina()
		runner.drain = load_share * chill(dog, temperature) * dog.trait_factor("drain") / factor(dog.stat(&"endurance"), 0.5)
		runner.recover = factor(dog.stat(&"recovery"), 0.5) * dog.trait_factor("recover")
		runner.response = 4.5 * factor(dog.bond, 0.5) * factor(ratings[&"command"], 0.4) * dog.trait_factor("response")
		runner.floor_pace = clampf((0.68 + (dog.bond - 50.0) * 0.003) * dog.trait_factor("floor"), 0.55, 0.9)
		runner.notice = clampf(0.3 * factor(dog.stat(&"focus"), -0.8) * factor(dog.experience, -0.3) * factor(dog.temperament, 0.25) * dog.trait_factor("notice"), 0.02, 0.85)
		runner.boost_pull = factor(dog.temperament, 0.15) * dog.trait_factor("boost_pull")
		runner.boost_drain = factor(dog.temperament, 0.12)
		runner.finish = dog.trait_factor("finish")
		_opening *= dog.trait_factor("opening")
		runners.append(runner)
	_rng.randomize()


## Makes the race repeatable. Tests use it.
func set_seed(value: int) -> void:
	_rng.seed = value


## 1.0 for an average stat of 50. `spread` is the change at 0 and at 100.
static func factor(value: float, spread: float) -> float:
	return 1.0 + (value - 50.0) / 50.0 * spread


## Extra stamina that the weather costs a dog. Thin coats suffer in deep cold.
## Thick coats run a little hot on a mild day.
static func chill(dog: DogProfile, temperature: float) -> float:
	var cold := smoothstep(-8.0, -38.0, temperature)
	var tolerance := dog.stat(&"cold")
	return 1.0 + cold * (0.05 + (50.0 - tolerance) / 50.0 * 0.45) + (1.0 - cold) * maxf(tolerance - 62.0, 0.0) * 0.003


## A copy of `base` changed by who is on the team and where they run.
func tuned(base: SledTuning) -> SledTuning:
	var out: SledTuning = base.duplicate()
	var pairs := runners.size() / 2 - 2
	var pace := factor(ratings[&"pace"], 0.11) * (1.0 + 0.015 * pairs)
	out.trot_speed *= pace
	out.hike_speed *= pace
	out.boost_speed *= pace
	var pull := factor(ratings[&"pull"], 0.4) * sqrt(runners.size() / 4.0)
	out.hike_pull *= pull
	out.boost_pull *= pull
	out.climb_slow /= lerpf(1.0, pull, 0.8)
	out.powder_drag /= lerpf(1.0, pull, 0.5)
	# A long team is slower to bend.
	var bend := factor(ratings[&"handling"], 0.35)
	out.steer_response *= bend * (1.0 - 0.05 * pairs)
	out.max_curvature *= lerpf(1.0, bend, 0.4)
	out.trail_sense = clampf(out.trail_sense * factor(ratings[&"command"], 0.45), 0.2, 0.92)
	var stable := factor(ratings[&"stability"], 0.4)
	out.tip_slide *= lerpf(1.0, stable, 0.6)
	out.tip_rate /= stable
	out.spill_time /= stable
	return out


func mean_stamina() -> float:
	var total := 0.0
	for runner in runners:
		total += runner.stamina
	return total / runners.size()


func set_stamina(value: float) -> void:
	for runner in runners:
		runner.stamina = value


## How much of the hike command the team is giving, 0 to 1.
func hike() -> float:
	return _shared(func(runner: Runner) -> float: return runner.drive)


## Pull while boosting, as a multiple of the tuning.
func boost_pull() -> float:
	return _shared(func(runner: Runner) -> float: return runner.boost_pull * (0.3 if runner.distracted > 0.0 else 1.0))


## Pace that the team can hold, as a multiple. Tired dogs and dogs that look away
## slow everyone. Leaders count double when they look away.
func pace(tired_below: float, to_finish: float) -> float:
	var total := 0.0
	var weight := 0.0
	for runner in runners:
		var one := lerpf(runner.floor_pace, 1.0, smoothstep(0.0, tired_below, runner.stamina))
		if to_finish < LAST_STRETCH:
			one *= runner.finish
		var counts := 1.0
		if runner.distracted > 0.0:
			one *= 0.72
			counts = 2.0 if runner.role == &"lead" else 1.0
		total += one * counts
		weight += counts
	return total / weight


## Yaw rate from leaders that drift toward what they are looking at.
func wander() -> float:
	var out := 0.0
	for runner in runners:
		if runner.role == &"lead" and runner.distracted > 0.0:
			out -= look_side * 0.11
	return out


## Index of the sighting that the team passed most recently.
func last_sighting() -> int:
	return _next_sighting - 1


func any_distracted() -> bool:
	return runners.any(func(runner: Runner) -> bool: return runner.distracted > 0.0)


func step_answers(dt: float, command: float) -> void:
	for runner in runners:
		var goal := 0.0 if runner.distracted > 0.0 else command
		runner.drive = move_toward(runner.drive, goal, runner.response * dt)


## Spends or regains stamina. `effort` is a fraction per second, before each
## dog's own qualities. It is negative at rest.
func step_stamina(dt: float, effort: float, boosting: bool, tired_below: float) -> void:
	_clock += dt
	var mean := mean_stamina()
	for runner in runners:
		if effort > 0.0:
			var cost := effort * runner.drain * (runner.boost_drain if boosting else 1.0)
			# Fresh dogs carry tired ones, so one weak dog does not run dry alone.
			cost *= clampf(1.0 + (runner.stamina - mean) * 1.8, 0.35, 1.65)
			if _clock < OPENING:
				cost *= _opening
			runner.stamina -= cost * dt
		else:
			runner.stamina -= effort * runner.recover * dt
		runner.stamina = clampf(runner.stamina, 0.0, 1.0)
		runner.tired = runner.stamina < tired_below


## Checks for wildlife. Returns the index of the first dog to look away, or -1.
func step_attention(dt: float, course: Course, s: float) -> int:
	_call_cooldown = maxf(_call_cooldown - dt, 0.0)
	_call_holds = maxf(_call_holds - dt, 0.0)
	for runner in runners:
		runner.distracted = maxf(runner.distracted - dt, 0.0)
	while _next_sighting < course.sightings.size() and course.sightings[_next_sighting]["s"] < s:
		_next_sighting += 1
	if _next_sighting >= course.sightings.size() or course.sightings[_next_sighting]["s"] > s + NOTICE:
		return -1
	look_side = course.sightings[_next_sighting]["side"]
	_next_sighting += 1
	sightings_met += 1
	var first := -1
	for i in runners.size():
		var runner := runners[i]
		var chance := runner.notice
		var partner := runners[i ^ 1]
		if i % 2 == 1 and partner.distracted > 0.0 and &"independent" not in runner.profile.traits:
			chance *= 1.6
		if _call_holds > 0.0:
			chance *= lerpf(0.6, 0.1, runner.profile.bond / 100.0)
		if _rng.randf() < chance:
			runner.distracted = _rng.randf_range(1.8, 3.0) * factor(runner.profile.stat(&"focus"), -0.3)
			if &"gentle" in partner.profile.traits:
				runner.distracted *= 0.6
			if first < 0:
				first = i
	return first


## "On by!" Brings eyes back to the trail. Called early, it keeps them there.
## Returns false if the musher called a moment ago.
func call_on_by() -> bool:
	if _call_cooldown > 0.0:
		return false
	calls += 1
	_call_cooldown = CALL_COOLDOWN
	_call_holds = CALL_HOLDS
	for runner in runners:
		if runner.distracted > 0.0:
			var delay := lerpf(1.1, 0.15, runner.profile.bond / 100.0) / minf(runner.profile.trait_factor("response"), 1.2)
			runner.distracted = minf(runner.distracted, delay)
	return true


func _shared(value: Callable) -> float:
	var total := 0.0
	var weight := 0.0
	for runner in runners:
		total += value.call(runner) * runner.share
		weight += runner.share
	return total / weight


## Four average dogs. They drive like the tuning file, with a quick answer to
## every command and no interest in wildlife.
static func standard() -> TeamDrive:
	var dogs: Array[DogProfile] = []
	for i in 4:
		var dog := DogProfile.new()
		dog.bond = 50.0
		dog.experience = 50.0
		dogs.append(dog)
	var out := TeamDrive.new(dogs)
	for runner in out.runners:
		runner.drain = 1.0
		runner.notice = 0.0
	return out
