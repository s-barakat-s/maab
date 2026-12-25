#version 460 core
#include <flutter/runtime_effect.glsl>
precision highp float;

// The moon, lit by the sun from the side of its phase. One picture of the full
// moon serves every night of the month, every size and both themes.
uniform float uDiameter; // size on the canvas, design units
uniform float uPx;       // device pixels per design unit
uniform vec2 uSun;       // direction of the sun: right, towards the viewer
uniform float uSoft;     // width of the edge between light and shade
uniform float uTone;     // 0 the picture's own colours .. 1 the three tones below
uniform float uLift;     // how far a thin moon is lifted towards white
uniform vec3 uLow;
uniform vec3 uMid;
uniform vec3 uHigh;
uniform vec4 uShade;     // the part in shade: colour, opacity
uniform sampler2D uMoon;

out vec4 fragColor;

void main() {
  vec2 p = FlutterFragCoord().xy / uDiameter * 2.0 - 1.0;
  float r = length(p);
  float edge = clamp((1.0 - r) * uDiameter * 0.5 * uPx + 0.5, 0.0, 1.0);
  if (edge <= 0.0) {
    fragColor = vec4(0.0);
    return;
  }

  vec3 c = texture(uMoon, p * 0.496 + 0.5).rgb;
  float l = dot(c, vec3(0.30, 0.59, 0.11));
  vec3 toned = l < 0.5 ? mix(uLow, uMid, smoothstep(0.12, 0.5, l))
                       : mix(uMid, uHigh, smoothstep(0.5, 0.96, l));
  c = mix(c, toned, uTone);

  float z = sqrt(max(0.0, 1.0 - r * r));
  float full = smoothstep(0.82, 1.0, uSun.y);
  float lit = mix(smoothstep(-0.03, uSoft, p.x * uSun.x + z * uSun.y), 1.0, full);
  c = mix(c, uHigh, uLift * (1.0 - smoothstep(-0.2, 0.9, uSun.y)));

  // By day the dark side is not black: the seas still show through it.
  vec3 shade = mix(uShade.rgb, c, mix(0.07, 0.30, uTone));
  float a = mix(uShade.a, 1.0, lit) * edge;
  fragColor = vec4(mix(shade, c, lit) * a, a);
}
