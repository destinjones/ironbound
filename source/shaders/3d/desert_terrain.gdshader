shader_type spatial;

// The ground of every map. In the Zone it is bare earth and mud, moss cushions, matted dead
// grass, wet leaf litter, gravel, roots, cracked flats and standing water that mirrors the grey
// sky. A look recolours it through the uniforms below (their defaults are the Zone's; the
// names are from the desert the ground was first drawn for: "sand" is earth and what lies on
// it, "hardpan" is the cracked flats).
//
// Tussocks of dead grass stand on it: side views painted onto the ground where the camera
// would see them, so they cost no triangles and never hide a unit.
//
// Where things lie comes from vertex colours written by DesertMapGenerator.gd (r: vegetation,
// g: rock, b: wet ground, a: hardpan) and from seamless noise. What they look like up close
// comes from the textures tools/textures/make_ground_textures.py draws. A map made by hand is a
// plain plane with no vertex colours and gets the open ground mix.

// bare earth, the ground's main colour
uniform vec3 sand_light : source_color = vec3(0.47, 0.4, 0.26);
// mud
uniform vec3 sand_dark : source_color = vec3(0.33, 0.265, 0.175);
// dead grass
uniform vec3 sand_pale : source_color = vec3(0.76, 0.68, 0.41);
// fallen leaves
uniform vec3 sand_red : source_color = vec3(0.6, 0.37, 0.17);
uniform vec3 hardpan_color : source_color = vec3(0.42, 0.4, 0.31);
uniform vec3 crack_color : source_color = vec3(0.09, 0.08, 0.055);
uniform vec3 gravel_color : source_color = vec3(0.45, 0.45, 0.4);
uniform vec3 rock_light : source_color = vec3(0.52, 0.53, 0.48);
uniform vec3 rock_dark : source_color = vec3(0.24, 0.25, 0.22);
// moss
uniform vec3 grass_light : source_color = vec3(0.44, 0.53, 0.17);
uniform vec3 grass_dark : source_color = vec3(0.21, 0.31, 0.09);
uniform vec3 wet_color : source_color = vec3(0.28, 0.23, 0.145);
uniform vec3 lakebed_tint : source_color = vec3(0.55, 0.5, 0.34);
// what standing water mirrors
uniform vec3 puddle_sky : source_color = vec3(0.48, 0.53, 0.54);
// 0 no standing water .. 1 the usual amount
uniform float puddle_amount = 1.0;
// wind ripples on bare earth and slow rolls in the light, for looks that want them
uniform float ripple_strength = 0.0;
uniform float relief_strength = 0.35;
uniform float ripple_frequency = 5.0;
uniform float crack_scale = 1.0;
uniform vec2 wind_direction = vec2(0.8, 0.6);
// 0 dry .. 1 soaked; set by Atmosphere.gd, lags behind the rain and dries out after it
uniform float wetness = 0.0;
uniform sampler2D litter_map : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D soil_map : hint_default_black, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_map : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D tuft_map : hint_default_black, filter_linear_mipmap, repeat_disable;

varying vec3 world_position;
varying vec3 world_normal;
varying vec4 ground_weights;

// metres covered by one tile of litter_map and soil_map, as they were drawn
const float TILE = 7.0;
const mat2 ROTATE_A = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80));
const mat2 ROTATE_B = mat2(vec2(0.28, -0.96), vec2(0.96, 0.28));

// one tussock to a cell of this size (metres), and the largest one's width and height
const float TUFT_CELL = 0.68;
const float TUFT_WIDTH = 0.8;
const float TUFT_HEIGHT = 0.42;
// how far from the viewer the tallest blade can reach over the ground, at this camera
const float TUFT_REACH = 0.84;
// furthest a tussock's root can be from the middle of the ground it covers
const float TUFT_SPREAD = 0.59;

vec3 hash32(vec2 p)
{
  vec3 a = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
  a += dot(a, a.yxz + 33.33);
  return fract((a.xxy + a.yzz) * a.zyx);
}

