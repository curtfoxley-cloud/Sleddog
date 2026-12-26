class_name Course
extends RefCounted
## A finished trail: a centerline sampled every metre, plus its obstacles.
##
## Plan coordinates are Vector2(x, z). Yaw matches Godot's rotation.y, so a
## positive yaw change is a left turn. Lateral offsets are positive to the right.

enum Surface { PACKED, ICE }
enum Obstacle { ROCK, LOG, DRIFT }

const STEP := 1.0

var trail_seed := 0
var points := PackedVector2Array()
var yaws := PackedFloat32Array()
var curvatures := PackedFloat32Array()
var heights := PackedFloat32Array()
var half_widths := PackedFloat32Array()
var surfaces := PackedByteArray()
## Each segment: {kind, start, length, turn}. `turn` is signed radians.
var segments: Array[Dictionary] = []
## Each obstacle: {kind, s, lateral, a, b, radius}. `a` and `b` are the ends of a
## capsule in plan coordinates. They are equal for round obstacles.
var obstacles: Array[Dictionary] = []
## Wildlife beside the trail, in trail order. Each: {kind, s, side, at}. `side` is
## 1 on the right.
var sightings: Array[Dictionary] = []
## Air temperature in degrees Celsius.
var temperature := -15.0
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


func surface_at(s: float) -> Surface:
	return surfaces[_index(s)] as Surface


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
	for segment in segments:
		if not segment["sharp"] or segment["start"] < s:
			continue
		var distance: float = segment["start"] - s
		return {"distance": distance, "turn": segment["turn"]} if distance < max_distance else {}
	return {}


func _index(s: float) -> int:
	return clampi(int(s / STEP), 0, points.size() - 2)


func _fraction(s: float, i: int) -> float:
	return clampf(s / STEP - i, 0.0, 1.0)
