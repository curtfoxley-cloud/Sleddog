shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;
// Distant mountains. They are painted, then tinted by the time of day and hidden
// by weather.

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 haze_color : source_color = vec3(0.76, 0.81, 0.9);
uniform float haze = 0.0;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;

varying vec3 at;

void vertex() {
	at = VERTEX;
}

void fragment() {
	vec3 paint = pow(COLOR.rgb, vec3(2.2));
	// Gullies and snowfields that run down the slopes.
	float around = atan(at.x, at.z);
	float broad = texture(noise, vec2(around * 2.2 + at.y * 0.0011, at.y * 0.0016 - around * 1.3)).r;
	float fine = texture(noise, vec2(around * 7.0 - at.y * 0.002, at.y * 0.004 + around * 3.0)).r;
	float ridges = smoothstep(0.32, 0.68, broad * 0.6 + fine * 0.4);
	paint *= 0.84 + 0.32 * ridges;
	ALBEDO = mix(paint * tint, haze_color, haze);
}
