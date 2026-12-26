shader_type sky;
// The sky for every time of day. Atmosphere sets the colours. LIGHT0 is the sun by
// day and the moon at night.

uniform vec3 zenith : source_color = vec3(0.20, 0.38, 0.66);
uniform vec3 middle : source_color = vec3(0.53, 0.68, 0.86);
uniform vec3 horizon : source_color = vec3(0.98, 0.82, 0.70);
uniform vec3 away : source_color = vec3(0.72, 0.76, 0.88);
uniform vec3 sun_tint : source_color = vec3(1.0, 0.78, 0.52);
uniform vec3 haze_color : source_color = vec3(0.76, 0.81, 0.9);
// 0 is a clear sky. 1 is solid cloud that meets the fog.
uniform float haze = 0.0;
uniform float night = 0.0;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3));
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	float up = max(EYEDIR.y, 0.0);
	vec3 color = mix(middle, zenith, smoothstep(0.08, 0.65, up));
	float toward = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	vec3 low = mix(away, horizon, 0.35 + 0.65 * pow(toward, 1.5));
	color = mix(low, color, smoothstep(0.0, 0.24, up));

	vec3 cell = floor(EYEDIR * 210.0);
	float star = step(0.9972, hash(cell)) * (0.35 + 0.65 * hash(cell + 7.0));
	star *= 1.0 - smoothstep(0.15, 0.5, length(fract(EYEDIR * 210.0) - 0.5));
	color += star * night * smoothstep(0.03, 0.25, up);

	vec2 plane = EYEDIR.xz / (up + 0.16);
	float cloud = texture(noise, plane * vec2(0.05, 0.13)).r * 0.65 + texture(noise, plane * vec2(0.16, 0.31)).r * 0.35;
	float thin = smoothstep(0.5, 0.8, cloud) * smoothstep(0.02, 0.2, up);
	vec3 lit = mix(mix(vec3(0.90, 0.91, 0.96), sun_tint, 0.3 + 0.5 * toward), middle * 1.6, night);
	color = mix(color, lit, thin * mix(0.6, 0.25, night));
	color += sun_tint * (pow(toward, 7.0) * 0.16 + pow(toward, 120.0) * 0.5) * mix(1.0, 0.35, night);
	float disc = mix(smoothstep(0.9992, 0.9996, toward) * 3.0, smoothstep(0.99955, 0.9997, toward) * 0.9, night);
	color += vec3(1.0, 0.93, 0.8) * disc;

	vec3 cover = haze_color * (0.9 + 0.22 * (cloud - 0.5) * smoothstep(0.05, 0.4, up));
	COLOR = mix(color, cover, haze * mix(1.0, 0.94, smoothstep(0.1, 0.7, up)));
}
