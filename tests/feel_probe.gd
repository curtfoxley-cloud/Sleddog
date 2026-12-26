extends SceneTree
## Prints how the sled behaves under careless driving, for tuning by hand.
## Run: godot --headless --path . --script res://tests/feel_probe.gd

const DT := 1.0 / 60.0

func _initialize() -> void:
	var tuning: SledTuning = load("res://data/standard_sled.tres")
	for style in ["careful", "careful+boost", "hike only", "boost, no brake", "full lock"]:
		for trail_seed in [2026, 77, 501]:
			var course := CourseGenerator.new().generate(trail_seed)
			var terrain := Terrain.new(course)
			terrain.build()
			var sim := SledSim.new(course, terrain, tuning)
			sim.held = false
			var driver := AutoDriver.new()
			var clock := 0.0
			var tally := [0, 0, 0, 0, 0, 0]
			var powder := 0.0
			var worst_slide := 0.0
			var air := 0.0
			while sim.s < course.finish_s and clock < 420.0:
				driver.drive(sim, DT)
				match style:
					"careful+boost":
						var bend := 0.0
						for ahead in range(0, 40, 5):
							bend = maxf(bend, absf(course.curvature_at(sim.s + ahead)))
						sim.boost = bend < 0.012 and sim.stamina > 0.25 and sim.brake == 0.0 and (sim.boosting or sim.stamina > 0.7)
					"hike only":
						sim.brake = 0.0
						sim.hike = 1.0
					"boost, no brake":
						sim.brake = 0.0
						sim.hike = 1.0
						sim.boost = true
					"full lock":
						sim.steer = signf(sim.steer) if absf(sim.steer) > 0.25 else 0.0
				sim.step(DT)
				clock += DT
				powder += sim.powder * DT
				air += DT if sim.airborne else 0.0
				worst_slide = maxf(worst_slide, absf(sim.slide))
				for event in sim.events:
					tally[event[0]] += 1
				sim.events.clear()
			print("%-16s trail %d: %5.1f s (par %.0f), hits %d, spills %d, landings %d, air %.1f s, powder %.1f s, slide %.1f m/s, stamina %.2f" % [style, trail_seed, clock, course.par_time, tally[0], tally[2], tally[4], air, powder, worst_slide, sim.stamina])
	# Rollers at three speeds, and a hard turn held at boost speed.
	var course := CourseGenerator.new().generate(2026)
	var terrain := Terrain.new(course)
	terrain.build()
	for segment in course.segments:
		if segment["kind"] != &"rollers":
			continue
		for entry: float in [9.0, 12.0, 15.5]:
			var sim := SledSim.new(course, terrain, tuning)
			sim.held = false
			sim.place_at(segment["start"], 0.0)
			sim.velocity = Course.forward(sim.yaw) * entry
			sim.hike = 1.0
			sim.boost = entry > 13.0
			var air := 0.0
			var highest := 0.0
			var landings := 0
			while sim.s < segment["start"] + segment["length"] and air < 20.0:
				sim.step(DT)
				air += DT if sim.airborne else 0.0
				highest = maxf(highest, sim.height - terrain.height_at(sim.position))
				for event in sim.events:
					landings += 1 if event[0] == SledSim.Event.LAND else 0
				sim.events.clear()
			print("rollers trail at %.1f m/s: air %.1f s, highest %.2f m, landings %d" % [entry, air, highest, landings])
		break
	for entry: float in [10.0, 13.0, 16.0]:
		var sim := SledSim.new(course, terrain, tuning)
		sim.held = false
		sim.velocity = Course.forward(sim.yaw) * entry
		sim.hike = 1.0
		sim.boost = entry > 13.0
		sim.steer = 1.0
		var clock := 0.0
		while sim.spilled <= 0.0 and clock < 6.0 and sim.powder < 0.5:
			sim.step(DT)
			clock += DT
		print("full steer held on the trail at %.0f m/s: %.1f s, slide %.1f, tip %.2f, off trail %.1f" % [entry, clock, sim.slide, sim.tip, sim.powder])
	quit()
