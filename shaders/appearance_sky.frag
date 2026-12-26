#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The sky of the appearance page. Two skies share one horizon: while the
// colour changes, the new one sweeps in around the centre of the planet.
// Nothing here depends on time, so a still page draws nothing.
uniform vec2 uSize;     // logical pixels
uniform float uPx;      // device pixels per logical pixel
uniform vec2 uLine;     // top of the arc, radius
uniform vec3 uSweep;    // edge angle, half softness, side the new sky enters from
uniform vec2 uTurn;     // rotation of the old and the new sky
uniform float uDay;     // 0 dark, 1 light
// Old sky, then new sky. Dark: linear light. Light: only the first two, sRGB.
uniform vec3 uNearA;
uniform vec3 uMidA;
uniform vec4 uFarA;     // rgb, amount
uniform vec3 uTopA;
uniform vec3 uLowA;
uniform vec4 uMoreA;    // light width, stars, stars side, sun rays
uniform vec3 uNearB;
uniform vec3 uMidB;
uniform vec4 uFarB;
uniform vec3 uTopB;
uniform vec3 uLowB;
uniform vec4 uMoreB;

out vec4 fragColor;

const vec3 kGround = vec3(0.000107, 0.00226, 0.00169); // #04100E, linear
const vec3 kPaper = vec3(0.984, 0.980, 0.961);         // #FBFAF5

float hash(vec2 p) {
  p = fract(p * vec2(123.34, 456.21));
  p += dot(p, p + 45.32);
  return fract(p.x * p.y);
}

