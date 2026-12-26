class_name TeamRoles
extends RefCounted
## The places in a team, what each place asks of a dog, and what a whole team
## adds up to. The race and the kennel screens use the same numbers.

const SIZES := [4, 6, 8, 10]
const TABLE := {
	&"lead": {"name": "Lead", "note": "Finds the trail and answers calls",
		"needs": {&"focus": 0.35, &"experience": 0.3, &"agility": 0.2, &"bond": 0.15}},
	&"swing": {"name": "Swing", "note": "Bends the team into turns",
		"needs": {&"agility": 0.5, &"speed": 0.25, &"focus": 0.25}},
	&"team": {"name": "Team", "note": "Pulls, and keeps pulling",
		"needs": {&"strength": 0.45, &"endurance": 0.35, &"speed": 0.2}},
	&"wheel": {"name": "Wheel", "note": "Moves the sled and keeps it upright",
		"needs": {&"strength": 0.6, &"endurance": 0.2, &"agility": 0.2}},
}
## How much of a dog's strength reaches the sled from each place.
const PULL := {&"lead": 0.7, &"swing": 0.9, &"team": 1.25, &"wheel": 1.2}
## Bigger teams are faster, so they race against a shorter par.
const PAR := {4: 1.0, 6: 0.98, 8: 0.96, 10: 0.95}
## What each rating is worth to an all-round team.
const WORTH := {&"pace": 0.36, &"pull": 0.18, &"stamina": 0.24, &"handling": 0.07, &"stability": 0.05, &"command": 0.1}
const RATINGS := {
	&"pace": "Pace", &"pull": "Pull", &"stamina": "Stamina",
	&"handling": "Handling", &"stability": "Stability", &"command": "Command",
}


## The role of a slot. Slots count in pairs from the front.
static func role(slot: int, size: int) -> StringName:
	var row := slot / 2
	if row == 0:
		return &"lead"
	if row == size / 2 - 1:
		return &"wheel"
	return &"swing" if row == 1 else &"team"


## How well a dog suits a role, 0 to 100.
static func fit(dog: DogProfile, role_id: StringName) -> float:
	var out := 0.0
	var needs: Dictionary = TABLE[role_id]["needs"]
	for key: StringName in needs:
		out += dog.stat(key) * needs[key]
	return out


## Rates a team from 0 to 100 on each part of racing. 50 is average.
static func rate(dogs: Array[DogProfile]) -> Dictionary:
	var size := dogs.size()
	var speed := 0.0
	var slowest := 100.0
	var pull := 0.0
	var share := 0.0
	var stamina := 0.0
	var weakest := 100.0
	var bond := 0.0
	var fits := {&"lead": [], &"swing": [], &"wheel": []}
	for i in size:
		var dog := dogs[i]
		var place := role(i, size)
		speed += dog.stat(&"speed") / size
		slowest = minf(slowest, dog.stat(&"speed"))
		pull += dog.stat(&"strength") * PULL[place]
		share += PULL[place]
		var lasting := dog.stat(&"endurance") * 0.65 + dog.stat(&"recovery") * 0.35
		stamina += lasting / size
		weakest = minf(weakest, lasting)
		bond += dog.bond / size
		if fits.has(place):
			fits[place].append(fit(dog, place))
	var lead := _mean(fits[&"lead"])
	# A team of four has no swing dogs, so the leaders do that job too.
	var bend := _mean(fits[&"swing"]) * 0.6 + lead * 0.4 if size > 4 else (fit(dogs[0], &"swing") + fit(dogs[1], &"swing")) * 0.5
	return {
		&"pace": speed * 0.7 + slowest * 0.3,
		&"pull": pull / share,
		# One dog that fades slows them all.
		&"stamina": stamina * 0.65 + weakest * 0.35,
		&"handling": bend,
		&"stability": _mean(fits[&"wheel"]),
		&"command": lead * 0.7 + bond * 0.3,
	}


## One number for a whole team. Tired dogs count for less.
static func overall(dogs: Array[DogProfile]) -> float:
	var ratings := rate(dogs)
	var out := 0.0
	for key: StringName in WORTH:
		out += ratings[key] * WORTH[key]
	var rest := 0.0
	for dog in dogs:
		rest += dog.start_stamina() / dogs.size()
	return out * lerpf(rest, 1.0, 0.6)


## Fills a team of `size` from `dogs`. It starts with the best fit for each place,
## then trades dogs for as long as a trade helps.
static func best_team(dogs: Array[DogProfile], size: int) -> Array[DogProfile]:
	var left := dogs.duplicate()
	var out: Array[DogProfile] = []
	out.resize(size)
	for wanted: StringName in [&"lead", &"wheel", &"swing", &"team"]:
		for slot in size:
			if role(slot, size) != wanted:
				continue
			var best: DogProfile = left[0]
			for dog: DogProfile in left:
				if fit(dog, wanted) * dog.start_stamina() > fit(best, wanted) * best.start_stamina():
					best = dog
			out[slot] = best
			left.erase(best)
	var score := overall(out)
	var better := true
	while better:
		better = false
		for slot in size:
			for i in size + left.size():
				if i == slot:
					continue
				var held := out[slot]
				var from: Array = out if i < size else left
				var at := i if i < size else i - size
				out[slot] = from[at]
				from[at] = held
				var now := overall(out)
				if now > score + 0.001:
					score = now
					better = true
				else:
					from[at] = out[slot]
					out[slot] = held
	return out


static func _mean(values: Array) -> float:
	var total := 0.0
	for each: float in values:
		total += each
	return total / maxi(values.size(), 1)
