#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The horizon of the adhkar pages: one thin line of light over a calm ground.
// Coordinates are design units (390 wide). Colours arrive linear.
uniform float uPx;       // device pixels per design unit
uniform float uTime;
uniform vec3 uLine;      // centre x, top of the arc, radius
uniform vec4 uShape;     // light angle, light width, angle scale, glow scale
uniform vec4 uMix;       // light left on the far sides, strength, sky alpha, ground alpha
uniform vec3 uHot;
uniform vec3 uMid;
uniform vec4 uFar;       // rgb, amount
uniform vec3 uTop;
uniform vec3 uBottom;
uniform vec3 uGround;
uniform vec4 uDetail;    // stars, side of the stars, rays, spark
uniform vec2 uDetail2;   // aurora, crescent
uniform vec2 uDay;       // 0 dark theme .. 1 light theme, 0 deep sky .. 1 soft sky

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

float cloud(vec2 p) {
  float a = 0.5;
  float s = 0.0;
  for (int i = 0; i < 4; i++) {
    s += a * noise(p);
    p = p * 2.03 + 7.1;
    a *= 0.5;
  }
  return s;
}

vec3 stars(vec2 u, float cell, float density, float seed) {
  vec2 c = floor(u / cell);
  if (hash(c + seed) > density) return vec3(0.0);
  vec2 f = fract(u / cell);
  vec2 p = 0.15 + 0.7 * vec2(hash(c + seed + 3.1), hash(c + seed + 7.7));
  float m = hash(c + seed + 9.3);
  float d = length(f - p) * cell;
  float twinkle = 0.62 + 0.38 * sin(uTime * (0.7 + 1.6 * m) + m * 40.0);
  float b = pow(m, 2.2);
  float k = exp(-d * d / (0.13 + 0.17 * b)) * (0.22 + 0.80 * b) * twinkle;
  return k * mix(vec3(0.80, 0.87, 1.0), vec3(1.0, 0.95, 0.86), hash(c + seed + 5.0));
}

vec3 toScreen(vec3 c) { return pow(clamp(c, 0.0, 1.0), vec3(1.0 / 2.2)); }

vec3 expose(vec3 c) { return (1.0 - exp(-c * 1.55)) / (1.0 - exp(-1.55)); }

