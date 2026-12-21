#version 460 core
precision highp float;

#include <flutter/runtime_effect.glsl>

// Fluted (reeded) glass: an ImageFilter.shader that refracts the content
// behind it through vertical ribs. Each rib shows its strip of content
// squeezed toward the rib centre and shifted sideways, sampled with a
// small cross-shaped frost, and shaded light on the left, dark on the
// right. All lengths are physical pixels.

uniform vec2 uSize;        // filter input size (required first)
uniform vec2 uOrigin;      // widget top-left in input pixels
uniform float uRibWidth;   // rib width
uniform float uRefraction; // 0..1
uniform float uFrost;      // frost sample radius

uniform sampler2D uTexture;

out vec4 fragColor;

vec4 sampleAt(vec2 p) {
  return texture(uTexture, clamp(p, vec2(0.5), uSize - vec2(0.5)) / uSize);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 p = frag - uOrigin;
  float w = max(uRibWidth, 1.0);

  float rib = floor(p.x / w);
  float u = fract(p.x / w);
  float center = (rib + 0.5) * w;
  float sx = center + (p.x - center) / (1.0 + 1.5 * uRefraction) +
      uRefraction * 0.35 * w;

  vec2 q = vec2(sx, p.y) + uOrigin;
  vec4 color = sampleAt(q);
  color += sampleAt(q + vec2(uFrost, 0.0));
  color += sampleAt(q - vec2(uFrost, 0.0));
  color += sampleAt(q + vec2(0.0, uFrost));
  color += sampleAt(q - vec2(0.0, uFrost));
  color /= 5.0;

  color.rgb *= 1.0 + 0.10 * uRefraction * (0.5 - u) * 2.0;
  fragColor = color;
}
