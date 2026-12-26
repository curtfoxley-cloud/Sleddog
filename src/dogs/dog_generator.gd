class_name DogGenerator
extends RefCounted
## Makes dogs from a seed. The same seed always gives the same dog.

const NAMES := [
	"Aspen", "Atlas", "Aurora", "Bandit", "Birch", "Biscuit", "Blaze", "Bolt", "Boone", "Bramble", "Briar", "Cedar",
	"Chinook", "Cinder", "Clover", "Cricket", "Dakota", "Dash", "Delta", "Dusk", "Echo", "Ember", "Fable", "Fern",
	"Finch", "Flint", "Fox", "Frost", "Ginger", "Granite", "Hazel", "Heron", "Huck", "Indigo", "Ivy", "Jasper",
	"Kestrel", "Kit", "Lark", "Loki", "Lupine", "Magpie", "Maple", "Marten", "Maverick", "Mica", "Minnow", "Moss",
	"Nettle", "Nova", "Oakley", "Onyx", "Otter", "Pepper", "Pilot", "Piper", "Poppy", "Quill", "Raven", "Ridge",
	"River", "Rowan", "Rusty", "Sable", "Scout", "Shadow", "Sitka", "Skipper", "Slate", "Sorrel", "Sparrow", "Storm",
	"Tamarack", "Tansy", "Tango", "Teak", "Thistle", "Timber", "Toklat", "Tundra", "Willow", "Yarrow", "Yukon", "Zephyr",
]
const PASTS := [
	"Raised on a trapline cabin.", "Born in a mail runner's kennel.", "Came from a sprint kennel down the river.",
	"Grew up hauling firewood.", "Found on the ice road one spring.", "Traded for a cord of birch.",
	"The runt of a big litter.", "Raised beside a school on the lake.", "Ran freight to a remote lodge.",
	"Bred by a retired racer.", "Learned the trail from an old leader.", "Followed a team home and stayed.",
	"Slept in the cabin as a pup.", "Pulled water barrels before racing.",
]
## The four dogs that begin every kennel. They average 50, so the first race
## drives like the standard sled.
const FOUNDERS := [
	{"name": "Denali", "look": "denali", "breed": &"alaskan_husky", "age": 5, "temperament": 45, "bond": 48, "experience": 60,
		"traits": [&"steady"], "stats": [49, 52, 51, 48, 52, 50, 60], "past": "Your first leader. Knows the way home."},
	{"name": "Juniper", "look": "juniper", "breed": &"siberian_husky", "age": 2, "temperament": 80, "bond": 44, "experience": 34,
		"traits": [&"eager", &"curious"], "stats": [44, 47, 58, 54, 56, 47, 42], "past": "Pulled a fence post out to come along."},
	{"name": "Koda", "look": "koda", "breed": &"malamute", "age": 6, "temperament": 22, "bond": 52, "experience": 56,
		"traits": [&"gentle", &"stubborn"], "stats": [62, 55, 43, 46, 44, 58, 52], "past": "A life of hauling firewood. Would do it again."},
	{"name": "Wren", "look": "wren", "breed": &"mixed", "age": 3, "temperament": 62, "bond": 42, "experience": 42,
		"traits": [&"vocal"], "stats": [50, 48, 50, 52, 50, 45, 48], "past": "Sings before every run."},
]


static func founders() -> Array[DogProfile]:
	var out: Array[DogProfile] = []
	for entry: Dictionary in FOUNDERS:
		var dog := DogProfile.new()
		dog.dog_name = entry["name"]
		dog.breed = entry["breed"]
		dog.background = entry["past"]
		dog.age = entry["age"]
		dog.look = load("res://data/dogs/%s.tres" % entry["look"])
		dog.temperament = entry["temperament"]
		dog.bond = entry["bond"]
		dog.experience = entry["experience"]
		dog.traits.assign(entry["traits"])
		var room := _headroom(dog.age)
		for i in DogProfile.STATS.size():
			var key := DogProfile.STATS[i]
			dog.stats[key] = float(entry["stats"][i])
			dog.potential[key] = minf(dog.stats[key] + room + 6.0, 96.0)
		out.append(dog)
	return out


