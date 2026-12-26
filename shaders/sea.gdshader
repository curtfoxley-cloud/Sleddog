shader_type spatial;
// Cold open water with skim ice.

uniform vec3 deep : source_color = vec3(0.07, 0.17, 0.25);
uniform vec3 skim : source_color = vec3(0.55, 0.68, 0.78);
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float swell = texture(noise, world.xz * 0.012 + TIME * 0.004).r;
	float chop = texture(noise, world.xz * 0.07 - TIME * 0.012).r;
	float ice = smoothstep(0.56, 0.62, texture(noise, world.xz * 0.0045).r + (chop - 0.5) * 0.12);
	ALBEDO = mix(deep * (0.75 + 0.5 * swell), skim, ice * 0.8);
	ROUGHNESS = mix(0.22, 0.7, ice);
	SPECULAR = 0.5;
}
