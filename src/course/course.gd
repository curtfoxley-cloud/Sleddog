class_name Course
extends RefCounted
## A finished trail: a centerline sampled every metre, plus its obstacles.
##
## Plan coordinates are Vector2(x, z). Yaw matches Godot's rotation.y, so a
## positive yaw change is a left turn. Lateral offsets are positive to the right.

## SOFT is trail that the wind has filled with loose snow.
enum Surface { PACKED, ICE, SOFT }
## THIN_ICE breaks under the sled. A CRACK jolts it. A RAIL runs along a bridge.
enum Obstacle { ROCK, LOG, DRIFT, THIN_ICE, CRACK, RAIL }

const STEP := 1.0

var trail_seed := 0
var region := Regions.DEFAULT
var conditions := Conditions.new()
var points := PackedVector2Array()
var yaws := PackedFloat32Array()
var curvatures := PackedFloat32Array()
var heights := PackedFloat32Array()
var half_widths := PackedFloat32Array()
var surfaces := PackedByteArray()
## How far the land beside the trail lies flat and bare, from the centerline. It is
## 0 in the woods. Lakes and rivers are wide.
var clearings := PackedFloat32Array()
## Half the width of an island in the middle of the trail. 0 where there is none.
## The trail splits into a left and a right route around an island.
var islands := PackedFloat32Array()
## How much of the wind reaches the trail, 0 to 1.
var exposures := PackedFloat32Array()
## Each segment: {kind, start, length}.
var segments: Array[Dictionary] = []
## Turns that need the brake or a lift: {start, length, turn}. `turn` is signed
## radians.
var turns: Array[Dictionary] = []
## Each fork: {start, length, ice_side}. The route on `ice_side` is ice and the
## other is packed snow. A side of 1 is the right.
var forks: Array[Dictionary] = []
## Straight decks over a ravine: {start, length}.
var bridges: Array[Dictionary] = []
## Frozen rivers that cross the trail: {s, half, depth}. `depth` is the drop from
## the trail to the ice.
var channels: Array[Dictionary] = []
## Each obstacle: {kind, s, lateral, a, b, radius}. `a` and `b` are the ends of a
## capsule in plan coordinates. They are equal for round obstacles.
var obstacles: Array[Dictionary] = []
## Wildlife beside the trail, in trail order. Each: {kind, s, side, at}. `side` is
## 1 on the right.
var sightings: Array[Dictionary] = []
## Racing starts and stops at these distances. The trail runs on past both.
var start_s := 0.0
var finish_s := 0.0
var par_time := 0.0


static func forward(yaw: float) -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))


static func right(yaw: float) -> Vector2:
	return Vector2(cos(yaw), -sin(yaw))


func length() -> float:
	return (points.size() - 1) * STEP


func race_length() -> float:
	return finish_s - start_s


func point_at(s: float) -> Vector2:
	var i := _index(s)
	return points[i].lerp(points[i + 1], _fraction(s, i))


func yaw_at(s: float) -> float:
	var i := _index(s)
	return lerpf(yaws[i], yaws[i + 1], _fraction(s, i))


func curvature_at(s: float) -> float:
	return curvatures[_index(s)]


func height_at(s: float) -> float:
	var i := _index(s)
	return lerpf(heights[i], heights[i + 1], _fraction(s, i))


func half_width_at(s: float) -> float:
	return half_widths[_index(s)]


func surface_at(s: float, lateral := 0.0) -> Surface:
	var i := _index(s)
	if islands[i] > 0.0:
		for fork in forks:
			if s >= fork["start"] and s <= fork["start"] + fork["length"]:
				return Surface.ICE if lateral * fork["ice_side"] > 0.0 else Surface.PACKED
	return surfaces[i] as Surface


## The strip of trail that a sled at this offset is on, as Vector2(offset of its
## middle, half its width). There are two strips beside an island and one elsewhere.
func lane_at(s: float, lateral: float) -> Vector2:
	var i := _index(s)
	var half := half_widths[i]
	var island := islands[i]
	if island <= 0.0:
		return Vector2(0.0, half)
	return Vector2((1.0 if lateral >= 0.0 else -1.0) * (half + island) * 0.5, (half - island) * 0.5)


func segment_at(s: float) -> Dictionary:
	for segment in segments:
		if s < segment["start"] + segment["length"]:
			return segment
	return segments[-1]


func offset_point(s: float, lateral: float) -> Vector2:
	return point_at(s) + right(yaw_at(s)) * lateral


## Finds the nearest trail position to `p`, searching around `hint`.
## Returns Vector2(distance along the trail, lateral offset).
func locate(p: Vector2, hint: float, window := 14) -> Vector2:
	var center := _index(hint)
	var best := center
	var best_d := INF
	for i in range(maxi(center - window, 0), mini(center + window, points.size() - 1) + 1):
		var d := p.distance_squared_to(points[i])
		if d < best_d:
			best_d = d
			best = i
	var offset := p - points[best]
	var along := offset.dot(forward(yaws[best]))
	return Vector2(clampf(best * STEP + along, 0.0, length()), offset.dot(right(yaws[best])))


## The next turn that needs the brake or a lift, as {distance, turn}, or {}.
func next_sharp_turn(s: float, max_distance: float) -> Dictionary:
	for each in turns:
		if each["start"] < s:
			continue
		var distance: float = each["start"] - s
		return {"distance": distance, "turn": each["turn"]} if distance < max_distance else {}
	return {}


func _index(s: float) -> int:
	return clampi(int(s / STEP), 0, points.size() - 2)


func _fraction(s: float, i: int) -> float:
	return clampf(s / STEP - i, 0.0, 1.0)
