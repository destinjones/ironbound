shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;

// Stagnant water: tea-brown in the shallows, nearly black where it is deep, a dull mirror of
// the overcast, rafts of duckweed and scum, and a shore that fades into the mud.

uniform vec3 shallow_color : source_color = vec3(0.37, 0.25, 0.085);
uniform vec3 deep_color : source_color = vec3(0.035, 0.055, 0.05);
uniform vec3 mud_color : source_color = vec3(0.27, 0.2, 0.11);
uniform vec3 scum_color : source_color = vec3(0.45, 0.54, 0.11);
// what the open water mirrors
uniform vec3 sky_color : source_color = vec3(0.34, 0.39, 0.40);
uniform float depth_for_deep = 0.95;
// share of the water the duckweed likes, more of it along the banks
uniform float scum_amount = 1.0;
uniform vec2 flow = vec2(0.007, 0.004);
uniform sampler2D wave_normals : hint_normal, filter_linear_mipmap, repeat_enable;
// tools/textures/make_ground_textures.py: flat noise fields, and pebbles whose round shapes
// make the duckweed leaves
uniform sampler2D noise_map : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D soil_map : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D depth_texture : hint_depth_texture, filter_linear;

#include "res://source/shaders/3d/depth_reconstruction.gdshaderinc"

varying vec3 world_position;

vec2 hash22(vec2 p)
{
  vec3 a = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
  a += dot(a, a.yzx + 33.33);
  return fract((a.xx + a.yz) * a.zy);
}

// now and then something touches the surface and a ring spreads from it
float rings(vec2 p)
{
  vec2 cell = floor(p / 2.6);
  vec2 local = fract(p / 2.6);
  vec2 roll = hash22(cell);
  float age = fract(TIME / (5.0 + roll.x * 6.0) + roll.y);
  float distance_to_centre = length(local - 0.3 - roll * 0.4);
  float radius = age * 0.28;
  float ring = 1.0 - smoothstep(0.0, 0.018, abs(distance_to_centre - radius));
  return ring * (1.0 - smoothstep(0.1, 0.45, age)) * step(0.45, hash22(cell + 7.0).x);
}

void vertex()
{
  world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment()
{
  float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
  vec3 ground_world = depth_to_world(SCREEN_UV, depth, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
  float water_depth = max(world_position.y - ground_world.y, 0.0);

  vec2 p = world_position.xz;
  float pixel = length(fwidth(p));
  vec3 broad = texture(noise_map, p / 19.0).rgb;
  vec3 fine = texture(noise_map, p / 4.3).rgb;
  // a ragged water line: soft mud where the bed meets the surface
  float d = max(water_depth + (fine.r - 0.5) * 0.14, 0.0);

  float tea = smoothstep(0.08, 0.28, d);
  float deep_w = smoothstep(0.45, depth_for_deep, d + (broad.g - 0.5) * 0.3);
  vec3 color = mix(mud_color, shallow_color, tea);
  color = mix(color, deep_color, deep_w);

  // the dull overcast lies on the open water in slow broken sheets
  float cloud = textureLod(noise_map, p / vec2(27.0, 15.0) + TIME * flow * 0.5, 2.0).g;
  float streak = textureLod(noise_map, p / vec2(12.0, 5.5) - TIME * flow * 0.3, 1.5).b;
  float sheen = smoothstep(0.2, 1.0, cloud * 0.65 + streak * 0.35 + (broad.b - 0.5) * 0.15) * tea;
  color = mix(color, sky_color, sheen * 0.5);
  // the thin bright lip where still water meets the mud
  float lip = smoothstep(0.02, 0.05, d) * (1.0 - smoothstep(0.05, 0.11, d));
  color = mix(color, sky_color, lip * smoothstep(0.35, 0.75, fine.g) * 0.55);
  float ring = rings(p) * tea;
  color = mix(color, sky_color * 1.3, ring * 0.7);

  // duckweed rafts, thick against the banks, with loose leaves drifting off them
  float bank = 1.0 - smoothstep(0.15, 0.8, d);
  float raft = broad.r * 0.65 + fine.g * 0.35 + bank * 0.22 - (1.0 - scum_amount);
  vec2 drift = TIME * flow * 0.08;
  float dots = texture(soil_map, p / 1.9 + drift).g;
  float thick = smoothstep(0.74, 0.86, raft);
  float loose = smoothstep(0.58, 0.8, raft) * smoothstep(0.12, 0.3, dots);
  float scum = max(thick * mix(0.72, 1.0, smoothstep(0.05, 0.3, dots)), loose);
  scum *= smoothstep(0.02, 0.1, d);
  // far off the single leaves merge into a flat stain
  scum = mix(smoothstep(0.62, 0.86, raft) * 0.8, scum,
      1.0 - smoothstep(0.05, 0.14, pixel));
  vec3 weed = scum_color * (0.55 + 0.75 * mix(0.5, dots, step(0.05, dots)) + 0.3 * (fine.b - 0.5));
  color = mix(color, weed, scum);

  ALBEDO = color;
  float shore = smoothstep(0.0, 0.05, d);
  float body = mix(0.72, 0.97, smoothstep(0.08, depth_for_deep * 0.8, d));
  ALPHA = shore * max(body, max(scum * 0.96, sheen * 0.7));
  ROUGHNESS = mix(0.05, 0.85, scum);
  // none where any weed lies: half covered, the low night light rimmed every raft in white
  SPECULAR = 0.5 * (1.0 - smoothstep(0.0, 0.05, scum));
  vec3 n1 = texture(wave_normals, p * 0.16 + TIME * flow).rgb;
  vec3 n2 = texture(wave_normals, p * 0.07 - TIME * flow.yx * 1.3).rgb;
  NORMAL_MAP = mix(mix(n1, n2, 0.5), vec3(0.5, 0.5, 1.0), scum);
  NORMAL_MAP_DEPTH = 0.11;
}
