shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

// Every procedural plant (source/match/environment/flora/): the colour is the vertex colour,
// each instance a little lighter, darker, greener or browner than the next, and both faces of
// a leaf light by the normal the mesh gives them. Wind.gd copies the material and sets `bend`
// on the plants that sway.

#include "res://source/shaders/3d/sway.gdshaderinc"

uniform float bend = 0.0; // m the top moves in a 5 m/s wind

varying vec3 tint;

void vertex()
{
  vec3 origin = MODEL_MATRIX[3].xyz;
  float own = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
  float age = fract(own * 7.31);
  tint = mix(vec3(0.97, 1.0, 1.01), vec3(1.07, 1.0, 0.9), age * age) * mix(0.85, 1.15, own);
  if (bend > 0.0)
  {
    vec2 offset = sway_offset(origin, VERTEX.y, bend, TIME);
    VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(offset.x, 0.0, offset.y);
  }
}

void fragment()
{
  // Vertex colours are sRGB, which the Compatibility renderer wants as they are. At a
  // triangle's edge MSAA can carry them just below zero, where pow() gives NaN and the glow
  // pass smears it into a white blot.
  vec3 colour = max(COLOR.rgb * tint, vec3(0.0));
  ALBEDO = OUTPUT_IS_SRGB ? colour : pow(colour, vec3(2.2));
  ROUGHNESS = 1.0;
  if (!FRONT_FACING)
  {
    NORMAL = -NORMAL;
  }
}
