shader_type spatial;

// Weathering for the code-built wrecks, ruins, stones and debris (source/match/environment/
// ruins/). The vertex colour is the clean colour of a part and UV2.x says what it is made of;
// everything that ages it - burnt and flaking paint, rust and its drip stains, stained and
// cracked concrete, moss and lichen, dirt splashed up from the ground - is painted here from
// one small noise texture mapped by world position, so no two places look the same.

const int PAINT = 0;
const int STEEL = 1;
const int CONCRETE = 2;
const int STONE = 3;
const int RUBBER = 4;
const int WOOD = 5;
const int LEAF = 6;
const int BRICK = 7;
const int DIRT = 8;

// r: broad blotches, g: smaller ones, b: grain, a: cells
uniform sampler2D grime : hint_default_white, filter_linear_mipmap, repeat_enable;
// 0 dry .. 1 soaked; set by RuinWeather.gd
uniform float wetness = 0.0;
uniform vec3 rust_light : source_color = vec3(0.74, 0.42, 0.19);
uniform vec3 rust_dark : source_color = vec3(0.38, 0.19, 0.11);
uniform vec3 char_color : source_color = vec3(0.14, 0.12, 0.11);
uniform vec3 ash_color : source_color = vec3(0.50, 0.48, 0.44);
uniform vec3 moss_dark : source_color = vec3(0.15, 0.21, 0.08);
uniform vec3 moss_light : source_color = vec3(0.37, 0.41, 0.17);
uniform vec3 lichen_color : source_color = vec3(0.62, 0.66, 0.52);
uniform vec3 mud_color : source_color = vec3(0.24, 0.21, 0.15);
// the heap's rim fades to the stony ground round it
uniform vec3 scree_color : source_color = vec3(0.31, 0.31, 0.26);

varying vec3 world_position;
varying vec3 world_normal;

void vertex()
{
  world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
  // the heaps are scaled more across than up, so a normal is divided by the square of each
  // axis' scale before it is turned
  mat3 m = mat3(MODEL_MATRIX);
  vec3 squared = vec3(dot(m[0], m[0]), dot(m[1], m[1]), dot(m[2], m[2]));
  world_normal = normalize(m * (NORMAL / squared));
}

vec4 triplanar(vec3 p, vec3 weights)
{
  return texture(grime, p.zy) * weights.x + texture(grime, p.xz) * weights.y +
      texture(grime, p.xy + vec2(0.37)) * weights.z;
}

