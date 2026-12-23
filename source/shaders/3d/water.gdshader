shader_type spatial;
render_mode blend_mix, cull_back, specular_schlick_ggx;

// Stagnant water: a cold slate mirror of the overcast, dark where it is deep, rafts of
// duckweed and scum, and a pale unbroken water line. Lakes block movement, so their colour and
// edge have to stand out from the mud at any zoom, on the graphics card a player owns.

uniform vec3 shallow_color : source_color = vec3(0.2, 0.27, 0.29);
uniform vec3 deep_color : source_color = vec3(0.07, 0.13, 0.19);
uniform vec3 mud_color : source_color = vec3(0.27, 0.2, 0.11);
uniform vec3 scum_color : source_color = vec3(0.45, 0.54, 0.11);
// what the open water mirrors
uniform vec3 sky_color : source_color = vec3(0.36, 0.47, 0.57);
// the water line
uniform vec3 edge_color : source_color = vec3(0.55, 0.65, 0.68);
// a ford: pale gravel under a hand of water, where land units wade across
uniform vec3 ford_color : source_color = vec3(0.62, 0.55, 0.37);
// white over the fords, one texel a metre (DesertMapGenerator._ford_mask); black on maps without
uniform sampler2D ford_mask : hint_default_black, filter_linear, repeat_disable;
uniform vec2 map_size = vec2(1.0);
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

// metres of water over whatever the camera sees at this screen point
float depth_below(vec2 uv, float surface, mat4 inv_projection, mat4 inv_view)
{
  float depth = textureLod(depth_texture, uv, 0.0).r;
  return max(surface - depth_to_world(uv, depth, inv_projection, inv_view).y, 0.0);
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
  color = mix(color, sky_color, tea * (0.3 + sheen * 0.4));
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
  // never over the water line
  scum *= smoothstep(0.14, 0.24, d);
  // far off the single leaves merge into a flat stain
  scum = mix(smoothstep(0.62, 0.86, raft) * 0.8, scum,
      1.0 - smoothstep(0.05, 0.14, pixel));
  vec3 weed = scum_color * (0.55 + 0.75 * mix(0.5, dots, step(0.05, dots)) + 0.3 * (fine.b - 0.5));
  color = mix(color, weed, scum);
  // the fords stand out from the water that blocks the way, pebbles showing through
  float ford = texture(ford_mask, p / map_size).r;
  // none on the sea past the map edge, where sampling would repeat the last texel
  ford *= step(0.0, p.x) * step(p.x, map_size.x) * step(0.0, p.y) * step(p.y, map_size.y);
  vec3 gravel = ford_color * (0.8 + 0.45 * mix(0.5, dots, step(0.05, dots)) + 0.25 * (fine.b - 0.5));
  color = mix(color, mix(gravel, sky_color, sheen * 0.35), ford * 0.85);
  scum *= 1.0 - ford;
  // the water line: an unbroken pale band, held at two pixels or more when zoomed far out
  float edge_end = max(0.13, 0.04 + fwidth(water_depth) * 2.5);
  float edge = smoothstep(0.015, 0.04, d) * (1.0 - smoothstep(edge_end - 0.03, edge_end, d));
  // the bed rises gently to a shore: a jump in depth is a reed or a stump, which gets no line
  edge *= 1.0 - smoothstep(0.07, 0.16, fwidth(water_depth));
  // nor does a stump just under the surface: a shore has land half a metre away in more than
  // one direction, a lone trunk in one at most
  if (edge > 0.0) {
    vec2 reach = 0.25 * PROJECTION_MATRIX[1][1] * vec2(VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, 1.0);
    if (PROJECTION_MATRIX[3][3] == 0.0) {
      reach /= -VERTEX.z;
    }
    float shallowest = 9.0;
    float second = 9.0;
    for (int i = 0; i < 8; i++) {
      float angle = float(i) * TAU / 8.0;
      float near = depth_below(SCREEN_UV + vec2(cos(angle), sin(angle)) * reach,
          world_position.y, INV_PROJECTION_MATRIX, INV_VIEW_MATRIX);
      second = min(second, max(near, shallowest));
      shallowest = min(shallowest, near);
    }
    edge *= 1.0 - smoothstep(0.02, 0.1, second);
  }
  color = mix(color, edge_color, edge * 0.65);

  ALBEDO = color;
  float shore = smoothstep(0.0, 0.05, d);
  float body = mix(0.9, 0.98, smoothstep(0.08, depth_for_deep * 0.8, d));
  ALPHA = shore * max(mix(body, 0.62, ford), max(scum * 0.96, edge));
  ROUGHNESS = mix(0.05, 0.85, scum);
  // none where any weed lies: half covered, the low night light rimmed every raft in white
  SPECULAR = 0.5 * (1.0 - smoothstep(0.0, 0.05, scum));
  vec3 n1 = texture(wave_normals, p * 0.16 + TIME * flow).rgb;
  vec3 n2 = texture(wave_normals, p * 0.07 - TIME * flow.yx * 1.3).rgb;
  NORMAL_MAP = mix(mix(n1, n2, 0.5), vec3(0.5, 0.5, 1.0), scum);
  NORMAL_MAP_DEPTH = 0.11;
}
