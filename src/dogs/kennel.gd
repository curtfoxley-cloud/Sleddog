class_name Kennel
extends RefCounted
## The player's dogs, the team, and the days that pass. This is the rules half.
## KennelStore keeps one of these on disk.

const VERSION := 1
const START_DOGS := 12
const NEWS := 6
const CARE := {
	&"pet": {"bond": 1.2, "line": "%s leans into your hand."},
	&"feed": {"bond": 0.7, "energy": 0.08, "line": "%s cleans the bowl and checks yours."},
	&"play": {"bond": 1.6, "energy": -0.03, "line": "%s bows, spins, and wants another round."},
}
const RACE_LENGTH := 2100.0

var day := 1
var dogs: Array[DogProfile] = []
## Dog ids by slot, front pair first.
var lineup: Array[int] = []
## What happened lately, newest first.
var news: Array[String] = []

var _next_id := 1
var _rng := RandomNumberGenerator.new()


static func create(kennel_seed: int) -> Kennel:
	var out := Kennel.new()
	out._rng.seed = kennel_seed
	for dog in DogGenerator.founders():
		out.add(dog)
	while out.dogs.size() < START_DOGS:
		var taken: Array[String] = []
		for dog in out.dogs:
			taken.append(dog.dog_name)
		out.add(DogGenerator.generate(out._rng.randi(), taken))
	for i in 4:
		out.lineup.append(out.dogs[i].id)
	out.tell("Denali, Juniper, Koda and Wren are in harness. Eight more dogs want a turn.")
	return out


func add(dog: DogProfile) -> void:
	dog.id = _next_id
	_next_id += 1
	dogs.append(dog)


func find(id: int) -> DogProfile:
	for dog in dogs:
		if dog.id == id:
			return dog
	return null


func tell(text: String) -> void:
	news.push_front(text)
	if news.size() > NEWS:
		news.resize(NEWS)


# --- Team -------------------------------------------------------------------

func team() -> Array[DogProfile]:
	var out: Array[DogProfile] = []
	for id in lineup:
		out.append(find(id))
	return out


func slot_of(dog: DogProfile) -> int:
	return lineup.find(dog.id)


func role_of(dog: DogProfile) -> StringName:
	var slot := slot_of(dog)
	return TeamRoles.role(slot, lineup.size()) if slot >= 0 else &""


## Sizes that this kennel has enough dogs for.
func sizes() -> Array:
	return TeamRoles.SIZES.filter(func(size: int) -> bool: return size <= dogs.size())


## Puts a dog in a slot. A dog that is already in the team trades places.
func assign(slot: int, dog: DogProfile) -> void:
	var from := slot_of(dog)
	if from >= 0:
		lineup[from] = lineup[slot]
	lineup[slot] = dog.id


## Grows or shrinks the team. Leaders and wheel dogs keep their jobs, so pairs
## come and go in the middle.
func resize_team(size: int) -> void:
	if size not in sizes():
		return
	while lineup.size() > size:
		var at := lineup.size() - 4
		lineup.remove_at(at + 1)
		lineup.remove_at(at)
	while lineup.size() < size:
		var spare := dogs.filter(func(dog: DogProfile) -> bool: return slot_of(dog) < 0)
		var place := &"swing" if lineup.size() == 4 else &"team"
		spare.sort_custom(func(a: DogProfile, b: DogProfile) -> bool: return TeamRoles.fit(a, place) * a.start_stamina() > TeamRoles.fit(b, place) * b.start_stamina())
		var at := lineup.size() - 2
		lineup.insert(at, spare[1].id)
		lineup.insert(at, spare[0].id)


func pick_best() -> void:
	var size := lineup.size()
	lineup.clear()
	for dog in TeamRoles.best_team(dogs, size):
		lineup.append(dog.id)


# --- Days -------------------------------------------------------------------

## Pet, feed, or play. Each works once a day for each dog. Returns what to say,
## or an empty string if the dog has already had it.
func care(dog: DogProfile, kind: StringName) -> String:
	if kind in dog.cared:
		return ""
	dog.cared.append(kind)
	var rule: Dictionary = CARE[kind]
	var before := dog.bond_name()
	dog.add_bond(rule["bond"] * (dog.trait_factor("play") if kind == &"play" else 1.0))
	dog.energy = clampf(dog.energy + rule.get("energy", 0.0), 0.2, 1.0)
	_note_bond(dog, before)
	return rule["line"] % dog.dog_name


func rest_day() -> void:
	for dog in dogs:
		_rest(dog, 0.45)
		dog.add_bond(0.4)
	_end_day()


## Every dog with some energy works on its own training focus.
func training_day() -> void:
	var worked := 0
	for dog in dogs:
		if dog.energy < 0.35:
			_rest(dog, 0.3)
			continue
		worked += 1
		dog.trainings += 1
		var before := _marks(dog)
		dog.grow(1.6, DogProfile.PATHS[dog.path]["stats"])
		dog.add_bond(0.8)
		dog.energy -= 0.12
		_note_marks(dog, before)
	tell("%d dogs trained today." % worked)
	_end_day()


