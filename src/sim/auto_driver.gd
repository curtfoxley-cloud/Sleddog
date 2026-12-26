class_name AutoDriver
extends RefCounted
## Drives a SledSim over its course. Tests use it to prove that trails can be
## finished.

var pace := 1.0
## Boosts on open trail and rests the dogs only when it must, like a keen player.
var push := false
## Which way to go around an island: -1 is left and 1 is right.
var route := 1.0
var _aim := 0.0


func drive(sim: SledSim, dt: float) -> void:
	var course := sim.course
	var v := sim.speed()
	var look := 5.0 + v * 0.6
	var goal := course.offset_point(sim.s + look, _pick_line(sim, dt))
	var to_goal := goal - sim.position
	var error := Course.forward(sim.yaw).angle_to(to_goal)
	var want := 2.0 * sin(error) / to_goal.length() * maxf(v, 2.0)
	var most := minf(sim.tuning.max_curvature * maxf(v, 0.5), sim.grip() / maxf(v, 3.0))
	sim.steer = clampf(want / most, -1.0, 1.0)

	var safe := 99.0
	for ahead in range(0, 44, 3):
		var at := sim.s + ahead
		var hold := sim.tuning.ice_grip if course.surface_at(at, route) == Course.Surface.ICE else sim.tuning.packed_grip
		hold *= course.conditions.grip
		var corner := sqrt(hold * 0.85 / maxf(absf(course.curvature_at(at)), 0.002))
		safe = minf(safe, sqrt(corner * corner + 2.0 * 3.5 * ahead))
	safe *= pace
	sim.brake = clampf((v - safe) * 0.6, 0.0, 1.0)
	sim.hike = 1.0 if v < safe and sim.stamina > 0.3 and sim.slope > -0.07 else 0.0
	sim.boost = false
	if push:
		var bend := 0.0
		for ahead in range(0, 40, 5):
			bend = maxf(bend, absf(course.curvature_at(sim.s + ahead)))
		sim.boost = bend < 0.012 and sim.brake == 0.0 and sim.stamina > (0.25 if sim.boosting else 0.45)


## Aims for the widest gap past the next obstacles.
func _pick_line(sim: SledSim, dt: float) -> float:
	var course := sim.course
	# Head for the chosen side of an island well before it starts.
	var lane := course.lane_at(sim.s + 14.0, route)
	var line := lane.x
	var first := -1.0
	var walls: Array[Vector2] = []
	for item in course.obstacles:
		var at: float = item["s"]
		if at < sim.s - 1.0 or at > sim.s + 34.0 or absf(item["lateral"]) > course.half_width_at(at):
			continue
		if first < 0.0:
			first = at
			lane = course.lane_at(at, route)
		if at > first + 9.0 or course.lane_at(at, item["lateral"]).x * lane.x < 0.0:
			continue
		var low: float = item["lateral"] - item["radius"]
		var high: float = item["lateral"] + item["radius"]
		if item["kind"] in [Course.Obstacle.LOG, Course.Obstacle.CRACK]:
			if item["side"] > 0.0:
				high = 99.0
			else:
				low = -99.0
		walls.append(Vector2(low, high))
	if not walls.is_empty():
		walls.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		walls.append(Vector2(lane.x + lane.y, 99.0))
		var edge := lane.x - lane.y
		var best := -INF
		for wall in walls:
			var gap := wall.x - edge
			# A wide gap is good. A long way across the trail is not.
			var middle := clampf(sim.lateral, edge + minf(gap * 0.5, 2.0), wall.x - minf(gap * 0.5, 2.0))
			var score := minf(gap, 4.0) - absf(middle - sim.lateral) * 0.3
			if gap > 0.0 and score > best:
				best = score
				line = middle
			edge = maxf(edge, wall.y)
	_aim = move_toward(_aim, line, dt * 4.0)
	return _aim