// Paints over `ground` the tussocks that the camera sees in front of it at p. A point h above
// a tussock's root lies over the ground h / rise further from the viewer (rise is the slope
// of the view ray), so each pixel looks for roots between itself and the viewer.
// `cover` is how much grass grows here; within it they gather in clumps. Also returns in a
// the share of the pixel that blades take.
vec4 tussocks(vec3 ground, vec2 p, vec2 dpdx, vec2 dpdy, vec2 toward, float rise, float cover,
    float time)
{
  vec2 right = vec2(toward.y, -toward.x);
  // the cells whose tussock can reach this pixel
  vec2 middle = p + toward * TUFT_REACH * 0.5;
  vec2 first = floor((middle - TUFT_SPREAD) / TUFT_CELL);
  vec3 paint = vec3(0.0);
  float covered = 0.0;
  float top = -1e9;
  float shadow = 0.0;
  for (int j = 0; j < 3; j++)
  {
    for (int i = 0; i < 3; i++)
    {
      vec2 cell = first + vec2(float(i), float(j));
      vec3 roll = hash32(cell);
      // a clump holds far more than its share, the gaps between them next to none
      if (roll.x >= cover * 2.8)
      {
        continue;
      }
      vec3 more = hash32(cell + 41.0);
      vec2 root = (cell + 0.05 + 0.9 * more.xy) * TUFT_CELL;
      float clump = smoothstep(0.36, 0.74, textureLod(noise_map, root / 7.5, 0.0).b);
      float here = smoothstep(roll.x, roll.x + 0.1, cover * clump * 2.8);
      if (here <= 0.0)
      {
        continue;
      }
      vec2 d = p - root;
      // the big ones stand in the middle of a clump
      float size = mix(0.45, 1.0, clamp(clump * 0.6 + roll.y * roll.y * 0.7, 0.0, 1.0));
      float width = TUFT_WIDTH * size;
      float height = TUFT_HEIGHT * size * (0.8 + 0.35 * more.z);
      shadow = max(shadow, here * (1.0 - smoothstep(0.25, 1.0, length(d) / (width * 0.5))));
      // 0 at the root .. 1 at the height of the longest blade
      float up = -dot(d, toward) * rise / height;
      // the tips stir
      float across = dot(d, right) / width + 0.5 +
          sin(time * 1.3 + roll.z * 6.28 + root.x * 0.7) * 0.02 * up * up;
      if (across <= 0.0 || across >= 1.0 || up <= -0.06 || up >= 1.15)
      {
        continue;
      }
      float variant = floor(roll.z * 4.0);
      vec2 uv = vec2((across + variant) * 0.25, 0.94 - up * 0.76);
      // sharper than the pixel would ask for: thin blades would fade away
      vec2 dx = vec2(dot(dpdx, right) / width * 0.25, dot(dpdx, toward) * rise / height * 0.76);
      vec2 dy = vec2(dot(dpdy, right) / width * 0.25, dot(dpdy, toward) * rise / height * 0.76);
      vec2 blade = textureGrad(tuft_map, uv, dx * 0.55, dy * 0.55).rg;
      float a = smoothstep(0.18, 0.62, blade.g) * here;
      if (a <= 0.0)
      {
        continue;
      }
      // duller than a unit, so that soldiers stand out of it
      vec3 straw = mix(sand_pale * 0.18, sand_pale * 0.93, smoothstep(0.1, 0.95, blade.r));
      // some are rust brown, a few still hold green
      straw *= mix(vec3(1.0), vec3(1.05, 0.76, 0.55), step(0.72, more.z));
      straw = mix(straw, grass_light * (0.35 + 1.2 * blade.r), step(more.z, 0.16) * 0.75);
      straw *= 0.72 + 0.4 * more.y;
      straw = mix(straw, pow(straw, vec3(1.25)) * 0.75, wetness);
      // the root nearer the viewer is in front
      float depth = dot(root, toward);
      if (depth > top)
      {
        paint = straw * a + paint * (1.0 - a);
        top = depth;
      }
      else
      {
        paint += straw * a * (1.0 - covered);
      }
      covered += a * (1.0 - covered);
    }
  }
  return vec4(ground * (1.0 - shadow * 0.45) * (1.0 - covered) + paint, covered);
}

