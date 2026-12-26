#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The sky of the qibla page. One light walks along the horizon with the user.
// Lengths are design units (390 wide).
uniform vec2 uUnit;    // logical pixels per design unit, device pixels per design unit
uniform float uTime;
uniform vec3 uLine;    // centre x, top of the arc, radius
uniform float uEdge;   // arc angle at the edge of the screen
uniform vec4 uLight;   // position (-1 left edge .. 1 right edge), arrival, nearness, direction known
uniform float uDay;    // 0 dark theme, 1 light theme

out vec4 fragColor;

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

// pow() of a negative number is undefined on some phones.
float bell(float x) { return exp(-x * x); }

vec3 stars(vec2 u, float cell, float density, float seed) {
  vec2 c = floor(u / cell);
  if (hash(c + seed) > density) return vec3(0.0);
  vec2 p = 0.15 + 0.7 * vec2(hash(c + seed + 3.1), hash(c + seed + 7.7));
  float m = hash(c + seed + 9.3);
  float d = length(fract(u / cell) - p) * cell;
  float twinkle = 0.62 + 0.38 * sin(uTime * (0.7 + 1.6 * m) + m * 40.0);
  float b = pow(m, 2.2);
  float k = exp(-d * d / (0.13 + 0.17 * b)) * (0.22 + 0.80 * b) * twinkle;
  return k * mix(vec3(0.80, 0.87, 1.0), vec3(1.0, 0.95, 0.86), hash(c + seed + 5.0));
}

// Night: light added to a deep green sky, in linear colour.
vec3 night(vec2 u, float d, float th, float ds, float cover) {
  const vec3 hot = vec3(0.8832, 1.0, 0.9240);
  const vec3 mid = vec3(0.0697, 0.5542, 0.2977);
  const vec3 far = vec3(0.0020, 0.1480, 0.0718);
  const vec3 top = vec3(0.0001, 0.0037, 0.0020);
  const vec3 low = vec3(0.0004, 0.0170, 0.0097);
  const vec3 ground = vec3(0.0001, 0.0023, 0.0017);
  float arrive = uLight.y;
  float power = mix(0.28, 1.0, uLight.w);
  float width = mix(1.2, mix(0.40, 0.90, arrive), uLight.w);
  float reach = mix(1.12 + 0.14 * uLight.z, 1.7, arrive);
  float spark = mix(0.42 + 0.12 * uLight.z, 1.0, arrive) * uLight.w;
  float L = bell((th - uLight.x) / width);
  float b = 0.10 + 0.90 * L;
  float o = max(d, 0.0) / reach;
  float i = max(-d, 0.0) / reach;
  ds /= reach;

  vec3 g = power * (hot * 1.9 * exp(-o / 2.2) * pow(L, 1.5) + mid * 1.05 * exp(-o / 11.0) * b +
                    mid * 0.30 * exp(-o / 36.0) * b + far * 0.30 * exp(-o / 105.0) * b);
  g += power * spark * (hot * (1.5 * exp(-ds / 2.6) + 0.26 * exp(-ds / 13.0)) + mid * 0.10 * exp(-ds / 46.0));
  if (d > 0.0) {
    vec3 st = stars(u, 17.0, 0.30, 1.0) + stars(u + 5.0, 43.0, 0.34, 20.0) * 1.35;
    float quiet = 1.0 - clamp(dot(g, vec3(0.6)) * 2.2, 0.0, 1.0);
    g += st * 0.40 * quiet * smoothstep(4.0, 30.0, o) * smoothstep(40.0, 104.0, u.y);
  }
  vec3 above = mix(top, low, clamp(u.y / uLine.y, 0.0, 1.0)) + g;
  vec3 below = ground + power * (hot * 1.5 * exp(-i / 1.1) * pow(L, 1.4) + mid * 0.34 * exp(-i / 7.0) * b +
                                 far * 0.055 * exp(-i / 70.0) * b);
  vec3 c = mix(below, above, cover);
  c = (1.0 - exp(-c * 1.55)) / (1.0 - exp(-1.55));
  return pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
}

// Day: an ivory sky that gathers its colour at the horizon, in screen colour.
vec3 day(vec2 u, float d, float th, float ds, float cover) {
  const vec3 paper = vec3(0.984, 0.980, 0.961);
  const vec3 emerald = vec3(0.055, 0.576, 0.420);
  const vec3 mint = vec3(0.498, 0.835, 0.690);
  const vec3 pearl = vec3(1.0, 0.996, 0.969);
  float arrive = uLight.y;
  float known = uLight.w;
  float o = max(d, 0.0);
  float i = max(-d, 0.0);
  // The colour follows the light; far from it the horizon stays pale.
  float L = bell((th - uLight.x) / mix(1.5, mix(0.78, 1.25, arrive), known));
  float b = mix(0.34, mix(0.36 + 0.64 * L, 0.62 + 0.38 * L, arrive), known);
  float tall = mix(136.0, 176.0, arrive);
  vec3 sky = mix(paper, mint, 0.80 * b * exp(-pow(o / tall, 1.15)));
  sky = mix(sky, emerald, 0.94 * b * exp(-pow(o / (tall * 0.40), 1.10)));
  // Where the light breaks through.
  float glow = known * mix(0.88, 1.0, arrive);
  float size = mix(1.0, 1.5, arrive);
  sky = mix(sky, pearl, glow * clamp(0.62 * exp(-ds / (16.0 * size)) + 0.44 * exp(-ds / (46.0 * size)), 0.0, 1.0));
  sky = mix(sky, vec3(1.0), 0.95 * exp(-o * o / 1.8));
  vec3 below = mix(paper, mint, 0.30 * b * exp(-i / 22.0));
  below = mix(below, vec3(1.0), 0.9 * exp(-i * i / 1.8));
  return mix(below, sky, cover);
}

void main() {
  vec2 u = FlutterFragCoord().xy / uUnit.x;
  vec2 q = u - vec2(uLine.x, uLine.y + uLine.z);
  float d = length(q) - uLine.z;            // above the line > 0
  float th = atan(q.x, -q.y) / uEdge;       // 1 = edge of the screen
  float a = uLight.x * uEdge;
  float ds = length(u - vec2(uLine.x + uLine.z * sin(a), uLine.y + uLine.z * (1.0 - cos(a))));
  float cover = clamp(d * uUnit.y + 0.5, 0.0, 1.0);
  vec3 c = uDay < 0.5 ? night(u, d, th, ds, cover) : day(u, d, th, ds, cover);
  // A trace of grain, so the long gradients never band.
  vec2 n = floor(u * uUnit.y);
  c += (hash(n) + hash(n.yx + 17.0) - 1.0) * mix(0.0055, 0.004, uDay);
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
