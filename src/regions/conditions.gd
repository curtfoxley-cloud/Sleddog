class_name Conditions
extends RefCounted
## The weather and light of one race. The simulation and the picture both read it.
## The default is a calm, clear day that changes nothing.

## Gusts and squalls come and go over about this distance, m.
const GUST_SPAN := 85.0
## Push from the wind on the sled, m/s² for each m/s.
const WIND_PUSH := 0.13
## Pace lost for each m/s of headwind.
const WIND_SLOW := 0.013

var weather := &"clear"
var time := &"day"
## Air temperature in degrees Celsius.
var temperature := -15.0
## Where the wind blows to, in plan coordinates, m/s.
var wind := Vector2.ZERO
var grip := 1.0
var pace := 1.0
var soft := 0.0
var drain := 1.0
var aurora := false

var _phase := 0.0


static func roll(trail_seed: int, region: StringName, p_weather: StringName, p_time: StringName) -> Conditions:
	var out := Conditions.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([trail_seed, "conditions"])
	var kind: Dictionary = Weather.KINDS[p_weather]
	var cold: Array = Regions.rule(region)["cold"]
	out.weather = p_weather
	out.time = p_time
	out.temperature = roundf(rng.randf_range(cold[0], cold[1])) + kind["chill"]
	if p_time == &"night":
		out.temperature -= 4.0
	if p_weather == &"freezing_rain":
		out.temperature = -1.0
	out.temperature = clampf(out.temperature, -52.0, -1.0)
	out.wind = Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(kind["wind"][0], kind["wind"][1])
	out.grip = kind["grip"]
	out.pace = kind["pace"]
	out.soft = kind["soft"]
	out.drain = kind["drain"]
	# Northern lights need a dark, open sky, and even then they are a gift.
	out.aurora = p_time == &"night" and kind["murk"] < 0.5 and rng.randf() < 0.45
	out._phase = rng.randf() * TAU
	return out


## Strength of the gusts and the squall at a distance along the trail, 0.35 to 1.
## It depends on the place, not the clock, so every run meets the same weather.
func gust(s: float) -> float:
	var a := sin(s * TAU / GUST_SPAN + _phase)
	var b := sin(s * TAU / (GUST_SPAN * 2.7) + _phase * 1.7)
	return clampf(0.675 + 0.22 * a + 0.2 * b, 0.35, 1.0)


func wind_at(s: float) -> Vector2:
	return wind * gust(s)


func kind() -> Dictionary:
	return Weather.KINDS[weather]


func hard_to_see() -> bool:
	return kind()["fog"] > 0.012 or time == &"night"
