shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// Curtains of northern light. UV.x runs along the curtain and UV.y climbs it.

uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform float strength = 1.0;

void fragment() {
	float drift = TIME * 0.006;
	float folds = texture(noise, vec2(UV.x * 0.9 + drift, 0.2 + drift * 0.6)).r;
	float rays = texture(noise, vec2(UV.x * 5.0 - drift * 2.0, 0.7)).r;
	float glow = smoothstep(0.36, 0.72, folds) * (0.45 + 0.9 * smoothstep(0.35, 0.75, rays));
	// A sharp lower edge and a long fade above it.
	float reach = 0.55 + 0.45 * rays;
	float body = smoothstep(0.0, 0.07, UV.y) * pow(max(1.0 - UV.y / reach, 0.0), 1.6);
	float ends = smoothstep(0.0, 0.15, UV.x) * smoothstep(1.0, 0.85, UV.x);
	vec3 color = mix(vec3(0.10, 0.85, 0.42), vec3(0.38, 0.16, 0.62), smoothstep(0.12, 0.6, UV.y));
	ALBEDO = color * glow * body * ends * strength;
}
