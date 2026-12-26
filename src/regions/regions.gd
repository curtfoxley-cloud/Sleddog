class_name Regions
extends RefCounted
## The places to race. Each region sets which trail segments appear, how the land
## is shaped, what grows there, and which weather is common.

const DEFAULT := &"interior"

## segments: weight for each kind in CourseGenerator.KINDS. Missing kinds never appear.
## length: race length range, m. width: trail width multiplier. steep: grade multiplier.
## hills: height of the bumps beside the trail, m. walls: height of the valley sides, m.
## trees: density added to the groves. mix: share of each tree kind. tall: tree size.
## peaks: height of the horizon ridges as a multiple. haze: colour of the far ridges.
## open: how much wind reaches forest trail, 0 to 1.
## cold: temperature range on a clear day, degrees Celsius. weather: weights.
const TABLE := {
	&"interior": {
		"name": "Interior Alaska", "short": "Alaska",
		"about": "Dense spruce, frozen rivers, and rolling hills.",
		"length": [2100, 2700], "width": 1.0, "steep": 1.0,
		"segments": {
			&"straight": 1.2, &"sweeper": 2.2, &"bend": 1.8, &"hairpin": 0.8, &"esses": 1.3, &"climb": 0.9,
			&"descent": 1.4, &"rollers": 1.1, &"narrows": 1.0, &"creek": 0.7, &"river": 1.5, &"ford": 1.1,
			&"fork": 1.2, &"bridge": 0.7, &"lake": 0.5,
		},
		"hills": 4.2, "walls": 9.0, "trees": 0.68, "mix": {&"spruce": 1.0}, "tall": 1.0,
		"peaks": 0.9, "haze": Color("a3b8d6"), "open": 0.15, "cold": [-34, -14],
		"weather": {&"clear": 3.0, &"light_snow": 2.0, &"heavy_snow": 2.0, &"blizzard": 0.6, &"fog": 0.6, &"wind": 1.0, &"extreme_cold": 1.6},
	},
	&"yukon": {
		"name": "Yukon Territory", "short": "Yukon",
		"about": "Mountain passes, long climbs, and lonely settlements.",
		"length": [2500, 3200], "width": 0.96, "steep": 1.15,
		"segments": {
			&"straight": 0.8, &"sweeper": 1.8, &"bend": 1.6, &"hairpin": 0.8, &"esses": 1.0, &"climb": 1.2,
			&"descent": 1.6, &"narrows": 0.7, &"pass": 2.0, &"switchbacks": 1.8, &"river": 1.0, &"ford": 0.6,
			&"fork": 0.7, &"bridge": 1.2, &"settlement": 0.9, &"rocky": 1.2,
		},
		"hills": 6.0, "walls": 36.0, "trees": 0.5, "mix": {&"spruce": 1.0}, "tall": 0.9,
		"peaks": 1.55, "haze": Color("9db1d2"), "open": 0.3, "cold": [-36, -16],
		"weather": {&"clear": 2.5, &"light_snow": 2.0, &"heavy_snow": 1.6, &"blizzard": 1.4, &"fog": 0.6, &"wind": 1.4, &"extreme_cold": 1.8},
	},
	&"minnesota": {
		"name": "Northern Minnesota", "short": "Minnesota",
		"about": "Pine woods, logging roads, and lake after lake.",
		"length": [2000, 2600], "width": 1.0, "steep": 0.7,
		"segments": {
			&"straight": 0.7, &"sweeper": 2.0, &"bend": 1.8, &"hairpin": 0.6, &"esses": 1.8, &"climb": 0.5,
			&"descent": 0.6, &"rollers": 1.6, &"narrows": 1.8, &"creek": 0.8, &"lake": 3.0, &"road": 1.8,
			&"bridge": 0.5, &"settlement": 0.6, &"fork": 0.4,
		},
		"hills": 2.8, "walls": 4.0, "trees": 0.72, "mix": {&"pine": 0.62, &"birch": 0.2, &"spruce": 0.18}, "tall": 1.05,
		"peaks": 0.2, "haze": Color("7f98b4"), "open": 0.12, "cold": [-24, -5],
		"weather": {&"clear": 3.0, &"light_snow": 2.4, &"heavy_snow": 1.6, &"blizzard": 0.6, &"fog": 1.2, &"freezing_rain": 1.4, &"wind": 0.9, &"extreme_cold": 0.6},
	},
	&"nwt": {
		"name": "Northwest Territories", "short": "N.W.T.",
		"about": "Open tundra and huge lakes. The wind never stops.",
		"length": [2700, 3500], "width": 1.25, "steep": 0.55,
		"segments": {
			&"straight": 1.0, &"sweeper": 1.4, &"tundra": 3.2, &"drifted": 1.6, &"lake": 2.6, &"rollers": 1.0,
			&"rocky": 0.9, &"bend": 0.8, &"climb": 0.5, &"descent": 0.6, &"river": 0.6, &"esses": 0.4,
		},
		"hills": 1.7, "walls": 0.0, "trees": -0.28, "mix": {&"scrub": 1.0}, "tall": 0.85,
		"peaks": 0.12, "haze": Color("a9bcd6"), "open": 1.0, "cold": [-40, -22],
		"weather": {&"clear": 2.4, &"light_snow": 1.0, &"heavy_snow": 0.8, &"blizzard": 1.8, &"fog": 0.8, &"wind": 2.8, &"extreme_cold": 2.2},
	},
	&"coast": {
		"name": "Coastal Alaska", "short": "Coast",
		"about": "Narrow trail between big mountains and the open sea.",
		"length": [2000, 2600], "width": 0.93, "steep": 1.25,
		"segments": {
			&"straight": 0.6, &"sweeper": 2.0, &"bend": 2.0, &"hairpin": 1.0, &"esses": 1.4, &"climb": 1.8,
			&"descent": 1.8, &"narrows": 1.4, &"switchbacks": 0.9, &"bridge": 1.6, &"drifted": 1.0, &"rocky": 1.4,
			&"lake": 0.7, &"settlement": 0.6,
		},
		"hills": 4.6, "walls": 28.0, "trees": 0.6, "mix": {&"spruce": 1.0}, "tall": 1.3, "sea": true,
		"peaks": 1.75, "haze": Color("93abc9"), "open": 0.35, "cold": [-16, -2],
		"weather": {&"clear": 2.2, &"light_snow": 1.6, &"heavy_snow": 2.6, &"blizzard": 1.0, &"fog": 2.0, &"freezing_rain": 1.8, &"wind": 1.6},
	},
}


static func rule(region: StringName) -> Dictionary:
	return TABLE[region]


## Picks a key from a table of weights.
static func pick(rng: RandomNumberGenerator, weights: Dictionary) -> StringName:
	var total := 0.0
	for key: StringName in weights:
		total += weights[key]
	var roll := rng.randf() * total
	for key: StringName in weights:
		roll -= weights[key]
		if roll <= 0.0:
			return key
	return weights.keys()[-1]
