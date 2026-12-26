#include <flutter/runtime_effect.glsl>

precision highp float;

uniform vec2 u_size;
// The one Tajweed rule to keep lit, in the order of the guide, or -1 for all.
uniform float u_rule;
// 1 uses the light targets, 0 the dark ones.
uniform float u_light;
// While an ayah marker is drawn: the centre and radii of its plate in pixels.
// Zero radii mean ordinary text.
uniform vec4 u_marker;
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
const vec3 source_pink = vec3(1.000000, 0.000000, 0.501961);
const vec3 source_gray = vec3(0.631373, 0.647059, 0.647059);
// Only the ayah markers use these two, and the pink above.
const vec3 source_marker_teal = vec3(0.172549, 0.643137, 0.670588);
const vec3 source_marker_plate = vec3(0.847059, 0.913725, 0.847059);

// Centralized prototype dark-palette targets.
const vec3 dark_main_ink = vec3(0.949020, 0.937255, 0.850980);
const vec3 dark_red = vec3(1.000000, 0.545098, 0.470588);
const vec3 dark_green = vec3(0.458824, 0.847059, 0.603922);
const vec3 dark_blue = vec3(0.470588, 0.658824, 1.000000);
const vec3 dark_cyan = vec3(0.400000, 0.843137, 0.909804);
const vec3 dark_orange = vec3(1.000000, 0.647059, 0.321569);
const vec3 dark_deep_red = vec3(0.870588, 0.352941, 0.439216);
const vec3 dark_gold = vec3(0.886275, 0.823529, 0.494118);
const vec3 dark_marker = vec3(0.827451, 0.698039, 0.450980);
const vec3 dark_marker_line = vec3(0.662745, 0.549020, 0.333333);
const vec3 dark_marker_plate = vec3(0.078431, 0.156863, 0.121569);
const vec3 dark_marker_number = vec3(0.968627, 0.937255, 0.839216);
const vec3 dark_gray = vec3(0.553922, 0.603922, 0.576471);

// The printed inks are pure screen colours. On paper they are the same hues in
// calmer inks.
const vec3 light_red = vec3(0.776471, 0.180392, 0.156863);
const vec3 light_green = vec3(0.105882, 0.517647, 0.262745);
const vec3 light_blue = vec3(0.184314, 0.298039, 0.705882);
const vec3 light_cyan = vec3(0.074510, 0.517647, 0.721569);
const vec3 light_orange = vec3(0.796078, 0.407843, 0.062745);
const vec3 light_deep_red = vec3(0.525490, 0.094118, 0.133333);
const vec3 light_gold = vec3(0.635294, 0.478431, 0.062745);
const vec3 light_gray = vec3(0.631373, 0.611765, 0.564706);
const vec3 light_marker = vec3(0.705882, 0.529412, 0.184314);
const vec3 light_marker_gem = vec3(0.109804, 0.415686, 0.313725);

bool within_family(vec3 color, vec3 source, float tolerance) {
  return distance(color, source) <= tolerance;
}

// How far a colour is from a printed ink, whatever its brightness. Soft edges
// are quantized in the page images, so they are only near the ink they belong to.
float hue_distance(vec3 color, vec3 source) {
  return distance(
      color / max(color.r, max(color.g, color.b)),
      source / max(source.r, max(source.g, source.b)));
}

// Index of the rule a printed colour stands for, -1 when it stands for none,
// -2 for the pink ornament of the ayah marker.
float rule_of(vec3 color) {
  if (within_family(color, source_deep_red, 0.085)) {
    return 0.0;
  }
  if (within_family(color, source_gray, 0.045)) {
    return 7.0;
  }
  float maximum = max(color.r, max(color.g, color.b));
  float minimum = min(color.r, min(color.g, color.b));
  if (maximum <= 0.30 || maximum - minimum <= 0.13) {
    return -1.0;
  }
  float best = hue_distance(color, source_red);
  float rule = 1.0;
  float next = hue_distance(color, source_orange);
  if (next < best) { best = next; rule = 2.0; }
  next = hue_distance(color, source_gold);
  if (next < best) { best = next; rule = 3.0; }
  next = hue_distance(color, source_green);
  if (next < best) { best = next; rule = 4.0; }
  next = hue_distance(color, source_cyan);
  if (next < best) { best = next; rule = 5.0; }
  next = hue_distance(color, source_blue);
  if (next < best) { best = next; rule = 6.0; }
  next = hue_distance(color, source_pink);
  if (next < best) { best = next; rule = -2.0; }
  next = hue_distance(color, source_marker_teal);
  if (next < best) { best = next; rule = -1.0; }
  return rule;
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

vec3 light_target(float rule) {
  if (rule < 0.5) {
    return light_deep_red;
  }
  if (rule < 1.5) {
    return light_red;
  }
  if (rule < 2.5) {
    return light_orange;
  }
  if (rule < 3.5) {
    return light_gold;
  }
  if (rule < 4.5) {
    return light_green;
  }
  if (rule < 5.5) {
    return light_cyan;
  }
  if (rule < 6.5) {
    return light_blue;
  }
  return light_gray;
}

// An ayah marker: the ornament in gold, and a number that reads at once.
vec3 marker_palette(vec3 color, float inside) {
  float maximum = max(color.r, max(color.g, color.b));
  float chroma = maximum - min(color.r, min(color.g, color.b));
  bool light = u_light > 0.5;
  if (within_family(color, source_marker_teal, 0.12)) {
    return light ? light_marker_gem : dark_marker;
  }
  if (color.g <= 0.12 && color.r > 0.1 &&
      abs(color.b - color.r * 0.5) <= 0.12) {
    // Pink fades into the outline around it.
    return light ? light_marker * smoothstep(0.0, 0.9, color.r) : dark_marker;
  }
  if (light) {
    return chroma > 0.13 ? light_marker : color;
  }
  float plate = clamp(color.g / source_marker_plate.g, 0.0, 1.0);
  return mix(
      inside > 0.5 ? dark_marker_number : dark_marker_line,
      dark_marker_plate,
      plate);
}

vec3 remap_palette(vec3 color, float rule) {
  bool light = u_light > 0.5;
  if (rule > -0.5) {
    return light ? light_target(rule) : dark_target(rule);
  }
  if (rule < -1.5) {
    return light ? light_marker : dark_marker;
  }
  if (light) {
    return color;
  }
  // Everything else is ink, its soft edges included.
  return dark_main_ink;
}

void main() {
  vec2 position = FlutterFragCoord().xy;
  vec2 uv = position / u_size;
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
  vec3 remapped;
  vec2 offset = (position - u_marker.xy) / max(u_marker.zw, vec2(1.0));
  vec2 reach = offset / vec2(1.36, 1.95);
  if (u_marker.z > 0.5 && dot(reach, reach) <= 1.0) {
    rule = -1.0;
    remapped = marker_palette(
        straight_rgb, dot(offset, offset) < 0.62 ? 1.0 : 0.0);
  } else {
    remapped = remap_palette(straight_rgb, rule);
  }

  // While one rule is being studied the rest of the page steps back.
  float coverage = sampled.a;
  if (u_rule > -0.5 && abs(rule - u_rule) > 0.5) {
    coverage *= 0.22;
  }

  // Re-premultiply after remapping so coverage and antialiased edges retain
  // the source alpha exactly, with no opaque fringe or color halo.
  frag_color = vec4(remapped * coverage, coverage);
}
