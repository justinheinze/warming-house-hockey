shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded, shadows_disabled, world_vertex_coords;
// Tapered diegetic shot-charge sightline painted just over the ice.

uniform float charge = 0.0;
uniform float phase = 0.0;
uniform bool passing = false;

void vertex() {
	VERTEX += normalize(CAMERA_POSITION_WORLD - VERTEX) * 0.04;
}

void fragment() {
	// UV.y = 0 at puck origin, UV.y = 1 at far tip. UV.x = 0..1 across width.
	float along = UV.y;
	float across = abs(UV.x - 0.5) * 2.0;
	float half_w = mix(0.46, 0.12, along);
	float core = 1.0 - smoothstep(half_w * 0.55, half_w, across);
	float length_fade = smoothstep(0.0, 0.08, along) * (1.0 - smoothstep(0.65, 1.0, along));
	float chev = 0.82 + 0.18 * sin(along * 18.0 - phase * 10.0);
	vec3 wrist = vec3(0.55, 0.94, 1.0);
	vec3 snap = vec3(1.0, 0.86, 0.28);
	vec3 slap = vec3(1.0, 0.48, 0.10);
	vec3 col = charge < 0.55 ? mix(wrist, snap, charge / 0.55) : mix(snap, slap, (charge - 0.55) / 0.45);
	ALBEDO = col;
	ALPHA = core * length_fade * chev * mix(0.42, 0.86, charge);
	if (passing) {
		// Two short arrows along the actual lead, clear of the puck halo.
		float tip = along + across * 0.23;
		float edge = min(abs(tip - 0.34), abs(tip - 0.81));
		float fill = 1.0 - smoothstep(0.055, 0.09, edge);
		ALBEDO = mix(vec3(0.01, 0.10, 0.15), vec3(0.24, 1.0, 0.81), fill);
		ALPHA = (1.0 - smoothstep(0.09, 0.125, edge)) * (1.0 - smoothstep(0.86, 1.0, across));
	}
}