void main() {
  vec2 u = FlutterFragCoord().xy;
  float cx = uLine.x;
  float apex = uLine.y;
  float R = uLine.z;
  float cy = apex + R;
  float ang = uShape.x;
  float am = uShape.z;
  float ls = uShape.w;
  float power = uMix.y;
  vec3 hot = uHot * power;
  vec3 mid = uMid * power;
  vec3 far = uFar.rgb * power;

  vec2 q = u - vec2(cx, cy);
  float d = length(q) - R;                 // above the line > 0
  float th = atan(q.x, -q.y) * am;         // 1 = edge of the screen
  float L = exp(-pow((th - ang) / uShape.y, 2.0));
  float b = uMix.x + (1.0 - uMix.x) * L;
  float o = max(d, 0.0) / ls;
  float i = max(-d, 0.0) / ls;
  float aa = clamp(d * uPx + 0.5, 0.0, 1.0);
  vec3 sky = mix(uTop, uBottom, clamp(u.y / max(apex, 1.0), 0.0, 1.0));
  float breath = 1.0 + 0.035 * sin(uTime * 0.9);

  vec3 g = hot * 1.9 * exp(-o / 2.2) * pow(L, 1.5) + mid * 1.05 * exp(-o / 11.0) * b +
           mid * 0.30 * exp(-o / (36.0 * breath)) * b + far * uFar.a * exp(-o / 105.0) * b;

  // Where the light is about to break through, and its rays.
  float a0 = ang / am;
  vec2 sp = vec2(cx + R * sin(a0), cy - R * cos(a0));
  float ds = length(u - sp) / ls;
  g += uDetail.w * (hot * (1.5 * exp(-ds / 2.6) + 0.26 * exp(-ds / 13.0)) + mid * 0.10 * exp(-ds / 46.0));
  float ray = 0.0;
  if (uDetail.z > 0.0) {
    float an = atan(u.x - sp.x, sp.y - u.y);
    ray = pow(noise(vec2(an * 3.4 + uTime * 0.05, 3.0)) * 0.72 +
              noise(vec2(an * 8.0 - uTime * 0.06, 9.0)) * 0.28, 2.0);
    g += uDetail.z * mid * ray * 0.17 * exp(-ds / 95.0) * smoothstep(4.0, 46.0, ds);
  }

  // Slow curtains of light.
  if (uDetail2.x > 0.0) {
    float w = u.x * 0.011 + 0.8 * cloud(vec2(u.x * 0.006, uTime * 0.06)) + uTime * 0.012;
    float cu = pow(cloud(vec2(w * 2.6, uTime * 0.05)), 2.6) * 4.2;
    float fine = 0.80 + 0.20 * noise(vec2(u.x * 0.10 + 3.0 * cloud(vec2(u.x * 0.02, uTime * 0.08)), uTime * 0.12));
    float h = o / (62.0 + 90.0 * cloud(vec2(w * 1.7, 4.0 + uTime * 0.03)));
    g += uDetail2.x * mix(mid, vec3(0.30, 0.75, 0.72) * power, clamp(h * 0.6, 0.0, 1.0)) * cu * fine *
         exp(-h * 1.7) * smoothstep(0.0, 40.0, o) * 0.10;
  }

  // Stars, quieter near the light and behind the title.
  vec3 st = vec3(0.0);
  if (uDetail.x > 0.0 && d > 0.0) {
    st = stars(u, 17.0, 0.30, 1.0) + stars(u + 5.0, 43.0, 0.34, 20.0) * 1.35;
    float quiet = 1.0 - clamp(dot(g, vec3(0.6)) * 2.2, 0.0, 1.0);
    float side = mix(1.0, smoothstep(-0.35, 1.0, th * uDetail.y + 0.15) * smoothstep(1.2, 0.05, u.y / apex),
                     step(0.5, abs(uDetail.y)));
    float words = 1.0 - step(50.0, u.y) * step(u.y, 102.0) * step(2.0 * cx - 94.0, u.x);
    st *= side * words;
    g += st * uDetail.x * quiet * smoothstep(4.0, 30.0, o);
  }

  // Young moon, lit from where the sun went down.
  vec2 mo = u - vec2(cx + 73.0, apex - 122.0);
  float mr = length(mo);
  float moonDisc = smoothstep(0.45, -0.45, mr - 12.5);
  float moonCut = smoothstep(-0.8, 0.8, length(mo - vec2(2.7, -2.9)) - 12.5);
  g += uDetail2.y * (vec3(1.0, 0.93, 0.84) * (moonDisc * moonCut * 1.5 + moonDisc * 0.010) +
                     vec3(1.0, 0.80, 0.66) * 0.026 * exp(-max(mr - 12.5, 0.0) / 8.0));

  float glow = clamp(max(g.r, max(g.g, g.b)) * 2.2, 0.0, 1.0);
  float alpha = mix(mix(smoothstep(apex + 0.85 * R, apex + 0.10 * R, u.y), 1.0, uMix.w),
                    mix(glow, 1.0, uMix.z * smoothstep(cy + 0.05 * R, cy - 0.6 * R, u.y)), aa);
  vec3 c = vec3(0.0);

  // Dark theme.
  if (uDay.x < 1.0) {
    vec3 below = uGround + hot * 1.5 * exp(-i / 1.1) * pow(L, 1.4) + mid * 0.34 * exp(-i / 7.0) * b +
                 far * 0.055 * exp(-i / 70.0) * b;
    vec3 above = mix(sky + g, uGround, smoothstep(250.0, 430.0, max(d, 0.0)));
    c = toScreen(expose(mix(below, above, aa)));
  }

  // Light theme: the same light over ivory paper.
  if (uDay.x > 0.0) {
    vec3 paper = toScreen(uGround);
    float far2 = smoothstep(330.0, 520.0, max(d, 0.0));
    vec3 deep = vec3(0.0);
    vec3 soft = vec3(0.0);
    if (uDay.y < 1.0) {
      vec3 k = expose(sky + g * 0.92);
      k = mix(k, uHot, 0.96 * power * exp(-o * o / 1.5) * (0.30 + 0.70 * pow(L, 0.8)));
      vec3 tint = mix(vec3(1.0), pow(uMid, vec3(0.35)), 0.55);
      vec3 pg = mix(uGround, uGround * tint, 0.55 * power * exp(-i / 30.0) * b);
      pg = mix(pg, vec3(1.0, 0.995, 0.975), 0.85 * power * exp(-i / 3.2) * (0.2 + 0.8 * L));
      pg *= 1.0 - 0.035 * power * exp(-i / 90.0);
      deep = mix(toScreen(pg), toScreen(mix(k, uGround, far2)), aa);
    }
    if (uDay.y > 0.0) {
      vec3 H = toScreen(uHot);
      vec3 M = toScreen(uMid);
      vec3 W = toScreen(uFar.rgb);
      vec3 k = mix(toScreen(uTop), toScreen(uBottom), clamp(u.y / max(apex, 1.0), 0.0, 1.0));
      k = mix(k, W, 0.95 * power * exp(-o / 100.0) * b);
      k = mix(k, M, power * exp(-o / (34.0 * breath)) * b);
      k = mix(k, H, power * uDetail.z * clamp(ray * 1.9, 0.0, 1.0) * 0.34 * exp(-ds / 150.0) * smoothstep(14.0, 85.0, ds));
      k = mix(k, H, clamp(power * exp(-o / 5.0) * L, 0.0, 1.0));
      k = mix(k, H, clamp(power * uDetail.w * (exp(-ds / 7.0) + 0.42 * exp(-ds / 26.0)), 0.0, 1.0));
      k = mix(k, vec3(1.0), clamp(uDetail.x * dot(st, vec3(0.45)) * smoothstep(8.0, 46.0, o), 0.0, 0.95));
      k = mix(k, vec3(1.0, 0.995, 0.97),
              clamp(uDetail2.y * (moonDisc * moonCut * 0.96 + 0.16 * exp(-max(mr - 12.5, 0.0) / 7.0) * (1.0 - moonDisc)), 0.0, 1.0));
      k = mix(k, vec3(1.0), 0.95 * power * exp(-o * o / 1.6) * (0.45 + 0.55 * L));
      vec3 pg = mix(paper, W, 0.22 * power * exp(-i / 26.0) * b);
      pg = mix(pg, vec3(1.0), 0.9 * power * exp(-i / 2.6) * (0.25 + 0.75 * L));
      pg *= 1.0 - 0.012 * power * exp(-i / 60.0);
      soft = mix(pg, mix(k, paper, far2), aa);
    }
    c = mix(c, mix(deep, soft, uDay.y), uDay.x);
  }

  // A trace of grain, so the long gradients never band.
  vec2 n = floor(u * uPx);
  c += (hash(n) + hash(n.yx + 17.0) - 1.0) * mix(0.0055, 0.004, uDay.x);
  fragColor = vec4(clamp(c, 0.0, 1.0) * alpha, alpha);
}
