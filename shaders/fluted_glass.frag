#version 460 core
precision highp float;

#include <flutter/runtime_effect.glsl>

// Fluted (reeded) glass: an ImageFilter.shader that refracts the content
// behind it through vertical ribs. Each rib magnifies a narrow slice of
// content at its centre and shifts it sideways, softened by a vertically
// stretched frost, and is shaded light on the left, dark on the right.
// All lengths are physical pixels.

uniform vec2 uSize;        // filter input size (required first)
uniform vec2 uOrigin;      // widget top-left in input pixels
uniform float uRibWidth;   // rib width
uniform float uRefraction; // 0..1
uniform float uFrost;      // frost sample radius
uniform float uNotMetal;   // 0 where Impeller draws with Metal, else 1

uniform sampler2D uTexture;

out vec4 fragColor;

vec4 sampleAt(vec2 p) {
  vec2 uv = clamp(p, vec2(0.5), uSize - vec2(0.5)) / uSize;
  // Impeller's OpenGL ES backend stores the filter input bottom-up, up to
  // Flutter 3.44. From 3.35 it defines IMPELLER_TARGET_OPENGLES; versions
  // that need no flip any more add IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED.
  // 3.32 defines neither and builds OpenGL ES and Metal alike, so there
  // uNotMetal tells them apart.
#if defined(VULKAN) || defined(IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED)
  // top-down already
#elif defined(IMPELLER_TARGET_OPENGLES)
  uv.y = 1.0 - uv.y;
#else
  uv.y = mix(uv.y, 1.0 - uv.y, uNotMetal);
#endif
  return texture(uTexture, uv);
}

void main() {
  vec2 frag = FlutterFragCoord().xy;
  vec2 p = frag - uOrigin;
  float w = max(uRibWidth, 1.0);

  float rib = floor(p.x / w);
  float u = fract(p.x / w);
  float center = (rib + 0.5) * w;

  // Each rib is a cylindrical lens: it shows a narrow slice of the
  // content around its centre, magnified, compressed toward its edges,
  // and shifted sideways.
  float k = 1.0 + 3.5 * uRefraction;          // magnification
  float d = (u - 0.5) * 2.0;                   // -1..1 across the rib
  float lens = d * (1.0 + 0.35 * uRefraction * (d * d - 1.0));
  float sx = center + lens * 0.5 * w / k + uRefraction * 0.35 * w;

  // Frost: two rings of 8 samples around the refracted point, stretched
  // vertically so letter shapes lose their outline.
  vec2 q = vec2(sx, p.y) + uOrigin;
  vec2 r = vec2(uFrost * 0.5, uFrost * 2.5);
  vec4 color = sampleAt(q);
  for (int i = 0; i < 8; i++) {
    float a = float(i) * 0.78539816;
    vec2 dir = vec2(cos(a), sin(a));
    color += sampleAt(q + dir * r);
    color += sampleAt(q + vec2(-dir.y, dir.x) * r * 0.5);
  }
  color /= 17.0;

  color.rgb *= 1.0 + 0.10 * uRefraction * (0.5 - u) * 2.0;
  fragColor = color;

  // Keeps uNotMetal in the builds that don't read it: a stripped uniform
  // would make setting it an error.
  if (uNotMetal < -1.0) {
    fragColor = vec4(0.0);
  }
}
