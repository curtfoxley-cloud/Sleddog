class_name TrailPlan
extends RefCounted
## Everything that names one race: seed, region, weather, and time of day.
## The same plan always gives the same race.

var trail_seed := 0
var region := Regions.DEFAULT
var weather := &"clear"
var time := &"day"


## Fills each empty choice from the seed.
static func create(p_seed: int, p_region := &"", p_weather := &"", p_time := &"") -> TrailPlan:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([p_seed, "plan"])
	var out := TrailPlan.new()
	out.trail_seed = p_seed
	# Every roll happens, so one fixed choice does not change the others.
	var regions := {}
	for key: StringName in Regions.TABLE:
		regions[key] = 1.0
	var region_roll := Regions.pick(rng, regions)
	out.region = p_region if Regions.TABLE.has(p_region) else region_roll
	var weather_roll := Regions.pick(rng, Regions.rule(out.region)["weather"])
	out.weather = p_weather if Weather.KINDS.has(p_weather) else weather_roll
	var times := {}
	for key: StringName in Weather.TIMES:
		times[key] = Weather.TIMES[key]["weight"]
	var time_roll := Regions.pick(rng, times)
	out.time = p_time if Weather.TIMES.has(p_time) else time_roll
	return out


func build() -> Course:
	var course := CourseGenerator.new().generate(trail_seed, region)
	if course:
		course.conditions = Conditions.roll(trail_seed, region, weather, time)
		course.par_time = CourseGenerator.estimate_par(course)
	return course


## Name for saved times. The weather and the light change how hard a trail is.
func key() -> String:
	return "%s-%d-%s-%s" % [region, trail_seed, weather, time]
