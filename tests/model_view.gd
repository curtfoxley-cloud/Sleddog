extends SceneTree
## Renders the founders, eight generated dogs, and the wildlife from several sides.
## Run: godot --path . --script res://tests/model_view.gd -- --out=/tmp/models --seed=5

func _initialize() -> void:
	_draw_models()


func _draw_models() -> void:
	var out := "/tmp/models"
	var kennel_seed := 5
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.get_slice("=", 1)
		elif arg.begins_with("--seed="):
			kennel_seed = int(arg.get_slice("=", 1))
	DirAccess.make_dir_recursive_absolute(out)
	var stage := Node3D.new()
	root.add_child(stage)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("a9bcd6")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("9fbbe6")
	environment.ambient_light_energy = 0.6
	var holder := WorldEnvironment.new()
	holder.environment = environment
	stage.add_child(holder)
	var sun := DirectionalLight3D.new()
	stage.add_child(sun)
	sun.look_at_from_position(Vector3(0.7, 0.9, -0.6), Vector3.ZERO)
	var models: Array[Dog] = []
	var kennel := Kennel.create(kennel_seed)
	for i in 12:
		var dog := Dog.new()
		stage.add_child(dog)
		dog.setup(kennel.dogs[i].look, i * 0.25)
		dog.position = Vector3((i % 6) * 1.15 - 2.9, 0, (i / 6) * 1.9 - 0.95)
		models.append(dog)
	for i in 2:
		var animal := MeshInstance3D.new()
		animal.mesh = [Wildlife._hare(), Wildlife._fox()][i]
		animal.position = Vector3(i * 1.6 - 0.8, 0, -3.2)
		animal.rotation.y = 1.2
		stage.add_child(animal)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.fov = 40.0
	for shot: String in ["front", "side", "back", "poses"]:
		for i in 12:
			var dog := models[i]
			dog.rotation.y = {"front": 0.5, "side": 1.57, "back": 0.0, "poses": 0.9}[shot]
			dog.pace = 11.0 if shot == "back" else 0.0
			if shot == "poses":
				dog.sit = 1.0 if i < 2 else 0.0
				dog.gesture([&"", &"nuzzle", &"howl", &"bow", &"eat", &"shake"][i % 6], 2.0 if i % 6 else 0.001)
				dog.distracted = 1.0 if i == 6 else 0.0
			for n in 30:
				dog.animate(0.033)
		camera.look_at_from_position(Vector3(0, 2.6, 7.2) if shot == "back" else Vector3(0, 1.9, -7.2), Vector3(0, 0.45, 0))
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, shot])
	# Faces up close, two at a time.
	for i in 12:
		models[i].rotation.y = 0.25
		models[i].sit = 0.0
		models[i].distracted = 0.0
		for n in 60:
			models[i].animate(0.033)
	for i in 6:
		var middle := models[i * 2].position.lerp(models[i * 2 + 1].position, 0.5)
		camera.look_at_from_position(middle + Vector3(0, 0.85, -2.1), middle + Vector3(-0.05, 0.68, 0))
		for n in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/face%d.png" % [out, i])
	quit()
