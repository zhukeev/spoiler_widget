#version 460 core
precision highp float;

#include <flutter/runtime_effect.glsl>

// uniforms coming from Flutter
uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uRect;      // target rect we're rendering into
uniform float uSeed;     // randomization seed
uniform vec3 uColor;     // base particle color
uniform float uDensity;  // specks per px^2 (dust ~0.35)
uniform float uSize;     // speck diameter in px
uniform float uSpeed;    // max drift speed px/s

// Hidden-circle uniforms — the same center/radius driving the child
// clip, so the particle field and the mask share one circular front.
uniform vec2 uFadeCenter;
uniform float uFadeRadius;
uniform float uIsFading;
uniform float uEdgeThickness;
uniform float uLifetime;   // speck lifetime in seconds
uniform float uUseSprite;
// xy = attractor center, z = strength (0/1), w = radius
uniform vec4 uAttractor;
uniform float uRippleSpeed;
uniform float uRippleWidth;
uniform float uRippleStrength;
// per-slot ripple state: xy = center, z = age seconds, w = active (0/1)
uniform vec4 uRipple0;
uniform vec4 uRipple1;
uniform vec4 uRipple2;
uniform sampler2D uParticleTex;

out vec4 fragColor;

// ---------- Utils ----------

// simple hash for pseudo-random values per cell
vec2 hash2(vec2 p) {
    // works better across mobile GPUs
    vec3 p3 = fract(vec3(p.x, p.y, p.x) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

// Specks are born bright, hold for the first 75% of life, then fade
// linearly to zero over the final quarter.
float dustLifePulse(float progress) {
    return clamp((1.0 - progress) / 0.25, 0.0, 1.0);
}

// Folds a drift coordinate into [-range, range] with a triangle wave —
// the ballistic heading is preserved but the position stays inside the
// ±1-cell discovery window (a stateless shader cannot track particles
// that drift ~20px/s away from their spawn cell).
float foldAxis(float d, float range) {
    float period = range * 4.0;
    float m = mod(d + range, period);
    return m < range * 2.0 ? m - range : range * 3.0 - m;
}

void main() {
    // pixel coordinate in screen space
    vec2 fragCoord = FlutterFragCoord().xy;

    // convert to local coordinates inside provided rect
    vec2 localFragCoord = fragCoord - uRect.xy;

    // hard clip — exactly like Canvas clipRect. No early return: a
    // sampler alongside several returns in main() can fail to compile on
    // Windows (flutter/flutter#190809), so outside the rect the cell loop
    // is skipped and the empty accumulators write transparent.
    bool insideRect = localFragCoord.x >= 0.0 && localFragCoord.y >= 0.0 &&
        localFragCoord.x <= uRect.z && localFragCoord.y <= uRect.w;

    float baseRadiusPx = max(uSize * 0.5, 0.5);
    float boundaryFadePx = max(baseRadiusPx * 3.0, max(uEdgeThickness, 1.0));
    float density = max(uDensity, 0.0001);
    float lifetime = max(uLifetime, 0.05);

    // One speck per cell. Persistent brightness keeps ~90% of specks
    // visible, so emission runs below spawn density to match the
    // CPU backends' effective visible density (~half of nominal).
    const float kEmitterBoost = 0.4;
    float cellSpacing = inversesqrt(density * kEmitterBoost);

    // find which cell this fragment belongs to
    vec2 cellCoord = localFragCoord / cellSpacing;
    vec2 gridID = floor(cellCoord);

    // A fragment only searches its 3x3 neighbour cells, so a speck must
    // stay within one cell of its spawn cell, radius included: a spawn
    // offset in [0, 1) cell plus a displacement of at most
    // (cellSpacing - radius) per axis keeps the whole disc findable.
    // Drift folds inside it; attractor and ripple pushes are clamped to
    // it — past it the speck would be cut into a partial disc or vanish.
    float maxDisp = max(cellSpacing - baseRadiusPx, 0.0);

    // Fade/spot setup — spot center/radius are already in canvas space
    vec2 fadeCenterLocal = uFadeCenter - uRect.xy;
    bool fading = (uIsFading > 0.5) && (uFadeRadius > 0.0001);
    vec2 rectSize = uRect.zw;

    // accumulators for src-over blend model
    vec3 colorAccum = vec3(0.0);
    float alphaAccum = 0.0;

    if (insideRect) {
        // sample 3x3 neighbor cells — each may contribute one speck
        for(int y = -1; y <= 1; y++) {
            for(int x = -1; x <= 1; x++) {

                vec2 neighbor = vec2(float(x), float(y));
                vec2 cellID = gridID + neighbor;

                // random values per cell (stable across frames)
                vec2 rndPhase = hash2(cellID + vec2(uSeed));

                // fixed ballistic heading + speed drawn per speck-life
                vec2 dirSeed = hash2(cellID + uSeed + 13.37) * 2.0 - 1.0;
                float dirInvLen = inversesqrt(max(dot(dirSeed, dirSeed), 0.0001));
                vec2 vel = dirSeed * dirInvLen;
                float speed = hash2(cellID + uSeed + 91.7).x * uSpeed;

                // --- life cycle: staggered phase, fixed lifetime cycles ---
                float phaseSec = rndPhase.y * lifetime;
                float tShifted = uTime + phaseSec;
                float cycleIdx = floor(tShifted / lifetime);
                float timeInCycle = tShifted - cycleIdx * lifetime;
                float progress = timeInCycle / lifetime;

                // respawn position inside this cell each cycle
                vec2 rndPos = hash2(cellID + vec2(uSeed) + cycleIdx * 17.13);
                vec2 basePosPx = (cellID + rndPos) * cellSpacing;

                // ballistic drift — heading fixed, position confined to ~±1
                // cell by a triangle fold (see foldAxis)
                vec2 drift = vel * speed * timeInCycle;
                float range = max(maxDisp, 0.001);
                vec2 confined = vec2(
                    foldAxis(drift.x, range),
                    foldAxis(drift.y, range));
                vec2 particlePosPx = basePosPx + confined;

                // attractor — positional implosion approximation: pull the
                // speck toward the tap inside the radius window
                if (uAttractor.z > 0.001 && uAttractor.w > 0.0001) {
                    vec2 attrLocal = uAttractor.xy - uRect.xy;
                    vec2 toAttr = attrLocal - particlePosPx;
                    float adist = length(toAttr);
                    if (adist < uAttractor.w && adist > 0.0001) {
                        float aw = 1.0 - adist / uAttractor.w;
                        float shaped = aw * aw * (3.0 - 2.0 * aw);
                        particlePosPx += toAttr * (uAttractor.z * shaped * 0.35);
                    }
                }

                // ripple shockwaves — small outward displacement inside each
                // expanding ring band. Pure displacement, no amplification:
                // flash/swell amplify every speck in the band simultaneously
                // and the overlaps blend into a continuous white band.
                for (int r = 0; r < 3; r++) {
                    vec4 rp = r == 0 ? uRipple0 : (r == 1 ? uRipple1 : uRipple2);
                    if (rp.w < 0.5) continue;
                    vec2 ripLocal = rp.xy - uRect.xy;
                    vec2 ripVec = particlePosPx - ripLocal;
                    float ripDist = length(ripVec);
                    if (ripDist < 0.0001) continue;
                    float band = abs(ripDist - rp.z * uRippleSpeed);
                    if (band < uRippleWidth) {
                        float rfall = (1.0 - band / uRippleWidth) *
                            clamp(1.0 - rp.z / 1.4, 0.0, 1.0);
                        particlePosPx += normalize(ripVec) *
                            rfall * 6.0 * uRippleStrength;
                    }
                }

                // keep the displaced speck inside the searchable window
                particlePosPx = basePosPx + clamp(particlePosPx - basePosPx,
                    vec2(-maxDisp), vec2(maxDisp));

                // alpha = per-speck jitter + life pulse — specks live inside
                // the hidden circle, hard-culled at its edge (same boundary
                // as the clip — a soft feather reads as a second circle)
                float jitter = 0.7 + 0.3 * hash2(cellID + uSeed + 555.5).x;
                float alphaLife = clamp(
                    jitter * max(dustLifePulse(progress), 0.0), 0.0, 1.0);
                if (fading) {
                    float t = length(particlePosPx - fadeCenterLocal) /
                        uFadeRadius;
                    alphaLife *= step(t, 1.0);
                }
                if (alphaLife <= 0.0001) {
                    continue;
                }

                // boundary fade — specks soften at the rect edge
                float edgeDist = min(
                    min(particlePosPx.x, particlePosPx.y),
                    min(rectSize.x - particlePosPx.x, rectSize.y - particlePosPx.y));
                // constant speck size — scaling radius by edge distance
                // destroys thin regions (text strips are all-edge). Fade is
                // alpha-only, and the fade span caps at a quarter of the
                // smallest dimension so thin regions keep most of their area.
                // stochastic boundary fade — each speck gets its own zero
                // line and fade width, so specks dissolve at staggered depths
                // around the boundary instead of along one uniform curtain
                // line. High-jitter specks survive almost to the edge while
                // low-jitter ones fade out deeper inside; zero lines stay
                // inside the rect so nothing is cut mid-fade by the hard clip.
                float fadeSpan =
                    min(boundaryFadePx, min(rectSize.x, rectSize.y) * 0.25);
                float fadeJitter = hash2(cellID + uSeed + 55.5).x;
                float zeroLine = fadeSpan * 0.3 * (1.0 - fadeJitter);
                float fadeSpanSpeck = fadeSpan * (0.5 + fadeJitter);
                float edgeFade =
                    smoothstep(zeroLine, zeroLine + fadeSpanSpeck, edgeDist);
                float particleRadiusPx = baseRadiusPx;
                if (particleRadiusPx <= 0.0001) {
                    continue;
                }

                // grain intensity — speckle texture (or procedural fallback)
                vec2 diffPx = localFragCoord - particlePosPx;
                float intensity = 0.0;

                if(uUseSprite > 0.5) {
                    float invDiameter = 1.0 / max(particleRadiusPx * 2.0, 0.0001);
                    vec2 uv = diffPx * invDiameter + 0.5;
                    if(uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
                        continue;
                    }
                    intensity = texture(uParticleTex, uv).a;
                } else {
                    vec2 p = diffPx / max(particleRadiusPx, 0.0001);
                    float rNorm = length(p);
                    float disc = 1.0 - smoothstep(0.62, 1.0, rNorm);

                    // procedural grain — hashed noise cells inside the speck
                    float grain = hash2(
                        floor(diffPx * 2.0) + cellID * 3.7 + vec2(uSeed)).x;
                    intensity = disc * (0.85 + 0.15 * grain);
                }

                float candidateAlpha = min(intensity * alphaLife * edgeFade, 1.0);

                // classic src-over alpha blending
                colorAccum = colorAccum + uColor * candidateAlpha *
                    (1.0 - alphaAccum);
                alphaAccum = alphaAccum + candidateAlpha * (1.0 - alphaAccum);
            }
        }
    }

    float alpha = clamp(alphaAccum, 0.0, 1.0);

    // prevent compiler dropping uniforms
    float resSum = uResolution.x + uResolution.y + uUseSprite * 0.0 +
        uAttractor.w * 0.0;
    float resMultiplier = step(0.0, resSum);

    alpha *= resMultiplier;
    colorAccum *= resMultiplier;

    fragColor = vec4(colorAccum, alpha);
}
