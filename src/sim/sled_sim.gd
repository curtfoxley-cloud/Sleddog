class_name SledSim
extends RefCounted
## The sled and its team as pure numbers. No nodes, so tests can run it headless.
##
## The sled slides on a plane and follows the ground height. The team pulls it
## forward toward a target pace. Steering turns the heading, and the runners then
## drag the velocity around to match. When they run out of grip, the sled slides.

## LOOK carries the index of the first dog to look away.
enum Event { HIT, DRIFT, SPILL, RECOVER, LAND, TIRED, LOOK, CALL, BREAK, CRACK }

const SLED_RADIUS := 0.42
const NOSE := 0.95
const HIT_COOLDOWN := 0.7
## The team gets this long to make headway before it is led around whatever is
## in the way.
const STUCK_TIME := 1.4
const HEADWAY := 1.0

var tuning: SledTuning
var course: Course
var ground: Terrain
var team: TeamDrive

# Inputs. Set these before each step.
var steer := 0.0
var hike := 0.0
var brake := 0.0
var boost := false
## Set this once to call "On by!". The next step clears it.
var on_by := false
## While true the team stands at the line and the sled does not move.
var held := true

# State.
var position := Vector2.ZERO
var velocity := Vector2.ZERO
var yaw := 0.0
var yaw_rate := 0.0
var height := 0.0
var climb_rate := 0.0
var airborne := false
## The team's mean. Each dog has its own in `team`.
var stamina: float:
	get: return team.mean_stamina()
	set(value): team.set_stamina(value)
## 0 is flat on both runners. The sled goes over at 1.
var tip := 0.0
var tip_side := 1.0
var spilled := 0.0
## Curve of the team line ahead of the sled, 1/m, left positive.
var line_curvature := 0.0
var s := 0.0
var lateral := 0.0
var slope := 0.0
## 0 on the groomed trail, 1 in deep snow.
var powder := 0.0
var on_ice := false
## Loose snow on the trail under the sled, 0 to 1.
var soft := 0.0
## Wind that reaches the sled here, m/s.
var wind := Vector2.ZERO
var boosting := false
## Sideways speed, m/s, right positive.
var slide := 0.0
## Things that happened since the last read, as [Event, strength].
var events: Array[Array] = []

var _smooth_steer := 0.0
var _hit_cooldown := 0.0
var _stuck := 0.0
var _reached := 0.0
var _boost_locked := false
var _was_tired := false
var _air_time := 0.0


## With no team, four average dogs pull.
func _init(p_course: Course, p_ground: Terrain, p_tuning: SledTuning, p_team: TeamDrive = null) -> void:
	course = p_course
	ground = p_ground
	team = p_team if p_team else TeamDrive.standard()
	tuning = team.tuned(p_tuning)
	place_at(course.start_s, 0.0)


func speed() -> float:
	return velocity.length()


func place_at(along: float, offset: float) -> void:
	s = along
	lateral = offset
	position = course.offset_point(along, offset)
	yaw = course.yaw_at(along)
	velocity = Vector2.ZERO
	yaw_rate = 0.0
	height = ground.height_at(position)
	climb_rate = 0.0
	airborne = false
	tip = 0.0
	spilled = 0.0
	line_curvature = 0.0
	_stuck = 0.0
	_reached = along


func step(dt: float) -> void:
	var where := course.locate(position, s)
	s = where.x
	lateral = where.y
	_hit_cooldown = maxf(_hit_cooldown - dt, 0.0)

	var forward := Course.forward(yaw)
	var lane := course.lane_at(s, lateral)
	var surface := course.surface_at(s, lateral)
	powder = smoothstep(lane.y - 0.2, lane.y + 1.6, absf(lateral - lane.x))
	if surface == Course.Surface.ICE and course.clearings[int(s)] > 30.0:
		# The wind keeps the snow on a big lake thin.
		powder *= 0.35
	on_ice = surface == Course.Surface.ICE and powder < 0.5
	soft = 0.0 if on_ice else maxf(course.conditions.soft, 0.7 if surface == Course.Surface.SOFT else 0.0)
	wind = course.conditions.wind_at(s) * course.exposures[int(s)]
	slope = (ground.height_at(position + forward * 1.5) - ground.height_at(position - forward * 1.5)) / 3.0

	if held:
		velocity = Vector2.ZERO
		return
	_step_team(dt)
	if spilled > 0.0:
		_step_spill(dt)
	else:
		_step_steering(dt)
		_step_pull(dt)
	_step_stamina(dt)
	position += velocity * dt
	_step_height(dt)
	_step_collisions()
	_step_tip(dt)
	_step_rescue(dt)


