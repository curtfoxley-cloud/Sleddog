class_name DogProfile
extends RefCounted
## One dog: who it is, what it can do, and what it has done.
##
## Every number runs from 0 to 100, and 50 is an average working dog. A team of
## average dogs drives exactly like data/standard_sled.tres.

const STATS: Array[StringName] = [&"strength", &"endurance", &"speed", &"recovery", &"agility", &"cold", &"focus"]
const STAT_NAMES := {
	&"strength": "Strength", &"endurance": "Endurance", &"speed": "Speed", &"recovery": "Recovery",
	&"agility": "Agility", &"cold": "Cold tolerance", &"focus": "Focus", &"experience": "Trail sense", &"bond": "Bond",
}
## Training focus. The weights say where growth goes.
const PATHS := {
	&"all_round": {"name": "All-round", "title": "Working dog", "stats": {&"strength": 1, &"endurance": 1, &"speed": 1, &"recovery": 1, &"agility": 1, &"cold": 1, &"focus": 1}},
	&"sprint": {"name": "Sprint", "title": "Sprint specialist", "stats": {&"speed": 3, &"strength": 1.5, &"agility": 1}},
	&"distance": {"name": "Distance", "title": "Distance specialist", "stats": {&"endurance": 3, &"recovery": 2, &"strength": 0.5}},
	&"trail": {"name": "Trail", "title": "Trail specialist", "stats": {&"agility": 2.5, &"focus": 2.5, &"recovery": 0.5}},
	&"cold": {"name": "Cold", "title": "Cold specialist", "stats": {&"cold": 3, &"endurance": 1.5, &"strength": 1}},
}
const SPECIALIST := 68.0
const HISTORY := 12

var id := 0
var dog_name := ""
var breed := &"mixed"
var background := ""
var age := 3
var look := DogLook.new()
var stats := {}
## The ceiling for each stat.
var potential := {}
## 0 is calm and 100 is fiery.
var temperament := 50.0
var traits: Array[StringName] = []
var bond := 30.0
## Trail sense. It only comes from time on the trail.
var experience := 30.0
## Rest, 0 to 1. A dog starts a race with less stamina when this is low.
var energy := 1.0
var path := &"all_round"
## What the dog has had today: pet, feed, play.
var cared: Array[StringName] = []

var runs := 0
var metres := 0.0
var par_beaten := 0
var trainings := 0
var role_runs := {}
## Milestones, newest last, each as [day, text].
var history: Array = []


func stat(key: StringName) -> float:
	match key:
		&"experience": return experience
		&"bond": return bond
	return stats.get(key, 50.0)


func breed_name() -> String:
	return DogBreeds.title(breed)


func temperament_name() -> String:
	return ["Calm", "Even", "Keen", "Fiery"][clampi(int(temperament / 25.0), 0, 3)]


func bond_name() -> String:
	return ["Wary", "Friendly", "Trusting", "Loyal", "Inseparable"][clampi(int(bond / 20.0), 0, 4)]


func stage_name() -> String:
	return "Yearling" if age <= 2 else ("Veteran" if age >= 7 else "Prime")


## The specialist title that the dog has earned, or an empty string.
func specialty() -> String:
	var best := ""
	var best_score := SPECIALIST
	for key: StringName in PATHS:
		if key == &"all_round":
			continue
		var score := path_score(key)
		if score >= best_score:
			best_score = score
			best = PATHS[key]["title"]
	return best


func path_score(key: StringName) -> float:
	var total := 0.0
	var weight := 0.0
	for each: StringName in PATHS[key]["stats"]:
		total += stat(each) * PATHS[key]["stats"][each]
		weight += PATHS[key]["stats"][each]
	return total / weight


func trait_factor(key: String) -> float:
	return DogTraits.factor(traits, key)


func start_stamina() -> float:
	return lerpf(0.6, 1.0, clampf(energy, 0.0, 1.0))