float noise(vec2 p) {
  vec2 i = floor(p);
  vec2 f = fract(p);
  f = f * f * (3.0 - 2.0 * f);
  return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
             mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

vec3 stars(vec2 u, float cell, float density, float seed) {
  vec2 c = floor(u / cell);
  if (hash(c + seed) > density) return vec3(0.0);
  vec2 f = fract(u / cell);
  vec2 p = 0.15 + 0.7 * vec2(hash(c + seed + 3.1), hash(c + seed + 7.7));
  float m = hash(c + seed + 9.3);
  float d = length(f - p) * cell;
  float b = pow(m, 2.2);
  return exp(-d * d / (0.13 + 0.17 * b)) * (0.16 + 0.70 * b) *
         mix(vec3(0.80, 0.87, 1.0), vec3(1.0, 0.95, 0.86), hash(c + seed + 5.0));
}

vec3 night(vec2 u, vec2 q, float d, float aa, float turn,
           vec3 hot, vec3 mid, vec4 far, vec3 top, vec3 low, vec4 more) {
  float R = uLine.y;
  float th0 = atan(q.x, -q.y) - turn;
  float th = th0 * R / (uSize.x * 0.5);     // 1 = edge of the screen
  float L = exp(-pow(th / more.x, 2.0));
  float b = 0.10 + 0.90 * L;
  float o = max(d, 0.0);
  float i = max(-d, 0.0);
  // The same point before the sky turned.
  float r = d + R;
  vec2 v = vec2(uSize.x * 0.5 + r * sin(th0), uLine.x + R - r * cos(th0));

  vec3 g = hot * 1.9 * exp(-o / 2.2) * pow(L, 1.5) + mid * 1.05 * exp(-o / 11.0) * b +
           mid * 0.30 * exp(-o / 36.0) * b + far.rgb * far.a * exp(-o / 105.0) * b;
  if (more.w > 0.0) {
    vec2 s = v - vec2(uSize.x * 0.5, uLine.x);
    float ds = length(s);
    float an = atan(s.x, -s.y);
    float ray = pow(noise(vec2(an * 3.4 + 0.15, 3.0)) * 0.72 + noise(vec2(an * 8.0 - 0.18, 9.0)) * 0.28, 2.0);
    g += more.w * (hot * (1.5 * exp(-ds / 2.6) + 0.26 * exp(-ds / 13.0)) + mid * 0.10 * exp(-ds / 46.0) +
                   mid * ray * 0.17 * exp(-ds / 95.0) * smoothstep(4.0, 46.0, ds));
  }
  if (d > 0.0) {
    vec3 st = stars(v, 17.0, 0.30, 1.0) + stars(v + 5.0, 43.0, 0.34, 20.0) * 1.35;
    float quiet = 1.0 - clamp(dot(g, vec3(0.6)) * 2.2, 0.0, 1.0);
    float side = mix(1.0, smoothstep(-0.35, 1.0, th * more.z + 0.15) * smoothstep(1.2, 0.05, v.y / uLine.x),
                     step(0.5, abs(more.z)));
    g += st * more.y * quiet * side * smoothstep(4.0, 30.0, o) * smoothstep(24.0, 60.0, u.y);
  }
  vec3 above = mix(top, low, clamp(u.y / uLine.x, 0.0, 1.0)) + g;
  vec3 below = kGround + hot * 1.5 * exp(-i / 1.1) * pow(L, 1.4) + mid * 0.34 * exp(-i / 7.0) * b +
               far.rgb * 0.055 * exp(-i / 70.0) * b;
  vec3 c = mix(below, above, aa);
  c = (1.0 - exp(-c * 1.55)) / (1.0 - exp(-1.55));
  return pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
}

// Mother of pearl: an ivory sky with all its colour resting on the horizon.
vec3 pearl(vec2 q, float d, float aa, float turn, vec3 near, vec3 mid) {
  float R = uLine.y;
  float t = max(d, 0.0) / (uLine.x + 30.0);
  vec3 c = mix(near, mid, smoothstep(0.0, 0.05, t));
  c = mix(c, mix(near, vec3(1.0), 0.30), smoothstep(0.04, 0.17, t));
  c = mix(c, mix(near, vec3(1.0, 0.992, 0.973), 0.68), smoothstep(0.13, 0.38, t));
  c = mix(c, mix(near, vec3(0.988, 0.984, 0.969), 0.90), smoothstep(0.32, 0.68, t));
  c = mix(c, vec3(0.984, 0.980, 0.965), smoothstep(0.62, 1.0, t));
  // Where the light breaks through.
  float a = atan(q.x, -q.y) - turn;
  float r = d + R;
  float ds = length(vec2(r * sin(a), r * cos(a) - R));
  float sun = 0.62 * exp(-ds / 11.0) + 0.36 * exp(-ds * ds / 2600.0);
  c = mix(c, vec3(1.0, 1.0, 0.98), clamp(sun, 0.0, 1.0));
  vec3 g = mix(kPaper, near, 0.17 * smoothstep(-46.0, 0.0, d) * smoothstep(-46.0, 0.0, d));
  c = mix(g, c, aa);
  return mix(c, vec3(1.0), 0.95 * exp(-d * d / 1.6));
}

void main() {
  vec2 u = FlutterFragCoord().xy;
  vec2 q = u - vec2(uSize.x * 0.5, uLine.x + uLine.y);
  float d = length(q) - uLine.y;            // above the line > 0
  float aa = clamp(d * uPx + 0.5, 0.0, 1.0);
  // How much of the new sky is here.
  float k = smoothstep(-uSweep.y, uSweep.y, uSweep.x - uSweep.z * atan(q.x, -q.y));
  vec3 c = vec3(0.0);
  if (k < 1.0) {
    c = uDay < 0.5 ? night(u, q, d, aa, uTurn.x, uNearA, uMidA, uFarA, uTopA, uLowA, uMoreA)
                   : pearl(q, d, aa, uTurn.x, uNearA, uMidA);
  }
  if (k > 0.0) {
    vec3 n = uDay < 0.5 ? night(u, q, d, aa, uTurn.y, uNearB, uMidB, uFarB, uTopB, uLowB, uMoreB)
                        : pearl(q, d, aa, uTurn.y, uNearB, uMidB);
    c = mix(c, n, k);
  }
  // A trace of grain, so the long gradients never band.
  vec2 n = floor(u * uPx);
  c += (hash(n) + hash(n.yx + 17.0) - 1.0) * mix(0.0055, 0.004, uDay);
  fragColor = vec4(clamp(c, 0.0, 1.0), 1.0);
}