func grip() -> float:
	var base := tuning.ice_grip if on_ice else tuning.packed_grip
	return lerpf(base, tuning.powder_grip, powder) * course.conditions.grip


## The pace the team is trying to hold right now, m/s.
func target_speed() -> float:
	var pace := lerpf(tuning.trot_speed, tuning.hike_speed, team.hike())
	if boosting:
		pace = tuning.boost_speed
	pace *= team.pace(tuning.tired_below, course.finish_s - s)
	pace *= 1.0 - clampf(slope * tuning.climb_slow, 0.0, 0.35)
	pace *= lerpf(1.0, 0.5, powder) * course.conditions.pace
	pace *= tuning.ice_glide if on_ice else 1.0 - tuning.soft_slow * soft
	pace *= 1.0 - clampf(-wind.dot(Course.forward(yaw)) * Conditions.WIND_SLOW, -0.12, 0.25)
	return pace * (1.0 - brake)


func _step_team(dt: float) -> void:
	var first := team.step_attention(dt, course, s)
	if first >= 0:
		events.append([Event.LOOK, 1.0, first])
	if on_by and team.call_on_by():
		events.append([Event.CALL, 1.0])
	on_by = false
	team.step_answers(dt, hike if brake < 0.3 and spilled <= 0.0 else 0.0)


func _step_steering(dt: float) -> void:
	_smooth_steer = move_toward(_smooth_steer, steer, dt * (8.0 if absf(steer) > absf(_smooth_steer) else 10.0))
	var v := maxf(speed(), 0.01)
	var hold := grip() / maxf(v, 3.0)
	# Steering right is a negative yaw rate.
	var want := -_smooth_steer * minf(tuning.max_curvature * v, tuning.oversteer * hold)
	want += (_trail_pull(v, hold) + team.wander() * clampf(v / 8.0, 0.0, 1.0)) * (1.0 - absf(_smooth_steer))
	if v > 2.0:
		want -= tuning.self_align * atan2(velocity.dot(Course.right(yaw)), maxf(velocity.dot(Course.forward(yaw)), 0.5))
	var response := tuning.steer_response * (0.25 if airborne else 1.0)
	yaw_rate = lerpf(yaw_rate, want, 1.0 - exp(-response * dt))
	yaw = wrapf(yaw + yaw_rate * dt, -PI, PI)
	# The dogs commit to the turn before the sled does.
	var line := clampf(-_smooth_steer * 0.085 + yaw_rate / maxf(v, 4.0) * 0.6, -0.11, 0.11)
	line_curvature = lerpf(line_curvature, line, 1.0 - exp(-9.0 * dt))


## Yaw rate that the dogs add by themselves. They keep the musher's line on easy
## trail. They cannot take a sharp turn alone.
func _trail_pull(v: float, hold: float) -> float:
	var ahead := s + 5.0 + v * 0.55
	var lane := course.lane_at(ahead, lateral)
	var goal := course.offset_point(ahead, clampf(lane.x + (lateral - lane.x) * 0.9, lane.x - lane.y + 1.0, lane.x + lane.y - 1.0))
	var to_goal := goal - position
	var error := Course.forward(yaw).angle_to(to_goal)
	# Vector2 angles grow clockwise from above here, which is a right turn.
	var pull := 2.0 * sin(-error) * maxf(v, 2.0) / to_goal.length()
	if absf(error) > PI * 0.5:
		pull = -signf(error) * 1.2
	var limit := tuning.trail_sense * hold * lerpf(0.55, 1.0, powder)
	return clampf(pull, -limit, limit)


