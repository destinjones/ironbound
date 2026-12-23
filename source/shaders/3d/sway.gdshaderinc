// How a plant bends in the wind, shared by foliage_sway.gdshader and flora.gdshader. The
// bend grows with the square of the height above the model's base, so roots stay put; gusts
// roll across the map as a slow wave along the wind, with a quicker flutter on top.

uniform vec2 wind = vec2(3.0, 0.0); // m/s on the world XZ plane, from Atmosphere
uniform float height = 1.0; // m from the base to the top of the model
uniform float flutter = 1.6; // Hz

// the world XZ offset of a vertex `y` up a plant standing at `origin`
vec2 sway_offset(vec3 origin, float y, float bend, float time)
{
  float speed = length(wind);
  vec2 along = speed > 0.01 ? wind / speed : vec2(1.0, 0.0);
  float rise = clamp(y / height, 0.0, 1.2);
  float gust = 0.55 + 0.45 * sin(dot(origin.xz, along) * 0.12 - time * 1.1);
  float shake = sin(time * flutter * 6.2831853 + dot(origin.xz, vec2(0.71, 0.37))) * 0.3;
  return along * (gust + shake * gust) * bend * (speed / 5.0) * rise * rise;
}
