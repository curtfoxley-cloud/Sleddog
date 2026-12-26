class_name DogTraits
extends RefCounted
## The personality traits. Each trait is a name, a line for the player, and a set
## of multipliers that the race and the kennel read by key.
##
## response        how fast the dog answers a command
## drain, recover  stamina spent and regained
## boost_pull      pull while boosting
## notice          chance to look at wildlife
## floor           pace that a worn-out dog still holds
## finish          pace over the last stretch
## bond, play, learn, rest    kennel gains
## opening         stamina that the whole team spends in the first seconds

const TABLE := {
	&"eager": {"name": "Eager", "note": "Answers Hike at once", "response": 1.7, "boost_pull": 1.12, "drain": 1.04},
	&"steady": {"name": "Steady", "note": "Spends stamina slowly", "drain": 0.88, "boost_pull": 0.94},
	&"competitive": {"name": "Competitive", "note": "Digs deep in the last 400 m", "finish": 1.06},
	&"curious": {"name": "Curious", "note": "Watches wildlife, learns fast", "notice": 1.6, "learn": 1.25},
	&"stubborn": {"name": "Stubborn", "note": "Slow to answer, slow to quit", "response": 0.5, "floor": 1.18},
	&"gentle": {"name": "Gentle", "note": "Bonds quickly and calms a partner", "bond": 1.5},
	&"independent": {"name": "Independent", "note": "Ignores what a partner does", "bond": 0.8},
	&"resilient": {"name": "Resilient", "note": "Recovers quickly", "recover": 1.2, "rest": 1.4},
	&"vocal": {"name": "Vocal", "note": "Howls the team off the line", "opening": 0.75},
	&"mischievous": {"name": "Mischievous", "note": "Loves to play, finds trouble", "play": 2.0, "notice": 1.15},
}
## Pairs that would cancel out.
const CLASHES := [[&"eager", &"stubborn"], [&"steady", &"mischievous"], [&"gentle", &"independent"]]


static func title(id: StringName) -> String:
	return TABLE[id]["name"]


static func note(id: StringName) -> String:
	return TABLE[id]["note"]


## Every trait's multiplier for `key`, combined.
static func factor(traits: Array[StringName], key: String) -> float:
	var out := 1.0
	for id in traits:
		out *= float(TABLE[id].get(key, 1.0))
	return out


static func clash(a: StringName, b: StringName) -> bool:
	for pair: Array in CLASHES:
		if a in pair and b in pair:
			return true
	return false
