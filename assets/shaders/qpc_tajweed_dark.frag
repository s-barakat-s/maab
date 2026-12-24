#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 u_size;
// The one Tajweed rule to keep lit, in the order of the guide, or -1 for all.
uniform float u_rule;
// 1 keeps the printed palette (light page), 0 uses the dark targets.
uniform float u_light;
uniform sampler2D u_texture;

out vec4 frag_color;

// Verified QPC V4 source families.
const vec3 source_blue = vec3(0.247059, 0.282353, 0.901961);
const vec3 source_green = vec3(0.035294, 0.690196, 0.000000);
const vec3 source_red = vec3(0.956863, 0.000000, 0.000000);
const vec3 source_deep_red = vec3(0.709804, 0.000000, 0.000000);
const vec3 source_gold = vec3(0.807843, 0.619608, 0.000000);
const vec3 source_orange = vec3(1.000000, 0.482353, 0.000000);
const vec3 source_cyan = vec3(0.184314, 0.678431, 1.000000);
const vec3 source_gray = vec3(0.631373, 0.647059, 0.647059);
// Only the ayah markers use these two.
const vec3 source_marker_teal = vec3(0.172549, 0.643137, 0.670588);
const vec3 source_marker_plate = vec3(0.847059, 0.913725, 0.847059);

// Centralized prototype dark-palette targets.
const vec3 dark_main_ink = vec3(0.949020, 0.937255, 0.850980);
const vec3 dark_red = vec3(1.000000, 0.482353, 0.470588);
const vec3 dark_green = vec3(0.458824, 0.847059, 0.603922);
const vec3 dark_blue = vec3(0.470588, 0.658824, 1.000000);
const vec3 dark_cyan = vec3(0.400000, 0.843137, 0.909804);
const vec3 dark_orange = vec3(0.952941, 0.721569, 0.356863);
const vec3 dark_deep_red = vec3(0.933333, 0.509804, 0.478431);
const vec3 dark_gold = vec3(0.901961, 0.796078, 0.450980);
const vec3 dark_marker = vec3(0.827451, 0.698039, 0.450980);
const vec3 dark_marker_plate = vec3(0.070588, 0.160784, 0.133333);
const vec3 dark_gray = vec3(0.553922, 0.603922, 0.576471);

bool within_family(vec3 color, vec3 source, float tolerance) {
  return distance(color, source) <= tolerance;
}

// Index of the rule a printed colour stands for, -1 when it stands for none.
float rule_of(vec3 color) {
  if (within_family(color, source_deep_red, 0.085)) {
    return 0.0;
  }
  if (within_family(color, source_red, 0.085)) {
    return 1.0;
  }
  if (within_family(color, source_orange, 0.085)) {
    return 2.0;
  }
  if (within_family(color, source_gold, 0.085)) {
    return 3.0;
  }
  if (within_family(color, source_green, 0.085)) {
    return 4.0;
  }
  if (within_family(color, source_cyan, 0.085)) {
    return 5.0;
  }
  if (within_family(color, source_blue, 0.085)) {
    return 6.0;
  }
  if (within_family(color, source_gray, 0.045)) {
    return 7.0;
  }
  return -1.0;
}

vec3 dark_target(float rule) {
  if (rule < 0.5) {
    return dark_deep_red;
  }
  if (rule < 1.5) {
    return dark_red;
  }
  if (rule < 2.5) {
    return dark_orange;
  }
  if (rule < 3.5) {
    return dark_gold;
  }
  if (rule < 4.5) {
    return dark_green;
  }
  if (rule < 5.5) {
    return dark_cyan;
  }
  if (rule < 6.5) {
    return dark_blue;
  }
  return dark_gray;
}

vec3 remap_palette(vec3 color, float rule) {
  if (rule > -0.5) {
    return dark_target(rule);
  }
  float maximum = max(color.r, max(color.g, color.b));
  float minimum = min(color.r, min(color.g, color.b));
  float chroma = maximum - minimum;

  if (maximum <= 0.12 && chroma <= 0.055) {
    return dark_main_ink;
  }
  if (within_family(color, source_marker_teal, 0.085)) {
    return dark_marker;
  }
  // The pink ornament of the marker and its shaded, outlined edges.
  if (color.g <= 0.12 && color.r > 0.1 &&
      abs(color.b - color.r * 0.5) <= 0.12) {
    return dark_marker;
  }
  // The number of the ayah on its pale plate, antialiased edges included.
  if (chroma <= 0.09) {
    float plate = clamp(color.g / source_marker_plate.g, 0.0, 1.0);
    return mix(dark_main_ink, dark_marker_plate, plate);
  }
  return color;
}

void main() {
  vec2 uv = FlutterFragCoord().xy / u_size;
  vec4 sampled = texture(u_texture, uv);
  if (sampled.a <= 0.0001) {
    frag_color = vec4(0.0);
    return;
  }

  // Flutter image textures are normally premultiplied. The guard also keeps
  // the classification correct if a backend exposes straight-alpha samples.
  float largest_rgb = max(sampled.r, max(sampled.g, sampled.b));
  bool premultiplied = largest_rgb <= sampled.a + 0.001;
  vec3 straight_rgb = premultiplied
      ? clamp(sampled.rgb / sampled.a, 0.0, 1.0)
      : sampled.rgb;
  float rule = rule_of(straight_rgb);
  vec3 remapped =
      u_light > 0.5 ? straight_rgb : remap_palette(straight_rgb, rule);

  // While one rule is being studied the rest of the page steps back.
  float coverage = sampled.a;
  if (u_rule > -0.5 && abs(rule - u_rule) > 0.5) {
    coverage *= 0.22;
  }

  // Re-premultiply after remapping so coverage and antialiased edges retain
  // the source alpha exactly, with no opaque fringe or color halo.
  frag_color = vec4(remapped * coverage, coverage);
}
