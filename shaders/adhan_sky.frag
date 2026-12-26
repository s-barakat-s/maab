#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The sky of the adhan pages: one line of light, the colour of the prayer over
// it and calm ground under it. A whole page is a single pass of this shader.
// Coordinates are design units (the screen is 390 wide); colours are sRGB.
uniform vec4 uView;      // design units per logical pixel, device pixels per design unit, time, 0 dark .. 1 light
uniform vec4 uLine;      // centre x, top of the arc, radius, spread of the light
uniform vec4 uLight;     // width of the light, breath of the light, richness, opacity
uniform vec4 uDetail;    // stars, side of the stars, rays, spark
uniform vec3 uReveal;    // centre x, y and radius of the opening circle; radius < 0: fully open
uniform vec4 uFar;       // rgb, amount
uniform vec3 uHot;
uniform vec3 uMid;
uniform vec3 uTop;
uniform vec3 uBottom;
uniform vec3 uGround;

out vec4 fragColor;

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
  vec2 p = 0.15 + 0.7 * vec2(hash(c + seed + 3.1), hash(c + seed + 7.7));
  float m = hash(c + seed + 9.3);
  float d = length(fract(u / cell) - p) * cell;
  float twinkle = 0.62 + 0.38 * sin(uView.z * (0.7 + 1.6 * m) + m * 40.0);
  float b = pow(m, 2.2);
  float k = exp(-d * d / (0.13 + 0.17 * b)) * (0.22 + 0.80 * b) * twinkle;
  return k * mix(vec3(0.80, 0.87, 1.0), vec3(1.0, 0.95, 0.86), hash(c + seed + 5.0));
}

vec3 linear(vec3 c) { return pow(c, vec3(2.2)); }

vec3 night(vec2 u, vec2 q, float d, float aa, float breath) {
  float apex = uLine.y;
  float th = atan(q.x, -q.y) * 2.872;      // 1 = edge of the screen
  float L = exp(-pow(th / uLight.x, 2.0));
  float b = 0.10 + 0.90 * L;
  float o = max(d, 0.0) / uLine.w;
  float i = max(-d, 0.0) / uLine.w;
  float ds = length(u - vec2(uLine.x, apex)) / uLine.w;
  vec3 hot = linear(uHot);
  vec3 mid = linear(uMid);
  vec3 far = linear(uFar.rgb);
  vec3 ground = linear(uGround);

  vec3 g = hot * 1.9 * exp(-o / 2.2) * pow(L, 1.5) + mid * (1.05 * exp(-o / 11.0) + 0.30 * exp(-o / 36.0)) * b +
           far * uFar.a * exp(-o / 105.0) * b;
  g += uDetail.w * (hot * (1.5 * exp(-ds / 2.6) + 0.26 * exp(-ds / 13.0)) + mid * 0.10 * exp(-ds / 46.0));
  if (uDetail.z > 0.0) {
    float an = atan(q.x, apex - u.y);
    float ray = noise(vec2(an * 3.4 + uView.z * 0.05, 3.0)) * 0.72 + noise(vec2(an * 8.0 - uView.z * 0.06, 9.0)) * 0.28;
    g += uDetail.z * mid * ray * ray * 0.17 * exp(-ds / 95.0) * smoothstep(4.0, 46.0, ds);
  }
  if (uDetail.x > 0.0 && d > 0.0) {
    vec3 st = stars(u, 17.0, 0.30, 1.0) + stars(u + 5.0, 43.0, 0.34, 20.0) * 1.35;
    float quiet = 1.0 - clamp(dot(g, vec3(0.6)) * 2.2, 0.0, 1.0);
    float side = mix(1.0, smoothstep(-0.35, 1.0, th * uDetail.y + 0.15) * smoothstep(1.2, 0.05, u.y / apex), abs(uDetail.y));
    float header = 1.0 - step(48.0, u.y) * step(u.y, 106.0) * step(82.0, abs(u.x - 195.0));
    g += st * uDetail.x * quiet * side * header * smoothstep(4.0, 30.0, o);
  }
  vec3 above = mix(linear(uTop), linear(uBottom), clamp(u.y / max(apex, 1.0), 0.0, 1.0)) + g;
  vec3 below = ground + hot * 1.5 * exp(-i / 1.1) * pow(L, 1.4) + mid * 0.34 * exp(-i / 7.0) * b +
               far * 0.055 * exp(-i / 70.0) * b;
  vec3 c = (1.0 - exp(-mix(below, above, aa) * 1.55)) / (1.0 - exp(-1.55));
  c = pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2));
  return 1.0 - (1.0 - c) * (1.0 - mix(uMid, uHot, 0.55) * breath * aa);
}

vec3 step3(vec3 a, vec3 b, float from, float to, float s) { return mix(a, b, clamp((s - from) / (to - from), 0.0, 1.0)); }

// Pearl: an ivory sky, the colour gathered on the horizon.
vec3 day(vec2 u, float d, float aa, float breath) {
  float s = max(d, 0.0) / ((uLine.y + 30.0) * (1.0 + 0.45 * uLight.z));
  vec3 c = step3(uMid, mix(uMid, uFar.rgb, 0.25), 0.0, 0.05, s);
  c = step3(c, mix(uMid, vec3(1.0), 0.30), 0.05, 0.16, s);
  c = step3(c, mix(uMid, uTop, 0.68), 0.16, 0.36, s);
  c = step3(c, mix(uMid, uTop, 0.90), 0.36, 0.66, s);
  c = step3(c, uTop, 0.66, 1.0, s);
  float ds = length(u - uLine.xy) / 150.0;
  float spot = 0.95 * exp(-ds * 14.0) + 0.42 * exp(-ds * 5.0);
  c = mix(c, vec3(1.0, 1.0, 0.98), clamp(spot * uDetail.w + breath, 0.0, 1.0));
  c = mix(c, vec3(1.0), 0.5 * exp(-max(d, 0.0) / 5.0));
  float e = clamp(1.0 + min(d, 0.0) / 46.0, 0.0, 1.0);
  vec3 ground = mix(uGround, uMid, 0.18 * e * e * e);
  return mix(mix(ground, c, aa), vec3(1.0), smoothstep(1.7, 0.4, abs(d)));
}

void main() {
  vec2 u = FlutterFragCoord().xy * uView.x;
  float alpha = uLight.w;
  if (uReveal.z >= 0.0) alpha *= 1.0 - smoothstep(max(uReveal.z - 300.0, 0.0), uReveal.z + 0.001, length(u - uReveal.xy));
  if (alpha <= 0.0) {
    fragColor = vec4(0.0);
    return;
  }
  vec2 q = u - vec2(uLine.x, uLine.y + uLine.z);
  float d = length(q) - uLine.z;           // over the line > 0
  float aa = clamp(d * uView.y + 0.5, 0.0, 1.0);
  float breath = uLight.y * pow(clamp(1.0 - length((u - uLine.xy) / vec2(225.0, 290.0)), 0.0, 1.0), 1.6) * 0.75;
  vec3 c = uView.w < 0.5 ? night(u, q, d, aa, breath) : day(u, d, aa, breath);
  // A trace of grain, so the long gradients never band.
  vec2 n = floor(u * uView.y);
  c += (hash(n) + hash(n.yx + 17.0) - 1.0) * mix(0.0055, 0.008, uView.w);
  fragColor = vec4(clamp(c, 0.0, 1.0) * alpha, alpha);
}