void fragment()
{
  int kind = int(UV2.x + 0.5);
  vec3 n = normalize(world_normal);
  vec3 weights = pow(abs(n), vec3(4.0));
  weights /= weights.x + weights.y + weights.z;
  vec3 p = world_position;
  vec4 broad = triplanar(p * 0.23, weights);
  vec4 fine = triplanar(p * 0.83, weights);
  float blotch = broad.r;
  float patchy = fine.g;
  float grain = fine.b;
  float cells = fine.a;
  float up = smoothstep(0.45, 0.92, n.y);
  float side = 1.0 - smoothstep(0.3, 0.7, abs(n.y));
  // long drip stains down upright faces
  float drip = texture(grime, vec2((p.x + p.z) * 0.9, p.y * 0.09)).g;
  drip = smoothstep(0.52, 0.74, drip + (grain - 0.5) * 0.25) * side;

  // Forward+ lights in linear colour, Compatibility takes it as it is stored
  vec3 base = OUTPUT_IS_SRGB ? COLOR.rgb : pow(COLOR.rgb, vec3(2.2));
  vec3 color = base;
  float roughness = 0.88;
  float metallic = 0.0;
  float specular = 0.3;
  float bump = 0.0;
  float moss = 0.0;

  if (kind == PAINT)
  {
    // faded, flaking paint; rust where it has gone; burnt black where the fire was
    color = base * (0.8 + 0.55 * patchy);
    // the weather has bleached and dusted whatever faces the sky
    color = mix(color, color * 1.5 + vec3(0.035), up * smoothstep(0.35, 0.65, patchy));
    float rusted = smoothstep(0.50, 0.58, blotch * 0.55 + patchy * 0.3 + grain * 0.15 +
        (1.0 - smoothstep(0.25, 0.8, p.y)) * 0.12);
    vec3 rust = mix(rust_dark, rust_light, smoothstep(0.3, 0.75, grain * 0.6 + cells * 0.4));
    float flake = smoothstep(0.035, 0.0, abs(blotch * 0.55 + patchy * 0.3 + grain * 0.15 - 0.49));
    color = mix(color, color * 1.45, flake * 0.6);
    color = mix(color, rust, rusted);
    color = mix(color, rust_light * 0.8, drip * 0.55);
    float burnt_field = triplanar(p * 0.31 + vec3(0.41, 0.13, 0.77), weights).r;
    float burnt = smoothstep(0.57, 0.68, burnt_field + (patchy - 0.5) * 0.35);
    float ash = smoothstep(0.06, 0.0, abs(burnt_field + (patchy - 0.5) * 0.35 - 0.585));
    color = mix(color, char_color * (0.7 + 0.8 * grain), burnt * 0.92);
    color = mix(color, ash_color, ash * smoothstep(0.4, 0.6, grain) * 0.85);
    roughness = mix(mix(0.52, 0.9, rusted), 0.96, burnt);
    specular = 0.45;
    bump = 0.25 * rusted;
    moss = up * smoothstep(0.62, 0.72, blotch * 0.4 + patchy * 0.6) * 0.8;
  }
  else if (kind == STEEL)
  {
    float rusted = smoothstep(0.40, 0.56, blotch * 0.5 + patchy * 0.35 + grain * 0.15);
    vec3 rust = mix(rust_dark, rust_light, smoothstep(0.35, 0.8, patchy * 0.5 + grain * 0.5));
    color = mix(base * (0.8 + 0.4 * patchy), rust, rusted);
    roughness = mix(0.55, 0.9, rusted);
    metallic = 0.35 * (1.0 - rusted);
    specular = 0.5;
    bump = 0.2;
    moss = up * smoothstep(0.66, 0.76, patchy) * 0.6;
  }
  else if (kind == CONCRETE)
  {
    color = base * (0.82 + 0.36 * patchy) * (0.92 + 0.16 * grain);
    color = mix(color, color * vec3(0.52, 0.50, 0.44), smoothstep(0.46, 0.68, blotch));
    color = mix(color, color * 0.55, drip * 0.75);
    color = mix(color, color * 0.5, smoothstep(0.23, 0.12, cells) * 0.55);
    float crack = smoothstep(0.014, 0.0, abs(broad.g - 0.5)) * smoothstep(0.4, 0.6, fine.r);
    color = mix(color, color * 0.28, crack);
    color = mix(color, rust_light * 0.75, smoothstep(0.7, 0.82, drip * fine.r + drip * 0.35) * 0.45);
    bump = 0.45;
    moss = max(up * smoothstep(0.54, 0.66, blotch * 0.6 + patchy * 0.4),
        (1.0 - smoothstep(0.1, 0.55, p.y)) * smoothstep(0.5, 0.66, patchy));
  }
  else if (kind == STONE)
  {
    color = base * (0.7 + 0.6 * blotch) * (0.85 + 0.3 * grain);
    color = mix(color, lichen_color * (0.8 + 0.4 * grain),
        smoothstep(0.24, 0.12, cells) * smoothstep(0.48, 0.62, blotch) * 0.75);
    color = mix(color, color * 0.45, smoothstep(0.02, 0.0, abs(broad.g - 0.47)) * 0.7);
    bump = 0.5;
    moss = smoothstep(0.3, 0.8, n.y * 0.72 + (patchy - 0.5) * 1.5 + (blotch - 0.5) * 1.6);
  }
  else if (kind == RUBBER)
  {
    color = base * (0.8 + 0.5 * patchy);
    color = mix(color, scree_color * 0.85, smoothstep(0.35, 0.65, patchy + up * 0.3) * 0.65);
    roughness = 0.82;
    specular = 0.35;
  }
  else if (kind == WOOD)
  {
    float fibre = texture(grime, vec2((p.x + p.z) * 3.1, p.y * 3.1) * vec2(0.12, 1.0) +
        vec2(p.x, p.z) * 0.07).g;
    color = base * (0.55 + 0.9 * fibre) * (0.85 + 0.3 * grain);
    color = mix(color, color * 0.35, smoothstep(0.55, 0.7, blotch) * 0.6);
    bump = 0.3;
    moss = up * smoothstep(0.55, 0.68, blotch * 0.5 + patchy * 0.5);
  }
  else if (kind == LEAF)
  {
    color = base * (0.65 + 0.7 * patchy);
    roughness = 0.95;
    specular = 0.15;
  }
  else if (kind == BRICK)
  {
    color = base * (0.7 + 0.6 * patchy) * (0.9 + 0.2 * grain);
    color = mix(color, vec3(0.30, 0.29, 0.25), smoothstep(0.56, 0.7, blotch) * 0.6);
    bump = 0.35;
    moss = up * smoothstep(0.6, 0.72, patchy);
  }
  else
  {
    // the heap the ruins stand on: black mud, grit and moss, frayed out into the ground
    float fray = UV2.y + (blotch - 0.5) * 1.3 + (patchy - 0.5) * 0.55;
    if (fray > 0.86)
    {
      discard;
    }
    color = mix(mud_color, base, smoothstep(0.35, 0.65, blotch)) * (0.7 + 0.6 * grain);
    color = mix(color, ash_color * 0.7, smoothstep(0.2, 0.1, cells) * 0.8);
    color = mix(color, scree_color * (0.75 + 0.5 * grain), smoothstep(0.3, 0.8, UV2.y));
    bump = 0.8;
    roughness = mix(0.55, 0.95, smoothstep(0.4, 0.6, patchy));
    moss = smoothstep(0.56, 0.7, blotch * 0.3 + patchy * 0.7) * 0.85;
  }

  vec3 moss_tone = mix(moss_dark, moss_light, smoothstep(0.25, 0.8, grain * 0.7 + blotch * 0.3));
  color = mix(color, moss_tone, moss);
  roughness = mix(roughness, 0.97, moss);
  metallic *= 1.0 - moss;

  // mud splashed up from the ground, and the dark where things meet it
  if (kind != DIRT)
  {
    float splash = 1.0 - smoothstep(0.02, 0.22, p.y + (patchy - 0.5) * 0.3);
    color = mix(color, mud_color, splash * 0.4 * (1.0 - up * 0.6));
    color *= mix(0.74, 1.0, smoothstep(0.0, 0.22, p.y));
  }

  // pitted surfaces: tilt the normal by the slope of the grain
  if (bump > 0.0)
  {
    vec3 q = p * 1.9;
    vec2 at = weights.y > 0.55 ? q.xz : (weights.x > weights.z ? q.zy : q.xy);
    vec3 tangent = weights.y > 0.55 ? vec3(1.0, 0.0, 0.0) :
        (weights.x > weights.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
    vec3 bitangent = weights.y > 0.55 ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
    float h = texture(grime, at).g;
    float hu = texture(grime, at + vec2(0.012, 0.0)).g - h;
    float hw = texture(grime, at + vec2(0.0, 0.012)).g - h;
    n = normalize(n - (tangent * hu + bitangent * hw) * bump * 7.0);
  }

  // rain: everything darkens, and what faces the sky shines
  if (wetness > 0.001)
  {
    float soak = wetness * (kind == LEAF ? 0.5 : 1.0);
    color = mix(color, pow(color, vec3(1.25)) * 0.72, soak);
    float sheen = mix(0.45, 0.14, up * smoothstep(0.4, 0.6, blotch));
    roughness = mix(roughness, sheen, soak * (1.0 - moss * 0.7) * 0.85);
    specular = mix(specular, 0.55, soak);
  }

  ALBEDO = color;
  ROUGHNESS = roughness;
  METALLIC = metallic;
  SPECULAR = specular;
  NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
