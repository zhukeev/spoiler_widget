#version 460 core
precision highp float;

#include <flutter/runtime_effect.glsl>

// Sequin field — a pseudo-3D particle cover. Flat two-faced discs tumble
// through five depth layers under one directional light: the front face
// reads as the lit color, the back as a translucent shadow, so a disc
// flips between the two as it turns. Near layers fall out of focus into
// bokeh discs, and small discs that catch the light head-on throw a
// four-point glint. Fully procedural — no sampler, and the cost does not
// depend on the disc count.

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uRect;      // target rect we're rendering into
uniform float uSeed;     // per-rect randomization seed
uniform vec3 uColor;     // lit-face color
uniform float uDensity;  // discs per px^2, summed over all depth layers
uniform float uSize;     // disc diameter at the focal plane, px
uniform float uSpeed;    // fall speed at the focal plane, px/s

// Hidden-circle uniforms — the same center/radius driving the child clip.
uniform vec2 uFadeCenter;
uniform float uFadeRadius;
uniform float uIsFading;
uniform float uEdgeThickness;
uniform float uRippleSpeed;
uniform float uRippleWidth;
uniform float uRippleStrength;
// per-slot ripple state: xy = center, z = age seconds, w = active (0/1)
uniform vec4 uRipple0;
uniform vec4 uRipple1;
uniform vec4 uRipple2;

out vec4 fragColor;

const float kTau = 6.28318530718;

// Depth scale of the farthest layer and the growth per layer — layer 2
// lands on the focal plane (scale ~1).
const float kFarScale = 0.24;
const float kLayerGrowth = 2.05;

// sum over layers of exist / (scale * spread)^2 — converts uDensity into
// the cell-to-disc ratio (see layerSpread / layerExist).
const float kDensityNorm = 3.17;

// Closest packing of a full field, as the cell edge in disc diameters.
// Down to 2.6 a disc's glint fits its cell at full length; below that
// the glint shortens to the cell (see `room`) and neighbours start to
// overlap. 1.3 is where the densest layer covers the field — past it more
// density would add nothing but overdraw. Density saturates at
// kDensityNorm / (kRatioMin * size)^2, about 1.9 / size^2.
const float kRatioMin = 1.3;

// A text line is a strip a couple of discs high, and the field re-fits to
// it. The focal disc is capped to kStripFocal of the strip's height, so
// any configured size shows as discs. The cell grid packs kStripPack
// closer — the airy spacing of a full-screen field leaves a strip nearly
// empty. And the fall slows to kStripSpeed of the configured speed, and
// further as the disc shrinks: a disc that crosses a strip at full speed
// is gone before it reads as a disc.
const float kStripFocal = 0.40;
const float kStripPack = 0.33;
const float kStripRatioMin = 1.0;
const float kStripSpeed = 0.10;
// A strip has no room for half-measures: whatever is half there reads as
// dirt at this size. So its discs stay whole —
// * near the strip's edge a disc shrinks instead of fading out — to
//   kStripTaper of what would fit kStripFeather px short of the edge,
//   so discs never line up along that edge and trace it;
// * cells keep their discs apart (kStripJitter of the cell, 0.8 in a
//   full field), so neighbours rarely merge into a blob;
// * a shadowed face is kStripShade of the color, or for a saturated
//   color kStripTint of it and nearly opaque — a dark tone of the
//   sequin rather than a gray film over the backdrop.
const float kStripFeather = 1.5;
const float kStripTaper = 0.62;
const float kStripJitter = 0.45;
const float kStripShade = 0.17;
const float kStripTint = 0.42;

