#version 460 core
precision highp float;

#include <flutter/runtime_effect.glsl>

// Lighting layer for the fluted glass cover: per vertical rib a thin
// light line on the left edge and a soft shadow over the right third.
// Mostly transparent — the refraction (or the blur fallback) underneath
// does the hiding. Static: uTime is ignored.

uniform vec2  uResolution;
uniform float uTime;
uniform vec4  uRect;
uniform float uSeed;
uniform vec3  uColor;
uniform float uDensity;
uniform float uSize;
uniform float uSpeed;
uniform vec2  uFadeCenter;
uniform float uFadeRadius;
uniform float uIsFading;
uniform float uEdgeThickness;
uniform float uRibWidth;

out vec4 fragColor;

void main() {
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 local = fragCoord - uRect.xy;
  if (local.x < 0.0 || local.y < 0.0 || local.x > uRect.z || local.y > uRect.w) {
    fragColor = vec4(0.0);
    return;
  }

  float w = max(uRibWidth, 2.0);
  float x = mod(local.x, w);

  // Light line: 1 px at the rib's left edge.
  float light = 1.0 - smoothstep(0.0, 1.0, x);
  // Shadow: ramps in over the right third of the rib.
  float shadow = smoothstep(w * 0.66, w, x);

  float alpha = 1.0;
  if (uFadeRadius > 0.0001) {
    vec2 fadeCenterLocal = uFadeCenter - uRect.xy;
    float dist = length(local - fadeCenterLocal);
    alpha *= smoothstep(uFadeRadius - uEdgeThickness, uFadeRadius, dist);
  }

  float la = 0.18 * light * alpha;
  float sa = 0.16 * shadow * alpha * (1.0 - light);
  float a = la + sa;
  // Premultiplied: white light, black shadow.
  fragColor = vec4(vec3(la), a);

  float keepAlive = uResolution.x + uResolution.y + uTime +
      uSeed + uColor.r + uColor.g + uColor.b +
      uDensity + uSize + uSpeed + uIsFading;
  if (keepAlive < -1e30) {
    fragColor += vec4(keepAlive);
  }
}