func _step_pull(dt: float) -> void:
	var forward := Course.forward(yaw)
	var right := Course.right(yaw)
	var along := velocity.dot(forward)
	slide = velocity.dot(right)
	if not airborne:
		var target := target_speed()
		var accel := -tuning.gravity * slope * 0.95
		if along < target:
			var pull := tuning.boost_pull * team.boost_pull() if boosting else tuning.hike_pull
			accel += pull * clampf((target - along) / 2.5, 0.0, 1.0)
			# The team braces on a climb instead of rolling back.
			if along < 1.0:
				accel = maxf(accel, 1.0) if target > 0.5 else accel
		else:
			accel -= tuning.overspeed_drag * (along - target)
		accel -= tuning.powder_drag * powder * clampf(along / 8.0, 0.0, 1.6)
		along += accel * dt
		var stopping := brake * (tuning.ice_brake_force if on_ice else tuning.brake_force)
		along = move_toward(along, 0.0, stopping * dt)
		along = maxf(along, 0.0)
		var hold := grip() * dt
		slide -= clampf(slide * minf(9.0 * dt, 1.0), -hold, hold)
		# A gust shoves the sled across the trail. The runners soak up part of it.
		if along > 1.0:
			slide += wind.dot(right) * Conditions.WIND_PUSH * dt
	velocity = forward * along + right * slide


func _step_stamina(dt: float) -> void:
	if stamina <= 0.01:
		_boost_locked = true
	elif stamina > tuning.tired_below:
		_boost_locked = false
	boosting = boost and not _boost_locked and spilled <= 0.0 and brake < 0.3
	var effort := 0.0
	if boosting:
		effort = tuning.boost_drain
	elif hike > 0.05 and brake < 0.3 and spilled <= 0.0:
		effort = tuning.hike_drain * hike
	if effort > 0.0:
		effort *= (1.0 + maxf(slope, 0.0) * tuning.climb_drain) * (1.0 + powder * 0.6 + soft * 0.35) * course.conditions.drain
	else:
		effort = -(tuning.rest_recovery if speed() < 3.0 else tuning.trot_recovery)
	team.step_stamina(dt, effort, boosting, tuning.tired_below)
	var tired := stamina < tuning.tired_below
	if tired and not _was_tired:
		events.append([Event.TIRED, 1.0])
	_was_tired = tired


func _step_height(dt: float) -> void:
	var floor_y := ground.height_at(position)
	var ballistic := height + (climb_rate - tuning.gravity * dt) * dt
	if ballistic > floor_y:
		climb_rate -= tuning.gravity * dt
		height = ballistic
		airborne = height > floor_y + 0.06
		_air_time += dt
		return
	# Compare the fall with the slope below. A landing on a downslope is soft.
	var floor_rate := slope * velocity.dot(Course.forward(yaw))
	var impact := floor_rate - climb_rate
	if _air_time > 0.12 and impact > 1.0:
		events.append([Event.LAND, clampf(impact / 6.0, 0.0, 1.0)])
		tip += absf(slide) * 0.09
	climb_rate = floor_rate if _air_time > 0.0 else clampf((floor_y - height) / dt, -8.0, 8.0)
	_air_time = 0.0
	height = floor_y
	airborne = false


func _step_collisions() -> void:
	var nose := position + Course.forward(yaw) * NOSE
	for item in ground.colliders_near(s):
		for probe: Vector2 in [nose, position]:
			var nearest := Geometry2D.get_closest_point_to_segment(probe, item["a"], item["b"])
			var away := probe - nearest
			var distance := away.length()
			var reach: float = item["radius"] + SLED_RADIUS
			if distance >= reach:
				continue
			if item["kind"] == Course.Obstacle.DRIFT:
				if _hit_cooldown <= 0.0 and not airborne:
					velocity *= 0.68
					climb_rate += 1.2
					tip += 0.12
					_hit_cooldown = HIT_COOLDOWN
					events.append([Event.DRIFT, clampf(speed() / 10.0, 0.2, 1.0)])
				break
			if item["kind"] in [Course.Obstacle.THIN_ICE, Course.Obstacle.CRACK]:
				if _hit_cooldown <= 0.0 and not airborne:
					_cross_bad_ice(item["kind"])
				break
			if airborne and height > ground.height_at(position) + 0.55:
				break
			var normal := away / distance if distance > 0.001 else -Course.forward(yaw)
			position += normal * (reach - distance)
			var closing := -velocity.dot(normal)
			if closing > 0.0:
				velocity += normal * closing * 1.25
				if _hit_cooldown <= 0.0 and closing > 1.0:
					var force := clampf(closing / 10.0, 0.0, 1.0)
					velocity *= lerpf(0.9, 0.4, force)
					tip_side = signf(Course.right(yaw).dot(-normal)) if absf(Course.right(yaw).dot(normal)) > 0.05 else tip_side
					tip += force * 0.75
					_hit_cooldown = HIT_COOLDOWN
					events.append([Event.HIT, force])
			break


