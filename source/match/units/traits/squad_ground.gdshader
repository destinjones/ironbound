// The team-colour mark under an infantry squad (SquadMarker.gd): a dark pool that lifts the
// figures off leaf litter and grass, inside a broken ring. The gaps keep it apart from the
// selection circle, which is a whole thin line.
shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, blend_mix;

uniform vec4 tint : source_color = vec4(1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d = length(p);
	float soft = fwidth(d) * 1.2;
	float ring = smoothstep(0.80 - soft, 0.80, d) * (1.0 - smoothstep(0.93, 0.93 + soft, d));
	float turn = fract(atan(p.y, p.x) / TAU * 4.0 + 0.5);
	ring *= smoothstep(0.12, 0.18, turn) * (1.0 - smoothstep(0.82, 0.88, turn));
	float pool = (1.0 - smoothstep(0.45, 0.82, d)) * 0.4;
	float ring_alpha = ring * 0.65;
	ALBEDO = mix(vec3(0.0), tint.rgb * 0.85, ring_alpha / max(ring_alpha + pool, 0.001));
	ALPHA = max(ring_alpha, pool);
}