## `taken` holds names that are already in the kennel.
static func generate(dog_seed: int, taken: Array[String] = []) -> DogProfile:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([dog_seed, "dog"])
	var dog := DogProfile.new()
	dog.breed = _pick_breed(rng)
	var breed: Dictionary = DogBreeds.TABLE[dog.breed]
	var free := NAMES.filter(func(each: String) -> bool: return each not in taken)
	dog.dog_name = free[rng.randi() % free.size()] if free else "Dog %d" % (taken.size() + 1)
	dog.background = PASTS[rng.randi() % PASTS.size()]
	dog.age = clampi(roundi(rng.randfn(4.0, 2.0)), 1, 9)
	var young := dog.age <= 2
	var veteran := dog.age >= 7
	for key in DogProfile.STATS:
		var level := rng.randfn(49.0, 8.0) + float(breed["stats"].get(String(key), 0))
		if young:
			level -= 5.0
		elif veteran:
			level += {&"speed": -9.0, &"recovery": -5.0, &"focus": 8.0, &"agility": 2.0}.get(key, 0.0)
		dog.stats[key] = clampf(level, 18.0, 82.0)
		dog.potential[key] = clampf(dog.stats[key] + _headroom(dog.age) * rng.randf_range(0.6, 1.4), dog.stats[key], 97.0)
	dog.temperament = clampf(rng.randfn(50.0, 24.0), 2.0, 98.0)
	dog.experience = clampf(8.0 + dog.age * 9.0 + rng.randfn(0.0, 6.0), 4.0, 92.0)
	dog.bond = rng.randf_range(18.0, 34.0)
	_pick_traits(dog, rng)
	dog.look = _make_look(breed, rng)
	return dog


static func _headroom(age: int) -> float:
	return 30.0 if age <= 2 else (7.0 if age >= 7 else 24.0 - age * 2.0)


static func _pick_breed(rng: RandomNumberGenerator) -> StringName:
	var total := 0.0
	for key: StringName in DogBreeds.TABLE:
		total += DogBreeds.TABLE[key]["weight"]
	var roll := rng.randf() * total
	for key: StringName in DogBreeds.TABLE:
		roll -= DogBreeds.TABLE[key]["weight"]
		if roll <= 0.0:
			return key
	return &"mixed"


static func _pick_traits(dog: DogProfile, rng: RandomNumberGenerator) -> void:
	var count := 1 + int(rng.randf() < 0.6) + int(rng.randf() < 0.25)
	var all := DogTraits.TABLE.keys()
	while dog.traits.size() < count:
		var pick: StringName = all[rng.randi() % all.size()]
		if pick in dog.traits or dog.traits.any(func(each: StringName) -> bool: return DogTraits.clash(each, pick)):
			continue
		dog.traits.append(pick)


static func _make_look(breed: Dictionary, rng: RandomNumberGenerator) -> DogLook:
	var look := DogLook.new()
	var coat: Array = breed["coats"][rng.randi() % breed["coats"].size()]
	var warmth := rng.randf_range(-0.05, 0.05)
	look.back = _shift(Color(coat[0]), warmth, rng.randf_range(-0.05, 0.07))
	look.side = _shift(Color(coat[1]), warmth, rng.randf_range(-0.05, 0.05))
	look.belly = Color(coat[2])
	look.mask = look.belly.lerp(Color("fbf9f5"), 0.4)
	look.pattern = breed["patterns"][rng.randi() % breed["patterns"].size()]
	look.face = ["husky", "husky", "open", "blaze", "dark"][rng.randi() % 5]
	look.patch_seed = rng.randi() % 10000
	look.eyes = Color(DogBreeds.EYES[rng.randi() % DogBreeds.EYES.size()])
	if rng.randf() < 0.14:
		look.eyes = Color(DogBreeds.EYES[0])
		look.other_eye = Color(DogBreeds.EYES[3])
	look.tipped_ears = rng.randf() < (0.4 if breed["name"] == "Mixed Sled Dog" else 0.08)
	look.size = _in(breed["size"], rng)
	look.build = _in(breed["build"], rng)
	look.fur = _in(breed["fur"], rng)
	look.ear_size = _in(breed["ears"], rng)
	look.tail_curl = _in(breed["curl"], rng)
	look.tail_tip = 1.0 if rng.randf() < 0.6 else 0.0
	look.socks = rng.randf()
	look.stride = rng.randf_range(0.93, 1.07)
	return look


static func _in(span: Array, rng: RandomNumberGenerator) -> float:
	return rng.randf_range(span[0], span[1])


static func _shift(color: Color, warmth: float, light: float) -> Color:
	return Color(clampf(color.r + warmth + light, 0, 1), clampf(color.g + light, 0, 1), clampf(color.b - warmth + light, 0, 1))
