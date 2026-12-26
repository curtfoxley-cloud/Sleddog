class_name AutoDriver
extends RefCounted
## Drives a SledSim over its course. Tests use it to prove that trails can be
## finished.

var pace := 1.0
## Boosts on open trail and rests the dogs only when it must, like a keen player.
var push := false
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
		var hold := sim.tuning.ice_grip if course.surface_at(at) == Course.Surface.ICE else sim.tuning.packed_grip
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


## Moves to the open side of the next obstacle.
func _pick_line(sim: SledSim, dt: float) -> float:
	var course := sim.course
	var line := 0.0
	for item in course.obstacles:
		var ahead: float = item["s"] - sim.s
		if ahead < -1.0 or ahead > 34.0 or absf(item["lateral"]) > course.half_width_at(item["s"]):
			continue
		var half := course.half_width_at(item["s"])
		var lateral: float = item["lateral"]
		var open := -1.0 if lateral > 0.0 else 1.0
		if item["kind"] == Course.Obstacle.LOG:
			open = -signf(course.locate(item["b"], item["s"]).y)
		line = (lateral + open * item["radius"] + open * half) * 0.5
		break
	_aim = move_toward(_aim, line, dt * 4.0)
	return _aim