func remember(day: int, text: String) -> void:
	history.append([day, text])
	if history.size() > HISTORY:
		history = history.slice(-HISTORY)


## Adds growth along `weights`. Returns what each stat gained. Growth slows as a
## stat nears its ceiling.
func grow(amount: float, weights: Dictionary) -> Dictionary:
	var total := 0.0
	for key: StringName in weights:
		total += weights[key]
	var pace := amount * trait_factor("learn") * (1.35 if age <= 2 else (0.6 if age >= 7 else 1.0))
	var gains := {}
	for key: StringName in weights:
		var room := clampf((potential[key] - stats[key]) / 14.0, 0.0, 1.0)
		var gain := minf(pace * weights[key] / total * room, potential[key] - stats[key])
		if gain > 0.0:
			stats[key] += gain
			gains[key] = gain
	return gains


## Returns the gain. A strong bond grows more slowly.
func add_bond(amount: float) -> float:
	var before := bond
	bond = minf(bond + amount * trait_factor("bond") * (1.0 - bond / 130.0), 100.0)
	return bond - before


func to_dict() -> Dictionary:
	return {
		"id": id, "name": dog_name, "breed": breed, "background": background, "age": age, "look": look.to_dict(),
		"stats": _plain(stats), "potential": _plain(potential), "temperament": temperament, "traits": traits,
		"bond": bond, "experience": experience, "energy": energy, "path": path, "cared": cared, "runs": runs,
		"metres": metres, "par_beaten": par_beaten, "trainings": trainings, "role_runs": role_runs, "history": history,
	}


## Reads a saved dog. Missing or unknown values fall back to safe ones, so an old
## save still loads after the game changes.
static func from_dict(data: Dictionary) -> DogProfile:
	var out := DogProfile.new()
	out.id = int(data.get("id", 0))
	out.dog_name = str(data.get("name", "Dog"))
	out.breed = StringName(data.get("breed", "mixed"))
	if not DogBreeds.TABLE.has(out.breed):
		out.breed = &"mixed"
	out.background = str(data.get("background", ""))
	out.age = int(data.get("age", 3))
	out.look = DogLook.from_dict(_dict(data.get("look")))
	var stats := _dict(data.get("stats"))
	var potential := _dict(data.get("potential"))
	for key in STATS:
		out.stats[key] = clampf(float(stats.get(String(key), 50.0)), 0.0, 100.0)
		out.potential[key] = clampf(float(potential.get(String(key), 70.0)), out.stats[key], 100.0)
	out.temperament = clampf(float(data.get("temperament", 50.0)), 0.0, 100.0)
	for each: Variant in _list(data.get("traits")):
		if DogTraits.TABLE.has(StringName(str(each))):
			out.traits.append(StringName(str(each)))
	out.bond = clampf(float(data.get("bond", 30.0)), 0.0, 100.0)
	out.experience = clampf(float(data.get("experience", 30.0)), 0.0, 100.0)
	out.energy = clampf(float(data.get("energy", 1.0)), 0.0, 1.0)
	out.path = StringName(data.get("path", "all_round"))
	if not PATHS.has(out.path):
		out.path = &"all_round"
	for each: Variant in _list(data.get("cared")):
		out.cared.append(StringName(str(each)))
	out.runs = int(data.get("runs", 0))
	out.metres = float(data.get("metres", 0.0))
	out.par_beaten = int(data.get("par_beaten", 0))
	out.trainings = int(data.get("trainings", 0))
	var roles := _dict(data.get("role_runs"))
	for role: Variant in roles:
		out.role_runs[StringName(str(role))] = int(roles[role])
	for entry: Variant in _list(data.get("history")):
		if entry is Array and entry.size() == 2:
			out.history.append([int(entry[0]), str(entry[1])])
	return out


static func _plain(values: Dictionary) -> Dictionary:
	var out := {}
	for key: StringName in values:
		out[String(key)] = snappedf(values[key], 0.001)
	return out


static func _dict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


static func _list(value: Variant) -> Array:
	return value if value is Array else []
