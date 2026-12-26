class_name Atmosphere
extends Node3D
## Sky, sun or moon, fog, and northern lights for one set of conditions.

## Colours for each time of day. The yard keeps one calm light of its own.
## sun_at is the direction to the sun or moon. paint tints things that take no light,
## such as snowflakes and far mountains.
const LIGHT := {
	&"morning": {
		"zenith": Color(0.20, 0.35, 0.63), "middle": Color(0.60, 0.66, 0.86), "horizon": Color(1.0, 0.70, 0.60), "away": Color(0.72, 0.68, 0.86),
		"sun_tint": Color(1.0, 0.68, 0.52), "sun": Color("ffcba4"), "energy": 0.85, "sun_at": Vector3(0.75, 0.27, -0.62),
		"ambient": Color("93aee8"), "fill": 0.52, "fog": Color("ccc6de"), "paint": Color(1.0, 0.93, 0.95), "grey": Color(0.66, 0.70, 0.80),
	},
	&"day": {
		"zenith": Color(0.12, 0.33, 0.68), "middle": Color(0.42, 0.64, 0.90), "horizon": Color(0.84, 0.90, 0.97), "away": Color(0.70, 0.81, 0.94),
		"sun_tint": Color(1.0, 0.94, 0.80), "sun": Color("fff0d8"), "energy": 0.62, "sun_at": Vector3(-0.62, 0.46, -0.45),
		"ambient": Color("9dbbf0"), "fill": 0.42, "fog": Color("c6d6ec"), "paint": Color(1.0, 1.0, 1.0), "grey": Color(0.76, 0.80, 0.86),
	},
	&"evening": {
		"zenith": Color(0.15, 0.23, 0.47), "middle": Color(0.55, 0.49, 0.66), "horizon": Color(1.0, 0.60, 0.30), "away": Color(0.58, 0.52, 0.72),
		"sun_tint": Color(1.0, 0.58, 0.28), "sun": Color("ffb070"), "energy": 0.88, "sun_at": Vector3(-0.72, 0.19, -0.66),
		"ambient": Color("8f9bd4"), "fill": 0.48, "fog": Color("cfaea6"), "paint": Color(1.0, 0.84, 0.80), "grey": Color(0.56, 0.55, 0.64),
	},
	&"night": {
		"zenith": Color(0.03, 0.055, 0.13), "middle": Color(0.07, 0.12, 0.24), "horizon": Color(0.15, 0.22, 0.36), "away": Color(0.12, 0.18, 0.31),
		"sun_tint": Color(0.62, 0.74, 1.0), "sun": Color("a9c3ff"), "energy": 0.34, "sun_at": Vector3(0.5, 0.48, -0.72),
		"ambient": Color("5474b8"), "fill": 0.30, "fog": Color(0.13, 0.19, 0.31), "paint": Color(0.40, 0.48, 0.66), "grey": Color(0.19, 0.235, 0.32),
	},
	&"yard": {
		"zenith": Color(0.20, 0.38, 0.66), "middle": Color(0.53, 0.68, 0.86), "horizon": Color(0.98, 0.82, 0.70), "away": Color(0.72, 0.76, 0.88),
		"sun_tint": Color(1.0, 0.78, 0.52), "sun": Color("ffd9ae"), "energy": 0.92, "sun_at": Vector3(0.75, 0.36, -0.62),
		"ambient": Color("9fbbe6"), "fill": 0.5, "fog": Color("c3cfe6"), "paint": Color.WHITE, "grey": Color(0.72, 0.76, 0.84),
	},
}

## Tint for unlit things, for the current conditions.
var paint := Color.WHITE

var _environment := Environment.new()
var _sky := ShaderMaterial.new()
var _sun := DirectionalLight3D.new()
var _ridge := ShaderMaterial.new()
var _aurora := Node3D.new()
var _noise: NoiseTexture2D
var _density := 0.003
var _swell := 0.0
var _conditions: Conditions


func _init(noise: NoiseTexture2D) -> void:
	_noise = noise
	_sky.shader = preload("res://shaders/winter_sky.gdshader")
	_sky.set_shader_parameter("noise", noise)
	_ridge.shader = preload("res://shaders/ridge.gdshader")
	_ridge.set_shader_parameter("noise", noise)
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = Sky.new()
	_environment.sky.sky_material = _sky
	_environment.sky.radiance_size = Sky.RADIANCE_SIZE_64
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.fog_enabled = true
	_environment.fog_sun_scatter = 0.25
	_environment.fog_sky_affect = 0.0
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_environment.tonemap_white = 1.6
	var holder := WorldEnvironment.new()
	holder.environment = _environment
	add_child(holder)

	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_split_1 = 0.22
	_sun.directional_shadow_max_distance = 80.0
	_sun.shadow_bias = 0.05
	_sun.shadow_normal_bias = 1.5
	if Graphics.phone():
		# One shadow map over a shorter distance draws each tree once, not twice.
		_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		_sun.directional_shadow_max_distance = 45.0
	add_child(_sun)
	_build_aurora()