## Applies one race to every dog. `race` holds seed, time, par, previous_best,
## metres, temperature, and spills. Returns what each racing dog gained, as
## [{dog, gains, bond, experience}], in slot order.
func finish_race(race: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var size := lineup.size()
	var long: float = race["metres"] / RACE_LENGTH
	var good: bool = race["time"] <= race["par"]
	var racing := team()
	for slot in size:
		var dog := racing[slot]
		var role := TeamRoles.role(slot, size)
		var before := _marks(dog)
		var weights := {}
		for key: StringName in DogProfile.STATS:
			weights[key] = 0.12
		var needs: Dictionary = TeamRoles.TABLE[role]["needs"]
		for key: StringName in needs:
			if key in DogProfile.STATS:
				weights[key] += needs[key]
		var path: Dictionary = DogProfile.PATHS[dog.path]["stats"]
		var total := 0.0
		for key: StringName in path:
			total += path[key]
		for key: StringName in path:
			weights[key] += path[key] / total
		if race["temperature"] <= -25.0:
			weights[&"cold"] += 0.4
		var gains := dog.grow(2.6 * long * (1.25 if good else 1.0), weights)
		var learned := 1.8 * long * dog.trait_factor("learn") * (1.0 - dog.experience / 110.0)
		dog.experience = minf(dog.experience + learned, 100.0)
		var bond := dog.add_bond(1.8 + (1.0 if good else 0.0))
		dog.energy = clampf(dog.energy - 0.16 * long / TeamDrive.factor(dog.stat(&"endurance"), 0.4), 0.2, 1.0)
		dog.runs += 1
		dog.metres += race["metres"]
		dog.role_runs[role] = int(dog.role_runs.get(role, 0)) + 1
		if dog.runs == 1:
			dog.remember(day, "First race, at %s" % TeamRoles.TABLE[role]["name"].to_lower())
		elif role == &"lead" and dog.role_runs[role] == 1:
			dog.remember(day, "First race in lead")
		elif dog.runs in [10, 25, 50, 100, 200]:
			dog.remember(day, "%d races" % dog.runs)
		if good:
			dog.par_beaten += 1
			if dog.par_beaten == 1:
				dog.remember(day, "First time under par")
		_note_marks(dog, before)
		out.append({"dog": dog, "gains": gains, "bond": bond, "experience": learned})
	for dog in dogs:
		if slot_of(dog) < 0:
			_rest(dog, 0.3)
	_end_day()
	return out


func _rest(dog: DogProfile, amount: float) -> void:
	dog.energy = minf(dog.energy + amount * dog.trait_factor("rest"), 1.0)


func _end_day() -> void:
	day += 1
	for dog in dogs:
		dog.cared.clear()
	if _rng.randf() < 0.45:
		_small_story()


## One line about a dog's day, chosen by its personality.
func _small_story() -> void:
	const STORIES := {
		&"mischievous": ["%s stole a mitten and buried it.", "%s opened the feed shed. Again.", "%s unclipped a neighbour's line."],
		&"vocal": ["%s sang at the moon until midnight.", "%s started a howl. Everyone joined in."],
		&"curious": ["%s watched a raven all morning.", "%s followed fox tracks to the fence and back."],
		&"gentle": ["%s let the youngest dog sleep in the straw.", "%s waited by the door for you."],
		&"eager": ["%s was in harness before you were.", "%s barked at the sled until you moved it."],
		&"stubborn": ["%s would not leave the good snowbank.", "%s sat down in the gateway and stayed there."],
		&"independent": ["%s slept on the roof of the dog house.", "%s dug a private snow cave."],
		&"competitive": ["%s raced a raven along the fence.", "%s had to be first at the bowl."],
		&"resilient": ["%s shook off the snow and looked for work."],
		&"steady": ["%s watched the storm go by."],
	}
	var dog := dogs[_rng.randi() % dogs.size()]
	var pick := dog.traits[_rng.randi() % dog.traits.size()] if dog.traits else &"steady"
	tell(STORIES[pick][_rng.randi() % STORIES[pick].size()] % dog.dog_name)


func _marks(dog: DogProfile) -> Array[String]:
	return [dog.bond_name(), dog.specialty()]


func _note_marks(dog: DogProfile, before: Array[String]) -> void:
	_note_bond(dog, before[0])
	var title := dog.specialty()
	if title != "" and title != before[1]:
		dog.remember(day, "Became a %s" % title.to_lower())
		tell("%s is now a %s." % [dog.dog_name, title.to_lower()])


func _note_bond(dog: DogProfile, before: String) -> void:
	if dog.bond_name() != before:
		dog.remember(day, "Bond: %s" % dog.bond_name().to_lower())
		tell("%s: your bond is now %s." % [dog.dog_name, dog.bond_name().to_lower()])


# --- Saving -----------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"version": VERSION, "day": day, "next_id": _next_id, "lineup": lineup, "news": news,
		"dogs": dogs.map(func(dog: DogProfile) -> Dictionary: return dog.to_dict()),
	}


## Returns null if the data cannot be a kennel.
static func from_dict(data: Dictionary) -> Kennel:
	if not data.get("dogs") is Array or not data.get("lineup") is Array or int(data.get("version", 0)) > VERSION:
		return null
	var out := Kennel.new()
	out._rng.randomize()
	out.day = int(data.get("day", 1))
	for entry: Variant in data["dogs"]:
		if entry is Dictionary:
			var dog := DogProfile.from_dict(entry)
			if out.find(dog.id) == null:
				out.dogs.append(dog)
				out._next_id = maxi(out._next_id, dog.id + 1)
	if out.dogs.size() < 4:
		return null
	for id: Variant in data["lineup"]:
		if out.find(int(id)) and int(id) not in out.lineup:
			out.lineup.append(int(id))
	if out.lineup.size() not in out.sizes():
		out.lineup.assign(out.dogs.slice(0, 4).map(func(dog: DogProfile) -> int: return dog.id))
	for line: Variant in data.get("news", []):
		out.news.append(str(line))
	return out