// Two copies of the tile, shifted by different amounts and chosen between by slow noise, so
// that the repeat never lines up into a grid.
vec4 untiled(sampler2D map, vec2 uv, vec2 dx, vec2 dy, float pick)
{
  float band = pick * 7.0;
  float index = floor(band);
  vec4 a = textureGrad(map, uv + sin(vec2(3.0, 7.0) * index), dx, dy);
  vec4 b = textureGrad(map, uv + sin(vec2(3.0, 7.0) * (index + 1.0)), dx, dy);
  return mix(a, b, smoothstep(0.4, 0.6, fract(band) + (b.g - a.g) * 0.25));
}

// How much of a pixel a leaf or a blade takes when its kind covers `cover` of the ground:
// the taller elements stay as the cover thins. Far off they blur into one, so there the
// share of the ground they fill is used instead.
float kept(float element, float cover, float filled, float detail)
{
  float threshold = 1.0 - cover * 0.75;
  float near = smoothstep(threshold - 0.08, threshold + 0.08, element) *
      smoothstep(0.08, 0.2, element);
  return mix(cover * filled, near, detail);
}

void vertex()
{
  world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
  world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
  // a mesh without vertex colours reads as all ones, which the generator never writes
  ground_weights = min(min(COLOR.r, COLOR.g), min(COLOR.b, COLOR.a)) > 0.99 ? vec4(0.0) : COLOR;
}

