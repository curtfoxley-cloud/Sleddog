shader_type spatial;
// Snow, the groomed trail, and lake ice in one pass.
// UV.x is the signed distance from the centerline in metres. UV.y is the
// distance along the trail. COLOR.r is half the trail width / 10. COLOR.g is ice.

uniform vec3 fresh : source_color = vec3(0.90, 0.93, 0.98);
uniform vec3 hollow : source_color = vec3(0.70, 0.80, 0.94);
uniform vec3 packed : source_color = vec3(0.60, 0.70, 0.84);
uniform vec3 ice_deep : source_color = vec3(0.24, 0.43, 0.56);
uniform vec3 ice_pale : source_color = vec3(0.62, 0.79, 0.88);
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float half_width = COLOR.r * 10.0;
	float side = UV.x;
	float off = abs(side);
	float broad = texture(noise, world.xz * 0.021).r;
	float fine = texture(noise, world.xz * 0.23).r;
	float distance_fade = 1.0 - smoothstep(14.0, 60.0, -VERTEX.z);

	vec3 color = mix(hollow, fresh, smoothstep(0.25, 0.7, broad));
	color *= 0.95 + 0.09 * fine;
	float rough = 0.85;

	// Ragged trail edge.
	float edge = half_width + (fine - 0.5) * 0.9;
	float on_trail = 1.0 - smoothstep(edge - 0.45, edge + 0.25, off);
	// Grooves from earlier teams follow the trail.
	float wander = side + sin(UV.y * 0.045) * 0.5;
	float ruts = smoothstep(0.72, 1.0, abs(sin(wander * 5.2))) * (0.5 + 0.5 * fine);
	float paws = texture(noise, vec2(side * 0.55, UV.y * 0.16)).r;
	vec3 trail = packed * (0.93 + 0.13 * paws) - vec3(0.12, 0.09, 0.055) * ruts * distance_fade;
	color = mix(color, trail, on_trail * 0.92);

	float swept = texture(noise, world.xz * 0.055).r;
	float cracks = 1.0 - smoothstep(0.0, 0.022, abs(texture(noise, world.xz * 0.035 + 0.3).r - 0.5));
	vec3 ice = mix(ice_deep, ice_pale, 0.35 + 0.5 * fine) + cracks * 0.35;
	float bare = COLOR.g * smoothstep(0.36, 0.52, swept + 0.16 * on_trail);
	color = mix(color, ice, bare);
	rough = mix(rough, 0.16, bare);

	// Glitter close to the camera.
	float glint = step(0.965, fract(sin(dot(floor(world.xz * 85.0), vec2(12.9898, 78.233))) * 43758.5453));
	float angle = fract(dot(floor(world.xz * 85.0), vec2(0.37, 0.71)) + dot(VIEW, vec3(3.1, 5.3, 2.7)));
	color += glint * smoothstep(0.86, 1.0, angle) * 0.35 * (1.0 - bare) * (1.0 - smoothstep(3.0, 14.0, -VERTEX.z));

	ALBEDO = color;
	ROUGHNESS = rough;
	SPECULAR = mix(0.2, 0.6, bare);
}