## The material for far mountains. Atmosphere keeps its colours in step.
func ridge_material() -> ShaderMaterial:
	return _ridge


func apply(conditions: Conditions) -> void:
	_conditions = conditions
	_set_light(LIGHT[conditions.time], conditions.kind()["murk"], conditions.kind()["fog"], conditions.time == &"night")
	_swell = 0.3 if conditions.kind()["murk"] > 0.9 else 0.0
	_aurora.visible = conditions.aurora


## The light in the kennel yard. It does not depend on the last race.
func apply_yard() -> void:
	_set_light(LIGHT[&"yard"], 0.0, 0.0036, false)
	_swell = 0.0
	_aurora.hide()


## Keeps the far things around the camera, and lets squalls thicken the air.
func follow(view: Vector3, s: float) -> void:
	_aurora.position = view
	if _swell > 0.0:
		_environment.fog_density = _density * (1.0 - _swell * 0.6 + _swell * _conditions.gust(s))


func _set_light(light: Dictionary, murk: float, fog: float, night: bool) -> void:
	var haze_color: Color = light["fog"].lerp(light["grey"], murk)
	for key: String in ["zenith", "middle", "horizon", "away", "sun_tint"]:
		_sky.set_shader_parameter(key, light[key])
	# Thin cloud leaves some colour in the sky. Thick cloud leaves none.
	var haze := smoothstep(0.1, 0.95, murk)
	_sky.set_shader_parameter("haze_color", haze_color)
	_sky.set_shader_parameter("haze", haze)
	_sky.set_shader_parameter("night", 1.0 if night else 0.0)
	paint = light["paint"].lerp(light["grey"] * 1.12, murk * 0.6)
	paint.a = 1.0
	_ridge.set_shader_parameter("tint", light["paint"])
	_ridge.set_shader_parameter("haze_color", haze_color)
	_ridge.set_shader_parameter("haze", clampf(haze + smoothstep(0.004, 0.012, fog) * 0.6, 0.0, 1.0))
	_density = fog
	_environment.fog_density = fog
	_environment.fog_light_color = haze_color
	_environment.ambient_light_color = light["ambient"].lerp(light["grey"], murk * 0.7)
	_environment.ambient_light_energy = light["fill"] * (1.0 + 0.55 * murk)
	_sun.light_color = light["sun"].lerp(Color(light["grey"], 1.0), murk * 0.7)
	_sun.light_energy = light["energy"] * (1.0 - 0.62 * murk)
	# Cloud scatters the light, so the ice stops glaring.
	_sun.light_specular = 0.3 * (1.0 - murk)
	_sun.shadow_opacity = 1.0 - 0.75 * murk
	# Thick cloud leaves no shadow worth its cost, which is half of all the drawing.
	_sun.shadow_enabled = murk < 0.9
	_sun.look_at_from_position(light["sun_at"], Vector3.ZERO)


## Three folded curtains, high and far away, ahead of the usual line of travel.
func _build_aurora() -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/aurora.gdshader")
	material.set_shader_parameter("noise", _noise)
	for layer in 3:
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		const STEPS := 72
		for i in STEPS + 1:
			var t := float(i) / STEPS
			var angle := lerpf(-1.25, 1.15, t) + layer * 0.14 - 0.14
			var radius := 1650.0 + layer * 160.0 + 130.0 * sin(t * 15.0 + layer * 2.0) + 60.0 * sin(t * 37.0 + layer)
			var foot := Vector3(sin(angle) * radius, 235.0 + layer * 95.0 + 60.0 * sin(t * 6.0 + layer * 1.4), -cos(angle) * radius)
			tool.set_uv(Vector2(t, 0.0))
			tool.add_vertex(foot)
			tool.set_uv(Vector2(t, 1.0))
			tool.add_vertex(foot + Vector3(foot.x * 0.05, 620.0, foot.z * 0.05))
		for i in STEPS:
			for n: int in [0, 1, 2, 1, 3, 2]:
				tool.add_index(i * 2 + n)
		var curtain := MeshInstance3D.new()
		curtain.mesh = tool.commit()
		curtain.material_override = material
		curtain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_aurora.add_child(curtain)
	_aurora.hide()
	add_child(_aurora)