void fragment()
{
  vec2 p = world_position.xz;
  // world size of one pixel: fades out detail that would only shimmer when zoomed out
  float pixel = length(fwidth(p));
  float detail = 1.0 - smoothstep(0.06, 0.16, pixel);

  // slow fields that say what grows where, warped so no patch has a straight edge
  vec3 warp = texture(noise_map, p / 23.0).rgb - 0.5;
  vec2 pw = p + warp.rg * 3.5;
  // read from blurred levels: whole fields and bogs, not a camouflage of small blots
  vec3 macro = textureLod(noise_map, ROTATE_A * pw / 211.0, 1.0).rgb;
  vec3 large = textureLod(noise_map, pw / 67.0, 1.5).rgb;
  vec3 mid = textureLod(noise_map, ROTATE_B * pw / 19.0, 1.0).rgb;

  vec2 uv = (p + warp.br * 0.4) / TILE;
  vec2 uv_soil = ROTATE_A * uv * 0.93;
  // a sharper mip than usual: leaves and blades are small and thin away to nothing otherwise
  vec4 litter = untiled(litter_map, uv, dFdx(uv) * 0.7, dFdy(uv) * 0.7, large.b);
  vec4 soil = untiled(soil_map, uv_soil, dFdx(uv_soil), dFdy(uv_soil), macro.b + large.g * 0.3);
  float clod = soil.r;
  // hummocks the size of a tussock: what still gives the ground a grain from far off
  vec3 hummock = textureLod(noise_map, pw / 5.3, 0.5).rgb;

  // the generator's weights, their round edges broken up
  vec4 w = ground_weights;
  float veg = smoothstep(0.1, 0.85, w.r + (mid.r - 0.5) * 0.8 * step(0.02, w.r));
  float stone = smoothstep(0.1, 0.9, w.g + (mid.b - 0.5) * 0.9 * step(0.02, w.g));
  float wet = smoothstep(0.1, 0.9, w.b + (mid.g - 0.5) * 0.6 * step(0.02, w.b));
  float hardpan = smoothstep(0.25, 0.75, w.a + (mid.r - 0.5) * 0.8 * step(0.02, w.a));
  float slope = 1.0 - world_normal.y;

  // 1. bare earth, sodden to mud where the ground is low
  float damp = large.r * 0.65 + macro.r * 0.35;
  float mud_w = smoothstep(0.47, 0.66, damp + (clod - 0.5) * 0.25);
  vec3 color = mix(sand_light, sand_dark, mud_w);
  color *= 0.8 + 0.4 * clod;
  float height = clod * 0.04;

  // what rules each patch: a field of dead grass, a carpet of moss, bare mud, else earth
  float grassy = large.g * 0.55 + macro.g * 0.33 + mid.b * 0.12;
  // crisp edges close up, soft ones from far off where they would read as camouflage
  float grass_edge = mix(0.11, 0.05, detail);
  float grass_cover = smoothstep(0.52 - grass_edge, 0.52 + grass_edge,
          grassy + (hummock.r - 0.5) * 0.14) *
      (1.0 - veg * 0.7) * (1.0 - stone * 0.85) * (1.0 - wet * 0.75) * (1.0 - hardpan * 0.8) *
      (1.0 - smoothstep(0.55, 0.64, damp) * 0.85);

  // 2. moss in cushions
  float mossy = mid.g * 0.3 + large.b * 0.45 + macro.b * 0.25;
  float moss_cover = clamp(smoothstep(0.53, 0.66, mossy) + veg * 0.35, 0.0, 1.0);
  moss_cover *= (1.0 - hardpan * 0.6) * (1.0 - wet * 0.4) * (1.0 - grass_cover * 0.85);
  float moss_w = smoothstep(0.0, 0.2, soil.a + moss_cover * 1.05 - 1.05);
  vec3 moss = mix(grass_dark, grass_light,
      clamp(smoothstep(0.3, 0.95, soil.a) * (0.35 + mid.r) + (large.r - 0.5) * 0.5, 0.0, 1.0));
  moss *= 0.72 + 0.56 * hummock.b;
  color = mix(color, moss, moss_w);
  height = mix(height, 0.02 + soil.a * 0.09, moss_w);

  // 3. dead grass: a mat of old straw, with single tussocks strayed onto the ground around it
  // old thatch lies under the standing straw: dark close up, so the blades stand out of it,
  // and the mat's own pale colour from far off
  // (from far off it is a tired yellow-green, never as pale as sand)
  vec3 thatch = mix(mix(mix(sand_light, grass_light, 0.3), sand_pale, 0.1),
      mix(sand_light, sand_pale, 0.1), detail);
  color = mix(color, thatch * (0.82 + 0.36 * clod), smoothstep(0.1, 0.85, grass_cover) * 0.85);
  float straw_cover = max(grass_cover, 0.04 * (1.0 - stone) * (1.0 - wet) * (1.0 - mud_w));
  float blade = litter.b;
  // blades come and go by the clump, so what is left standing are whole tussocks
  float clump = smoothstep(-0.12, 0.12, straw_cover + (hummock.g - 0.5) * 0.9 - 0.45);
  // flattened straw lies between the standing tussocks
  float blade_w = mix(straw_cover * 0.42, smoothstep(0.14, 0.36, blade) * clump * 0.75, detail);
  vec3 straw = mix(sand_pale * 0.45, sand_pale * 0.92, smoothstep(0.25, 0.85, blade));
  // some clumps still hold a little green
  straw = mix(straw, grass_light * (0.6 + 1.1 * blade), smoothstep(0.66, 0.84, mid.r) * 0.75);
  straw = mix(mix(sand_pale, grass_light, 0.3) * (0.3 + 0.55 * hummock.b), straw, detail);
  color = mix(color, straw, blade_w);
  height = mix(height, 0.03, blade_w * 0.6);

  // 4. leaf litter: thick under trees, in drifts elsewhere, a stray leaf anywhere
  float drift = smoothstep(0.66, 0.76, mid.b * 0.55 + large.r * 0.45);
  float leaf_cover = max(veg * (0.45 + 0.55 * smoothstep(0.3, 0.7, mid.r)), drift * 0.8) *
      (1.0 - stone * 0.6) * (1.0 - wet * 0.9);
  leaf_cover = max(leaf_cover, 0.025 * (1.0 - wet)) * (1.0 - grass_cover * 0.75);
  // black humus under the trees and under each drift
  color *= 1.0 - 0.2 * max(veg, drift * 0.6);
  float leaf_w = kept(litter.g, leaf_cover, 0.7, detail);
  float tone = litter.r;
  vec3 leaf = mix(sand_dark * 0.85, sand_red, smoothstep(0.1, 0.6, tone));
  leaf = mix(leaf, mix(sand_red, sand_pale, 0.7) * 1.2, smoothstep(0.72, 0.95, tone));
  leaf = mix(mix(sand_dark, sand_red, 0.6), leaf, detail);
  color = mix(color, leaf, leaf_w);
  height = mix(height, 0.03, leaf_w * 0.6);
  // contact shadows under the straw and the leaves
  color *= mix(1.0, litter.a, max(straw_cover, leaf_cover) * detail * 0.6);

  // 5. roots under the trees, fallen twigs here and there
  float root_zone = smoothstep(0.2, 0.75, veg + (large.g - 0.5) * 0.3);
  float twig_zone = smoothstep(0.7, 0.82, mid.g) * 0.6;
  float root_w = smoothstep(0.12, 0.35, soil.b) * max(root_zone, twig_zone) * detail;
  vec3 bark = mix(sand_dark * 0.65, mix(sand_light, gravel_color, 0.6) * 1.15,
      smoothstep(0.4, 0.95, soil.b));
  color = mix(color, bark, root_w);
  height += root_w * soil.b * 0.035;

  // 6. gravel washed out in patches, with a few stones lying anywhere
  float gravel_patch = smoothstep(0.68, 0.84, mid.b * 0.5 + (1.0 - large.g) * 0.5) *
      (1.0 - veg) * (1.0 - wet * 0.6);
  float pebble = soil.g;
  float pebble_w = smoothstep(0.06, 0.16, pebble) * max(gravel_patch, step(0.72, pebble) * 0.6);
  color = mix(color, gravel_color * 0.55, gravel_patch * 0.3);
  color = mix(color, gravel_color * (0.2 + 1.45 * pebble),
      mix(gravel_patch * 0.3, pebble_w, detail));
  height += pebble_w * pebble * 0.08;

  // 7. cracked flats: old mud baked and split, moss creeping back over it
  if (hardpan > 0.01)
  {
    float fine = texture(noise_map, pw * crack_scale / 8.0).a;
    float broad = texture(noise_map, ROTATE_B * pw * crack_scale / 29.0).a;
    float crack = max(fine * detail, broad * (1.0 - smoothstep(0.2, 0.5, pixel)));
    vec3 plate = hardpan_color * (0.72 + 0.56 * clod);
    plate = mix(plate, moss, smoothstep(0.55, 0.75, mid.g) * 0.6);
    float cover = hardpan * (1.0 - leaf_w * 0.7) * (1.0 - blade_w * 0.6);
    color = mix(color, plate, cover * 0.85);
    color = mix(color, crack_color, crack * cover);
    height -= crack * cover * 0.05;
  }

  // 8. broken stone round the outcrops and bare banded rock on the steep hills
  if (stone > 0.01)
  {
    vec2 uv_shard = uv_soil * 0.42 + 0.37;
    vec4 shards = textureGrad(soil_map, uv_shard, dFdx(uv_shard), dFdy(uv_shard));
    float shard_w = smoothstep(0.06, 0.16, shards.g) * stone;
    color = mix(color, mix(rock_dark, gravel_color, 0.5) * (0.6 + 0.8 * clod), stone * 0.45);
    color = mix(color, mix(rock_dark * 0.8, rock_light * 1.15, smoothstep(0.3, 0.9, shards.g)),
        shard_w);
    color = mix(color, moss, moss_w * stone * (1.0 - shard_w) * 0.35);
    height += shard_w * shards.g * 0.2;
  }
  // hills, not the banks of a lake
  float bare_rock = smoothstep(0.3, 0.55, slope + (mid.r - 0.5) * 0.25) *
      smoothstep(-0.25, 0.1, world_position.y);
  if (bare_rock > 0.01)
  {
    float strata = 0.5 + 0.5 * sin(world_position.y * 2.6 + mid.g * 4.0);
    vec3 rock = mix(rock_dark, rock_light, strata * 0.5 + clod * 0.5);
    rock = mix(rock, moss, smoothstep(0.5, 0.75, mossy) * (1.0 - smoothstep(0.35, 0.7, slope)));
    color = mix(color, rock, bare_rock);
    height = mix(height, clod * 0.2, bare_rock);
  }

  // water lies in every dent of the sodden ground and catches the sky in specks
  float soft_mud = max(mud_w * (1.0 - stone), wet) * (1.0 - moss_w) * (1.0 - leaf_w * 0.8) *
      (1.0 - blade_w);
  float pocket = smoothstep(0.2, 0.13, clod) * smoothstep(0.35, 0.8, soft_mud) * detail;

  // 9. the mud of the shores
  float shore = smoothstep(0.05, 0.75, wet) * (1.0 - bare_rock);
  color = mix(color, wet_color * (0.7 + 0.7 * clod), shore * 0.85);
  // the bank right above the water line is black with damp
  color *= 1.0 - 0.45 * smoothstep(-0.04, -0.25, world_position.y);

  // lake beds darken and turn greenish with depth
  float submerged = smoothstep(-0.2, -1.3, world_position.y);
  color = mix(color, wet_color * (0.6 + 0.8 * clod), smoothstep(-0.05, -0.5, world_position.y) * 0.8);
  color = mix(color, color * lakebed_tint, submerged);

  // rain: soaked ground darkens and turns glossy
  color = mix(color, pow(color, vec3(1.25)) * 0.75, wetness * (1.0 - stone * 0.4));

  // 10. standing water in the low spots, spreading while it rains
  // (read from a blurred level of the noise: water lies in smooth shapes)
  float hollow = textureLod(noise_map, ROTATE_B * pw / 27.0, 2.0).r;
  float field = hollow * 0.55 + large.r * 0.45 + wet * 0.14 - (clod - 0.5) * 0.07;
  float level = 0.795 - wetness * 0.15 + veg * 0.07 + stone * 0.25 + hardpan * 0.04;
  level = mix(1.5, level, puddle_amount);
  float flat_ground = smoothstep(0.9, 0.985, world_normal.y) *
      (1.0 - smoothstep(-0.02, -0.2, world_position.y));
  float aa = 0.004 + fwidth(field) * 0.7;
  float puddle = smoothstep(level - aa, level + aa, field) * flat_ground;
  float rim = smoothstep(level - 0.045, level - 0.004, field) * (1.0 - puddle) * flat_ground;
  // the sodden ring around the water, and the specks of water in the mud
  color *= 1.0 - 0.28 * rim;
  pocket *= (1.0 - puddle) * flat_ground;
  color = mix(color, puddle_sky * 0.55, pocket * 0.8);
  if (puddle > 0.0)
  {
    // brown shallows where the mud shows through, then the mirror
    float inside = smoothstep(level, level + 0.05, field);
    // the far bank shows upside down along the far edge: look a little further off and see
    // whether there is still water there
    vec2 away = -INV_VIEW_MATRIX[2].xz;
    vec2 ahead = pw + away / max(length(away), 0.001) * 0.45;
    float beyond = textureLod(noise_map, ROTATE_B * ahead / 27.0, 2.0).r * 0.55 +
        textureLod(noise_map, ahead / 67.0, 1.5).r * 0.45 + wet * 0.14;
    float bank = 1.0 - smoothstep(level - 0.012, level + 0.012, beyond);
    // slow cloud, drifting
    float cloud = textureLod(noise_map, p / vec2(8.0, 4.5) + TIME * vec2(0.0035, 0.0022), 0.5).g;
    vec3 sky = puddle_sky * mix(0.68, mix(0.55, 0.9, smoothstep(0.2, 0.8, cloud)), detail);
    vec3 mud_below = mix(wet_color, sand_red, 0.25) * (0.5 + 0.5 * clod);
    vec3 water = mix(mud_below, sky, mix(0.08, 0.72, inside));
    water = mix(water, wet_color * 0.3, bank * 0.85);
    // still water meets the near bank in a thin bright line
    float lip = (1.0 - smoothstep(level + 0.004, level + 0.014, field)) * (1.0 - bank) * detail;
    water = mix(water, puddle_sky * 0.95, lip * 0.55);
    // a few leaves and straws float on it
    float floating = smoothstep(0.88, 0.93, litter.g) * detail;
    water = mix(water, leaf, floating);
    water = mix(water, straw * 0.8, smoothstep(0.82, 0.9, blade) * detail * 0.7);
    color = mix(color, water, puddle);
  }

  // 11. tussocks of dead grass, thick where the straw lies and a stray one anywhere
  float tuft_cover = grass_cover * 0.75 + 0.05 * (1.0 - mud_w);
  tuft_cover *= (1.0 - bare_rock) * (1.0 - stone * 0.7) * (1.0 - hardpan * 0.6) *
      step(-0.08, world_position.y) * step(0.93, world_normal.y);
  float blades = 0.0;
  // they are side views: a camera that looks straight down (the start picker's) has no side
  // to see, and would be painted over in square blocks
  vec2 toward = INV_VIEW_MATRIX[2].xz;
  float level_length = length(toward);
  if (detail > 0.0 && tuft_cover > 0.01 && level_length > 0.2)
  {
    vec4 stood = tussocks(color, p, dFdx(p), dFdy(p), toward / level_length,
        INV_VIEW_MATRIX[2].y / level_length, tuft_cover, TIME);
    color = mix(color, stood.rgb, detail);
    blades = stood.a * detail;
  }

  ALBEDO = color;
  float rough = mix(0.96, 0.62, mud_w * (1.0 - moss_w) * (1.0 - blade_w) * (1.0 - leaf_w));
  rough = mix(rough, 0.48, max(shore, rim));
  rough = mix(rough, 0.4, wetness * (1.0 - stone * 0.5));
  rough = mix(rough, 0.12, pocket);
  ROUGHNESS = mix(mix(rough, 0.05, puddle), 0.9, blades);
  // none on water, its sodden ring and the specks: the sky in them is painted above, and the
  // low night light drew glints along every bank that read as unit markers
  SPECULAR = mix(0.25, 0.0, max(clamp(puddle + rim, 0.0, 1.0), pocket));

  // slow rolls and wind ripples: shading only, the surface stays level
  vec2 slope_xz = vec2(0.0);
  if (relief_strength > 0.0)
  {
    vec2 at = pw / 31.0;
    float le = 1.5 / 31.0;
    float base = textureLod(noise_map, at, 2.0).b;
    slope_xz += vec2(textureLod(noise_map, at + vec2(le, 0.0), 2.0).b - base,
                    textureLod(noise_map, at + vec2(0.0, le), 2.0).b - base) *
        relief_strength * world_normal.y;
  }
  if (ripple_strength > 0.0)
  {
    vec2 wind = normalize(wind_direction);
    float phase = dot(p, wind) * ripple_frequency + mid.r * 6.0 + large.r * 4.0;
    float fade = 1.0 - smoothstep(0.08, 0.3, pixel * ripple_frequency);
    slope_xz += wind * (cos(phase) + 0.35 * cos(phase * 2.0 + 0.6)) * ripple_strength * fade *
        (1.0 - max(stone, grass_cover)) * (1.0 - wet);
  }
  slope_xz *= 1.0 - puddle;
  vec3 perturbed = normalize(world_normal + vec3(-slope_xz.x, 0.0, -slope_xz.y));
  vec3 normal = normalize((VIEW_MATRIX * vec4(perturbed, 0.0)).xyz);

  // the relief of everything lying on the ground, taken from its height between pixels
  height = mix(height, 0.0, max(max(puddle, pocket), blades)) * detail;
  vec3 dpdx = dFdx(VERTEX);
  vec3 dpdy = dFdy(VERTEX);
  vec3 across = cross(dpdy, normal);
  vec3 down = cross(normal, dpdx);
  float det = dot(dpdx, across);
  vec3 gradient = sign(det) * (dFdx(height) * across + dFdy(height) * down);
  // a leaf's edge is a sheer step: hold the slope back or it flickers black
  float steep = length(gradient) / max(abs(det), 1e-8);
  gradient *= min(1.0, 0.45 / max(steep, 1e-5));
  NORMAL = normalize(abs(det) * normal - gradient * 0.8);
}
