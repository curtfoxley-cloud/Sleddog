shader_type sky;
// A low winter sun, a warm horizon, and thin high cloud.

uniform vec3 zenith : source_color = vec3(0.20, 0.38, 0.66);
uniform vec3 middle : source_color = vec3(0.53, 0.68, 0.86);
uniform vec3 horizon : source_color = vec3(0.98, 0.82, 0.70);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.78, 0.52);
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;

void sky() {
	float up = max(EYEDIR.y, 0.0);
	vec3 color = mix(middle, zenith, smoothstep(0.08, 0.65, up));
	float toward = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	vec3 low = mix(vec3(0.72, 0.76, 0.88), horizon, 0.35 + 0.65 * pow(toward, 1.5));
	color = mix(low, color, smoothstep(0.0, 0.24, up));
	vec2 plane = EYEDIR.xz / (up + 0.16);
	float cloud = texture(noise, plane * vec2(0.05, 0.13)).r * 0.65 + texture(noise, plane * vec2(0.16, 0.31)).r * 0.35;
	cloud = smoothstep(0.5, 0.8, cloud) * smoothstep(0.02, 0.2, up);
	color = mix(color, mix(vec3(0.90, 0.91, 0.96), sun_tint, 0.3 + 0.5 * toward), cloud * 0.6);
	color += sun_tint * (pow(toward, 7.0) * 0.16 + pow(toward, 120.0) * 0.5);
	color += vec3(1.0, 0.93, 0.8) * smoothstep(0.9992, 0.9996, toward) * 3.0;
	COLOR = color;
}
