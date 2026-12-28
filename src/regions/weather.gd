class_name Weather
extends RefCounted
## The kinds of weather and the times of day, as numbers.

## grip: multiplies runner grip. pace: multiplies team pace. soft: fresh snow on the
## trail, 0 to 1. drain: multiplies stamina spent. wind: speed range, m/s.
## chill: change in temperature, degrees. fog: density. murk: how much cloud hides the
## sky, 0 to 1. flakes: falling snow, 0 to 1. rain: true for freezing rain.
const KINDS := {
	&"clear": {"name": "Clear", "note": "Firm trail. You can see for miles.",
		"grip": 1.0, "pace": 1.0, "soft": 0.0, "drain": 1.0, "wind": [0, 3], "chill": 0, "fog": 0.0030, "murk": 0.0, "flakes": 0.0},
	&"light_snow": {"name": "Light snow", "note": "A dusting on a firm trail.",
		"grip": 0.98, "pace": 0.99, "soft": 0.1, "drain": 1.0, "wind": [1, 4], "chill": 4, "fog": 0.0055, "murk": 0.55, "flakes": 0.35},
	&"heavy_snow": {"name": "Heavy snow", "note": "Fresh snow slows the sled and tires the dogs.",
		"grip": 0.94, "pace": 0.94, "soft": 0.45, "drain": 1.12, "wind": [1, 5], "chill": 6, "fog": 0.0125, "murk": 0.92, "flakes": 1.0},
	&"blizzard": {"name": "Blizzard", "note": "Strong wind and almost no view. Trust your leaders.",
		"grip": 0.92, "pace": 0.92, "soft": 0.5, "drain": 1.2, "wind": [11, 15], "chill": 0, "fog": 0.0330, "murk": 1.0, "flakes": 1.0},
	&"fog": {"name": "Fog", "note": "Turns come out of nowhere.",
		"grip": 1.0, "pace": 1.0, "soft": 0.0, "drain": 1.0, "wind": [0, 1], "chill": 7, "fog": 0.0250, "murk": 0.9, "flakes": 0.0},
	&"freezing_rain": {"name": "Freezing rain", "note": "A glaze of ice. Fast, with little grip.",
		"grip": 0.76, "pace": 1.04, "soft": 0.0, "drain": 1.05, "wind": [2, 6], "chill": 0, "fog": 0.0085, "murk": 0.95, "flakes": 0.0, "rain": true},
	&"wind": {"name": "Strong wind", "note": "Gusts push the sled on open ground.",
		"grip": 1.0, "pace": 1.0, "soft": 0.1, "drain": 1.05, "wind": [12, 17], "chill": -2, "fog": 0.0050, "murk": 0.25, "flakes": 0.0},
	&"extreme_cold": {"name": "Extreme cold", "note": "Dry snow drags like sand. Thick coats win.",
		"grip": 1.03, "pace": 0.965, "soft": 0.0, "drain": 1.1, "wind": [0, 2], "chill": -16, "fog": 0.0044, "murk": 0.0, "flakes": 0.06},
}

const TIMES := {
	&"morning": {"name": "Morning", "weight": 1.0},
	&"day": {"name": "Day", "weight": 1.0},
	&"evening": {"name": "Evening", "weight": 1.0},
	&"night": {"name": "Night", "weight": 0.9},
}
