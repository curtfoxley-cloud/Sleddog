extends SceneTree
## Renders the dogs and the sled up close from several sides.
## Run: godot --path . --script res://tests/model_view.gd -- --out=/tmp/models

func _initialize() -> void:
	_draw_models()


func _draw_models() -> void:
	var out := "/tmp/models"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.get_slice("=", 1)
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
	sun.look_at_from_position(Vector3(0.7, 0.6, -0.6), Vector3.ZERO)
	var names := ["denali", "juniper", "koda", "wren"]
	for i in 4:
		var dog := Dog.new()
		stage.add_child(dog)
		dog.setup(load("res://data/dogs/%s.tres" % names[i]), i * 0.25)
		dog.position = Vector3(i * 1.25 - 3.4, 0, 0)
		dog.rotation.y = [-1.57, -0.7, 0.5, 2.6][i]
		dog.pace = [11.0, 0.0, 6.0, 11.0][i]
		for n in 9:
			dog.animate(0.033)
	var sled := Sled.new()
	stage.add_child(sled)
	sled.position = Vector3(2.6, 0, 0)
	sled.rotation.y = 0.8
	await process_frame
	for n in 20:
		sled.animate(0.033, 0.6, 0.0, 0.0, 10.0)
	var camera := Camera3D.new()
	stage.add_child(camera)
	camera.fov = 40.0
	camera.look_at_from_position(Vector3(-0.2, 1.3, -6.0), Vector3(-0.2, 0.7, 0))
	for shot in ["front", "back"]:
		if shot == "back":
			camera.look_at_from_position(Vector3(-0.2, 2.2, 6.0), Vector3(-0.2, 0.6, 0))
		for i in 5:
			await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/%s.png" % [out, shot])
	quit()
