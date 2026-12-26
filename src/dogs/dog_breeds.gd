class_name DogBreeds
extends RefCounted
## What each type of dog tends to be good at, and what it tends to look like.
##
## `stats` shifts the generated average. `size`, `build`, and `fur` are ranges for
## DogLook. A coat is [back, side, belly].

const TABLE := {
	&"alaskan_husky": {
		"name": "Alaskan Husky", "weight": 3.0,
		"stats": {"speed": 7, "endurance": 4, "recovery": 3, "cold": -5, "strength": -3},
		"size": [0.96, 1.04], "build": [0.88, 0.98], "fur": [0.9, 1.0], "ears": [0.95, 1.2], "curl": [0.05, 0.6],
		"coats": [["2f3440", "6f747d", "f0ece4"], ["5b4632", "9c7a55", "efe2cc"], ["1d1f24", "33363d", "8d8a86"], ["8d8f94", "b7b8bb", "f4f2ee"], ["a77a48", "cda574", "f5ead8"]],
		"patterns": [&"saddle", &"sable", &"solid", &"patches"],
	},
	&"siberian_husky": {
		"name": "Siberian Husky", "weight": 2.4,
		"stats": {"speed": 4, "agility": 5, "recovery": 3, "focus": -3, "strength": -4},
		"size": [0.92, 1.0], "build": [0.94, 1.02], "fur": [1.0, 1.08], "ears": [0.9, 1.05], "curl": [0.55, 0.9],
		"coats": [["23262d", "7c8088", "f7f5f1"], ["8a4a26", "bd7a4a", "f8f0e4"], ["6d7480", "a3a9b2", "f7f6f3"], ["e4e0d8", "f1eee8", "fbfaf7"]],
		"patterns": [&"saddle", &"saddle", &"blanket"],
	},
	&"malamute": {
		"name": "Alaskan Malamute", "weight": 1.4,
		"stats": {"strength": 13, "endurance": 4, "cold": 8, "speed": -10, "agility": -5},
		"size": [1.07, 1.15], "build": [1.05, 1.15], "fur": [1.08, 1.18], "ears": [0.8, 0.95], "curl": [0.8, 1.0],
		"coats": [["2b2e35", "70747c", "f2efe9"], ["6a4b34", "a58260", "f1e6d6"], ["4b5563", "8c97a5", "f3f2ef"]],
		"patterns": [&"saddle", &"blanket"],
	},
	&"canadian_inuit": {
		"name": "Canadian Inuit Dog", "weight": 1.2,
		"stats": {"strength": 7, "cold": 13, "endurance": 6, "speed": -6, "focus": -3},
		"size": [1.0, 1.08], "build": [1.02, 1.12], "fur": [1.06, 1.16], "ears": [0.8, 0.95], "curl": [0.7, 1.0],
		"coats": [["22242a", "f3f0ea", "f7f5f0"], ["8b5a35", "f2eadd", "f7f2e9"], ["777c84", "efeeea", "f7f6f3"], ["2a2b30", "4a4b50", "d9d5cd"]],
		"patterns": [&"patches", &"patches", &"solid"],
	},
	&"greenland": {
		"name": "Greenland Dog", "weight": 1.2,
		"stats": {"endurance": 9, "cold": 11, "strength": 5, "speed": -5, "agility": -2},
		"size": [1.0, 1.1], "build": [0.98, 1.08], "fur": [1.05, 1.14], "ears": [0.8, 0.98], "curl": [0.6, 0.95],
		"coats": [["e9e3d6", "f3efe6", "fbf9f4"], ["b48a56", "d8b98a", "f6ecda"], ["1f2025", "2d2f35", "6f6d6b"], ["9a9da3", "f1efea", "f8f6f2"]],
		"patterns": [&"solid", &"patches", &"sable"],
	},
	&"mixed": {
		"name": "Mixed Sled Dog", "weight": 2.0,
		"stats": {"agility": 4, "focus": 3, "recovery": 2, "cold": -6},
		"size": [0.9, 1.08], "build": [0.88, 1.06], "fur": [0.88, 1.06], "ears": [0.95, 1.3], "curl": [0.0, 0.8],
		"coats": [["191a1e", "26282e", "b9b2a8"], ["7a5233", "a8784f", "e9d6bb"], ["c69a62", "e0bf90", "f6ead6"], ["3b4a5a", "78899a", "e9ecee"], ["5a3a29", "f0e9de", "f7f2ea"]],
		"patterns": [&"solid", &"patches", &"sable", &"saddle", &"blanket"],
	},
}
const EYES := ["8fc6ee", "7fb7e6", "a9733c", "7a4e2a", "b08b4a", "5f3d22"]


static func title(id: StringName) -> String:
	return TABLE[id]["name"]