## Bad ice costs speed and never holds the sled.
func _cross_bad_ice(kind: Course.Obstacle) -> void:
	_hit_cooldown = HIT_COOLDOWN
	var force := clampf(speed() / 12.0, 0.2, 1.0)
	if kind == Course.Obstacle.CRACK:
		velocity *= 0.86
		climb_rate += 0.8
		tip += 0.15 * force
		events.append([Event.CRACK, force])
		return
	# Cold water saps the dogs as well.
	velocity *= 0.5
	tip += 0.2 * force
	for runner in team.runners:
		runner.stamina = maxf(runner.stamina - 0.07, 0.0)
	events.append([Event.BREAK, force])


func _step_tip(dt: float) -> void:
	if spilled > 0.0:
		return
	var excess := absf(slide) - tuning.tip_slide
	if excess > 0.0 and speed() > 7.0 and not airborne:
		tip_side = signf(slide)
		# Ice lets the runners skate, so a slide there does not trip the sled.
		# Deep snow catches the runners and does the opposite.
		var catch := (0.3 if on_ice else 1.0) * (1.0 + powder * 1.5)
		tip += excess * tuning.tip_rate * smoothstep(8.0, 15.0, speed()) * catch * dt
	else:
		tip = maxf(tip - tuning.tip_recovery * dt, 0.0)
	if tip >= 1.0:
		tip = 1.0
		spilled = tuning.spill_time
		events.append([Event.SPILL, 1.0])


func _step_spill(dt: float) -> void:
	spilled -= dt
	velocity = velocity.move_toward(Vector2.ZERO, 7.0 * dt)
	yaw_rate = 0.0
	line_curvature = lerpf(line_curvature, 0.0, 3.0 * dt)
	if spilled <= 0.0:
		spilled = 0.0
		tip = 0.0
		slide = 0.0
		events.append([Event.RECOVER, 1.0])


## Leads the team around whatever holds it, or back from deep in the woods.
##
## This watches progress along the trail, not speed. A sled that bounces against
## a log keeps some speed while it goes nowhere.
func _step_rescue(dt: float) -> void:
	if s > _reached + HEADWAY:
		_reached = s
		_stuck = 0.0
	elif brake < 0.3 and spilled <= 0.0:
		_stuck += dt
	if _stuck > STUCK_TIME or absf(lateral) > course.half_width_at(s) + 16.0:
		var spot := _clear_spot()
		place_at(spot.x, spot.y)
		velocity = Course.forward(yaw) * 2.0
		events.append([Event.RECOVER, 0.0])


## The nearest place at or past the sled with open trail in front of it, as
## Vector2(distance along the trail, lateral offset).
func _clear_spot() -> Vector2:
	for ahead in range(0, 13):
		var along := minf(s + ahead, course.length() - 10.0)
		var lane := course.lane_at(along, lateral)
		var room := lane.y - 0.6
		for i in 9:
			# Try the middle first, then work outward on both sides.
			var offset := lane.x + room * ceilf(i * 0.5) / 4.0 * (1.0 if i % 2 == 0 else -1.0)
			if _is_clear(along, offset):
				return Vector2(along, offset)
	var last := minf(s + 13.0, course.length() - 10.0)
	return Vector2(last, course.lane_at(last, lateral).x)


func _is_clear(along: float, offset: float) -> bool:
	var from := course.offset_point(along - 0.8, offset)
	var to := course.offset_point(minf(along + 6.0, course.length()), offset)
	for near: float in [0.0, 6.0]:
		for item in ground.colliders_near(along + near):
			if item["kind"] in [Course.Obstacle.DRIFT, Course.Obstacle.THIN_ICE, Course.Obstacle.CRACK]:
				continue
			var pair := Geometry2D.get_closest_points_between_segments(from, to, item["a"], item["b"])
			if pair[0].distance_to(pair[1]) < item["radius"] + SLED_RADIUS + 0.25:
				return false
	return true
