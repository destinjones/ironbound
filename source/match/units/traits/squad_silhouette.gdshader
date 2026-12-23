// Draws an infantry squad's figures flat in team colour where something hides them
// (SquadMarker.gd). The figures' own materials mark the pixels where they are in plain
// sight; this pass ignores depth and fills every other pixel they cover, once.
shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, shadows_disabled, blend_mix;
stencil_mode read, write, compare_not_equal, 1;

uniform vec4 tint : source_color = vec4(1.0);
// the ground is at y = 0 where squads walk. Nothing below this height is outlined: a walking or
// firing lean dips the boots into the ground, which would otherwise light them up.
uniform float ground_cut = 0.015;

varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	if (height < ground_cut) {
		discard;
	}
	ALBEDO = tint.rgb;
	ALPHA = tint.a;
}
