shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled, skip_vertex_transform;
// A box of flakes that travels with the camera. Each flake is one quad. VERTEX is its
// place in the box, 0 to 1. UV is the corner. UV2 holds two random numbers.
// The GPU moves every flake, so thousands cost the CPU nothing.

uniform vec3 box = vec3(26.0, 14.0, 26.0);
uniform vec3 center;
// How far the wind has carried the snow, wrapped to the box.
uniform vec3 carried;
// Motion past the camera, m/s. It stretches flakes into streaks.
uniform vec3 rush;
uniform float shutter = 0.02;
uniform float size = 0.03;
uniform float wobble = 0.25;
// Flakes fade out between these distances from the camera. A big sheet that comes
// close would cover the whole picture.
uniform vec2 near_fade = vec2(0.8, 2.5);
uniform float clock;
uniform vec4 tint : source_color = vec4(1.0);
// The headlamp lights the snow in front of it.
uniform vec3 lamp_at;
uniform vec3 lamp_way = vec3(0.0, 0.0, -1.0);
uniform float lamp = 0.0;
uniform sampler2D puff : filter_linear, repeat_disable;

varying vec4 shade;

void vertex() {
	vec3 half_box = box * 0.5;
	vec3 from = mod(VERTEX * box + carried - center + half_box, box) - half_box;
	vec3 edge = abs(from) / half_box;
	float fade = 1.0 - smoothstep(0.75, 1.0, max(edge.x, max(edge.y, edge.z)));
	vec3 at = center + from;
	at += wobble * sin(clock * vec3(1.3, 0.9, 1.1) * (0.6 + UV2.y) + UV2.xyx * vec3(40.0, 70.0, 90.0));
	vec3 head = (VIEW_MATRIX * vec4(at, 1.0)).xyz;
	vec3 streak = (VIEW_MATRIX * vec4(rush, 0.0)).xyz * shutter;
	float wide = size * (0.5 + UV2.x);
	// Turn the quad to face the camera along the streak.
	vec3 toward = head / max(length(head), 0.001);
	vec3 along = streak - toward * dot(streak, toward);
	float reach = length(along);
	// A flake that flies straight at the camera has no streak, so it needs another
	// way to stand. Never divide by its length.
	vec3 up = reach > 0.0005 ? along / reach : normalize(cross(toward, vec3(1.0, 0.0, 0.001)));
	vec3 across = cross(up, toward);
	VERTEX = head + up * (UV.y - 0.5) * (reach + wide) + across * (UV.x - 0.5) * wide;
	NORMAL = -toward;
	fade *= smoothstep(near_fade.x, near_fade.y, -head.z);
	// A long streak spreads the same light over more of the picture.
	fade *= sqrt(wide / (wide * 0.4 + reach * 0.6 + 0.0001));
	if (fade < 0.01) {
		// Nobody can see this one. Shrink it to a point, so that it draws no pixels.
		VERTEX = vec3(0.0, 0.0, 1.0);
	}
	vec3 out_of_lamp = at - lamp_at;
	float far = length(out_of_lamp);
	float beam = smoothstep(0.76, 0.92, dot(out_of_lamp / max(far, 0.01), lamp_way)) * lamp / (1.0 + far * 0.09);
	shade = vec4(mix(tint.rgb, vec3(1.0, 0.96, 0.88), clamp(beam, 0.0, 1.0)), min(tint.a * min(fade, 1.0) * (1.0 + beam * 0.6), 1.0));
}

void fragment() {
	ALBEDO = shade.rgb;
	ALPHA = shade.a * texture(puff, UV).a;
}