// Hash without sine (Dave Hoskins) — four stable values per cell.
vec4 hash42(vec2 p) {
    vec4 p4 = fract(vec4(p.xyxy) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
    p4 += dot(p4, p4.wzxy + 33.33);
    return fract((p4.xxyz + p4.yzzw) * p4.zywx);
}

// Far layers would otherwise drown the field in pin-prick specks (the
// cell grid scales with the disc size) — widen their grids.
float layerSpread(int li) {
    return li == 0 ? 2.2 : (li == 1 ? 1.45 : 1.0);
}

// Probability that a cell holds a disc.
float layerExist(int li) {
    return li == 0 ? 0.36 : (li == 1 ? 0.55 : (li == 2 ? 0.7 : (li == 3 ? 0.38 : 0.3)));
}

// ...and in a strip, where the layers that fit are few: the small discs
// carry the row, the focal ones stand out among them, and the defocused
// ones thin out so they don't smear it.
float layerExistStrip(int li) {
    return li == 0 ? 0.5 : (li == 1 ? 0.85 : (li == 2 ? 0.72 : (li == 3 ? 0.22 : 0.3)));
}

void main() {
    vec2 fragCoord = FlutterFragCoord().xy;
    vec2 p = fragCoord - uRect.xy;
    vec2 rectSize = uRect.zw;

    // hard clip — exactly like Canvas clipRect
    if (p.x < 0.0 || p.y < 0.0 || p.x > rectSize.x || p.y > rectSize.y) {
        fragColor = vec4(0.0);
        return;
    }

    // Hidden-circle cut — the field lives inside the same circle as the
    // clip, on the same pixel-exact edge.
    if (uIsFading > 0.5 && uFadeRadius > 0.0001 &&
        distance(fragCoord, uFadeCenter) > uFadeRadius) {
        fragColor = vec4(0.0);
        return;
    }

    float sizeSet = max(uSize, 1.0);
    float minDim = max(min(rectSize.x, rectSize.y), 1.0);
    float t = uTime;

    // A large rect is a window onto a wider field: discs slide in past
    // its edges. A text line is not — a disc or glow cut by the line box
    // draws that box, so in tight rects everything stays inside it.
    float tight = 1.0 - smoothstep(60.0, 160.0, minDim);
    // A text line proper is a strip — see kStripFocal.
    float strip = 1.0 - smoothstep(36.0, 96.0, minDim);

    // density -> cell edge in disc diameters. The floor keeps every
    // disc's body inside the 3x3 cell search — its edge is antialiased
    // over a pixel, which for discs of a pixel or two needs wider cells
    // (the 2.6 / size term). Glints shorten to the cell instead (see
    // `room`); a strip packs closer still.
    float airiness =
        sqrt(kDensityNorm / max(uDensity, 0.000001)) / sizeSet;
    float ratio = mix(
        clamp(airiness, max(kRatioMin, 2.6 / sizeSet), 14.0),
        clamp(airiness * kStripPack, kStripRatioMin, 14.0),
        strip);
    // A one-character run is narrower than its line is high. It keeps
    // most of the line's disc size rather than shrinking to dust, and
    // holds fewer discs — they all end up on its centre line.
    float stripRef = max(minDim, 0.6 * rectSize.y);
    float narrow = mix(
        1.0, clamp(rectSize.x / max(rectSize.y, 1.0), 0.4, 1.0), strip);
    float size = mix(sizeSet, min(sizeSet, kStripFocal * stripRef), strip);
    float speed = uSpeed * mix(1.0, kStripSpeed * size / sizeSet, strip);

    vec3 light = normalize(vec3(-0.55, -0.65, 0.5));
    // The shadowed face: a translucent dark tone of the color. In a
    // strip it leans to the color's own hue as the color saturates (see
    // kStripTint) — gold turns to bronze, not to gray.
    float cmax = max(uColor.r, max(uColor.g, uColor.b));
    float cmin = min(uColor.r, min(uColor.g, uColor.b));
    float chroma = strip * (cmax - cmin) / max(cmax, 0.001);
    vec3 shade =
        uColor * mix(mix(0.1, kStripShade, strip), kStripTint, chroma);
    float shadeGain = mix(0.6, 0.92, chroma);
    // Glints are light. A dark sequin color means a light backdrop, where
    // a whitened glint would only read as gray haze — so they fade out
    // with the color's brightness.
    float glintGain = smoothstep(
        0.25, 0.7, max(uColor.r, max(uColor.g, uColor.b)));
    vec3 hot = mix(uColor, vec3(1.0), 0.65 * glintGain);
    float edgeBand = max(uEdgeThickness, 1.0);

    // premultiplied accumulator, composited far to near
    vec4 acc = vec4(0.0);

    for (int li = 0; li < 5; li++) {
        float fl = float(li);
        float s = kFarScale * pow(kLayerGrowth, fl);
        float d = size * s;

        // Layers whose discs can't fit the rect (text lines) drop out.
        // In a strip every disc is held inside the rect anyway, so
        // larger ones may stay.
        float fit = 1.0 - smoothstep(
            mix(0.45, 0.9, strip), mix(0.9, 1.3, strip), d * 1.5 / minDim);
        if (fit <= 0.0) {
            continue;
        }

        // The near layers defocus: their blur has to stay inside the
        // 3x3 cell search however close a strip packs.
        float cell = max(
            d * ratio * layerSpread(li),
            d * (li == 3 ? 1.4 : (li == 4 ? 2.2 : 0.0)));
        float exist = mix(layerExist(li), layerExistStrip(li), strip) * narrow;
        vec2 lseed = vec2(uSeed) + fl * vec2(37.17, 91.31);

        // parallax: nearer layers fall faster
        float fall = speed * pow(s, 0.8);
        float qx = (p.x + 0.22 * fall * t) / cell;
        float colBase = floor(qx);

        for (int cx = -1; cx <= 1; cx++) {
            float col = colBase + float(cx);
            // each column falls at its own pace, from its own phase
            vec4 hc = hash42(vec2(col, fl * 13.7) + lseed);
            float qy = (p.y - fall * (0.75 + 0.5 * hc.x) * t) / cell +
                hc.y * 17.0;
            float rowBase = floor(qy);

            for (int cy = -1; cy <= 1; cy++) {
                float row = rowBase + float(cy);
                vec2 id = vec2(col, row);
                vec4 h1 = hash42(id + lseed);
                if (h1.z > exist) {
                    continue;
                }

                // disc center inside its cell, plus a gentle sway
                vec2 c = vec2(0.5) +
                    (h1.xy - 0.5) * mix(0.8, kStripJitter, strip);
                float swayPhase = fract(h1.x * 7.31 + h1.y * 3.17) * kTau;
                c.x += 0.06 * sin(t * (0.6 + h1.w) + swayPhase);
                vec2 delta = (vec2(qx, qy) - id - c) * cell;

                // per-disc depth inside the layer's slab
                float sp = s * (li == 4
                    ? mix(0.9, 1.7, h1.w) : mix(0.72, 1.4, h1.w));
                float r = 0.5 * size * sp;
                // circle of confusion: the focal slab stays crisp, only
                // the near side defocuses
                float coc = size * 0.45 * max(sp - 1.5, 0.0);
                // glints belong to the small discs — a big disc throwing
                // a star reads as a lens flare, not a sequin
                float glinty = 1.0 - smoothstep(1.1, 1.7, sp);
                // far discs are too small to read as shapes — they earn
                // their keep by sparkling harder
                float sparkle = 1.0 - smoothstep(0.6, 1.6, sp);
                float armReach = 4.1 + 1.2 * sparkle;
                // glint extent in disc radii — also its cull radius
                float glintReach = mix(1.0, armReach, glinty);
                float reach = max(r * glintReach, r + 2.0 * coc) + 1.0;
                if (dot(delta, delta) > reach * reach) {
                    continue;
                }

                vec2 center = p - delta;

                // discs soften toward the rect edge instead of being cut
                // — in a tight rect they fade in only once fully inside
                float edgeDist = min(
                    min(center.x, center.y),
                    min(rectSize.x - center.x, rectSize.y - center.y));
                float inset = tight * (r + coc);
                float span = min(max(r * 1.5 + 2.0, edgeBand),
                    minDim * mix(0.25, 0.12, tight));
                // ...and in a strip it shrinks to what fits instead: a
                // half-faded disc is a gray ghost, a small one is still
                // a sequin. It only fades once it is a speck.
                float fitScale = clamp(
                    kStripTaper * (edgeDist - kStripFeather) /
                        max(r + coc, 0.001),
                    0.0, 1.0);
                float edgeFade = mix(
                    smoothstep(inset, inset + span, edgeDist),
                    smoothstep(0.12, 0.4, fitScale),
                    strip) * fit;
                if (edgeFade <= 0.0) {
                    continue;
                }
                float shrink = mix(1.0, fitScale, strip);
                r *= shrink;
                coc *= shrink;

                // ripple shockwaves tip the discs they pass over
                float kick = 0.0;
                for (int ri = 0; ri < 3; ri++) {
                    vec4 rp = ri == 0 ? uRipple0 : (ri == 1 ? uRipple1 : uRipple2);
                    if (rp.w < 0.5) {
                        continue;
                    }
                    float bandWidth = max(uRippleWidth, 1.0) * 1.5;
                    float band = abs(
                        distance(center, rp.xy - uRect.xy) -
                        rp.z * uRippleSpeed);
                    if (band < bandWidth) {
                        kick = max(kick, (1.0 - band / bandWidth) *
                            clamp(1.0 - rp.z / 1.4, 0.0, 1.0));
                    }
                }
                kick = min(kick * uRippleStrength, 1.5);

                // tumble: fast tilt about a slowly precessing axis
                vec4 h2 = hash42(id + lseed + 71.7);
                // 0 in the focal slab, 1 for the nearest bokeh
                float nearness = smoothstep(1.4, 3.6, sp);
                float spin = mix(1.3, 3.6, h2.z) * (h2.w > 0.5 ? 1.0 : -1.0) *
                    mix(1.0, 0.45, nearness);
                // (the tilt lingers face-on and snaps through edge-on, so
                // discs read as discs rather than slivers)
                float tau = h2.x * kTau + t * spin + kick * 1.7;
                float theta = tau - 0.2 * sin(2.0 * tau);
                float phi = h2.y * kTau + t * mix(0.25, 1.1, h2.w);
                float ct = cos(theta);
                vec2 u = vec2(cos(phi), sin(phi));
                vec3 n = vec3(sin(theta) * u, ct);
                if (ct < 0.0) {
                    n = -n;
                }

                // Two-faced, like a real sequin: the front shows the lit
                // color, the back sits in shadow — so a disc flips
                // between the two as it turns, whatever its tilt. The
                // light then grades each face: `gloss` is how squarely
                // the visible face meets it.
                float flipBand = mix(0.1, 0.7, nearness);
                float front = smoothstep(
                    -flipBand, flipBand, ct + mix(-0.15, 0.5, h1.w));
                float dl = dot(n, light);
                float gloss = smoothstep(0.05, 0.7, dl);
                float lit = front * mix(0.4, 1.0, gloss);
                float dark = (1.0 - front) * mix(1.0, 0.55, gloss);
                float flash = pow(max(dl, 0.0), mix(14.0, 8.0, sparkle));
                flash = min(flash + kick * kick * 0.6, 1.0);

                // projected disc: an ellipse squashed along the tilt
                float thick = mix(0.14, 0.8, nearness);
                vec2 ab = vec2(
                    max(r * abs(ct), max(thick * r, 0.5)), r);
                vec2 local = vec2(dot(delta, u), dot(delta, vec2(-u.y, u.x)));
                // defocus widens the half-max contour and dilutes it
                vec2 abE = sqrt(ab * ab + coc * coc);
                float plateau = (ab.x * ab.y) / (abE.x * abE.y);
                float k0 = length(local / abE);
                float k1 = length(local / (abE * abE));
                float rEff = k1 > 0.000000001 ? k0 / k1 : min(abE.x, abE.y);
                float sd = (k0 - 1.0) * rEff;
                float soft = 0.9 + 0.22 * min(coc, 0.5 * (ab.x + ab.y));
                float edge = smoothstep(soft, -soft, sd);

                // near bokeh stays airy
                float airy = mix(1.0, 0.6, smoothstep(1.4, 4.0, sp));
                float litA = min(lit * (1.0 + 4.0 * flash) * plateau, 1.0) *
                    edge * airy * edgeFade;
                // a defocused shadow is a smudge, not a sequin — let it go
                float shadeA = shadeGain * dark * plateau *
                    (1.0 - 0.75 * smoothstep(1.1, 2.4, sp)) *
                    edge * airy * edgeFade;
                vec4 src = vec4(
                    mix(uColor, hot, flash) * litA + shade * shadeA,
                    litA + shadeA);
                acc = src + acc * (1.0 - src.a);

                // glint: halo + four-point star on in-focus discs
                float starI =
                    (0.45 * lit * sparkle + flash * glinty) * glintGain;
                float haloI = ((0.2 + 0.35 * sparkle) * lit + 0.9 * flash) *
                    glinty * glintGain * mix(1.0, 0.85, strip);
                // in a tight rect the glint shrinks to the room around
                // its disc, so its glow never reaches the rect edge — in
                // a strip it ends where the discs do
                float room = mix(
                    1.0,
                    clamp(
                        (edgeDist - kStripFeather * strip) /
                            (mix(0.9, 1.0, strip) * r * glintReach),
                        0.0, 1.0),
                    tight);
                // ...and never outgrows the 3x3 cell search, however
                // close the cells pack (a strip, or a dense field)
                room = min(room, 1.03 * cell / (r * glintReach));
                if (haloI > 0.01 && room > 0.02) {
                    float rg = r * room;
                    vec2 ad = abs(delta);
                    float len = rg * (armReach - 1.6 * (1.0 - flash));
                    float wid = max(0.12 * rg, 0.5);
                    vec2 arm = max(vec2(0.0), 1.0 - ad / len);
                    arm = arm * arm * arm;
                    vec2 thin = exp(-(ad.yx * ad.yx) / (wid * wid));
                    float star = arm.x * thin.x + arm.y * thin.y;
                    float glow = exp(
                        -dot(delta, delta) /
                            (rg * rg * (2.6 + 3.6 * sparkle)));
                    // fades out before the cull radius, so a partly
                    // glinting disc never shows the cull as a rim
                    float window = 1.0 - smoothstep(
                        0.55, 1.0, length(delta) / (rg * glintReach));
                    float g = min(
                        (starI * star + haloI * 0.8 * glow) *
                            window * edgeFade * smoothstep(0.0, 0.3, room),
                        1.0);
                    acc = vec4(hot * g, g) + acc * (1.0 - g);
                }
            }
        }
    }

    // Halos and bokeh reach past their disc's own edge fade — feather
    // the last few pixels so the rect clip never cuts them hard. (A
    // strip's discs already stop kStripFeather short of the edge.)
    float pixelEdge = min(
        min(p.x, p.y), min(rectSize.x - p.x, rectSize.y - p.y));
    acc *= smoothstep(
        0.0,
        mix(clamp(minDim * 0.15, 1.0, 5.0), kStripFeather, strip),
        pixelEdge);

    // prevent the compiler dropping uniforms
    float keepAlive = step(0.0, uResolution.x + uResolution.y);
    fragColor = acc * keepAlive;
}
