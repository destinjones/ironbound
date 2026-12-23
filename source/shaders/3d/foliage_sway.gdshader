shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// A flat-coloured prop model bending in the wind (source/match/environment/Wind.gd swaps it
// in for the materials of a model named in data/wind.json). The procedural plants keep their
// own shader, flora.gdshader, which bends the same way.

#include "res://source/shaders/3d/sway.gdshaderinc"

uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness = 0.85;
uniform float metallic = 0.0;
uniform float specular = 0.5;
uniform float bend = 0.1; // m the top moves in a 5 m/s wind

void vertex()
{
  vec2 offset = sway_offset(MODEL_MATRIX[3].xyz, VERTEX.y, bend, TIME);
  VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(offset.x, 0.0, offset.y);
}

void fragment()
{
  ALBEDO = albedo.rgb;
  ROUGHNESS = roughness;
  METALLIC = metallic;
  SPECULAR = specular;
}
