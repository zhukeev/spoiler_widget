part of 'spoiler_configs.dart';

/// Generates the list of float uniforms passed to a fragment shader.
typedef ShaderCallback =
    List<double> Function(
      Rect rect,
      double time,
      double seed,
      Offset fadeCenter,
      bool isFading,
      double fadeRadius,
      SpoilerConfig config,
    );

/// Describes a fragment shader and how to build its uniform values.
@immutable
class ShaderConfig {
  /// Path to a custom fragment shader asset (e.g. 'shaders/particles.frag').
  /// If provided, this shader replaces the default particle effect.
  final String? customShaderPath;

  /// Optional callback to generate shader uniforms for a given rect.
  ///
  /// This callback determines the list of float values passed to the shader
  /// for each rendered frame and particle rect.
  /// The [config] parameter provides access to the current configuration.
  final ShaderCallback? onGetShaderUniforms;

  /// Whether the shader declares a `uSprite` sampler that the particle
  /// sprite texture should be bound to — only the bundled `particles.frag`
  /// family does.
  ///
  /// `null` (default) infers it from [customShaderPath]: only a file named
  /// exactly `particles.frag` is treated as sprite-capable. Set explicitly
  /// for a renamed copy of the particle shader, or `false` for a
  /// particles-style shader with no sampler (e.g. a procedural variant for
  /// platforms where runtime-effect samplers are unsupported).
  final bool? usesSpriteSampler;

  const ShaderConfig({
    required this.onGetShaderUniforms,
    required this.customShaderPath,
    this.usesSpriteSampler,
  });

  /// No shader: the spoiler draws CPU particles.
  ///
  /// The same as leaving [SpoilerConfig.shaderConfig] null, except under a
  /// `SpoilerTheme` that sets a shader: null takes the theme's shader, this
  /// keeps particles.
  static const ShaderConfig none = ShaderConfig(
    customShaderPath: null,
    onGetShaderUniforms: null,
  );

  /// Shared uniform prefix: uResolution, uTime, uRect, uSeed, uColor.
  /// Every built-in shader declares these first, in this order.
  static List<double> _coreUniforms(
    Rect rect,
    double time,
    double seed,
    SpoilerConfig config,
  ) {
    return [
      // 1. uResolution
      rect.width,
      rect.height,
      // 2. uTime
      time,
      // 3. uRect
      rect.left,
      rect.top,
      rect.width,
      rect.height,
      // 4. uSeed
      seed,
      // 5. uColor
      config.particleConfig.color.r,
      config.particleConfig.color.g,
      config.particleConfig.color.b,
    ];
  }

  /// Shared suffix: uDensity, uSize, uSpeed, uFadeCenter, uFadeRadius,
  /// uIsFading, uEdgeThickness — the tail shared by all built-in shaders.
  ///
  /// uEdgeThickness is [FadeConfig.edgeThickness] in px, unscaled: the
  /// cover shaders soften every box edge over that distance (bounded to a
  /// quarter of the box's short side), so a larger value fades a word-
  /// sized box out entirely.
  static List<double> _tailUniforms(
    Offset fadeOffset,
    bool isFading,
    double fadeRadius,
    SpoilerConfig config,
  ) {
    return [
      // 6. uDensity
      config.particleConfig.density,
      // 7. uSize
      config.particleConfig.maxParticleSize,
      // 8. uSpeed — unused by the cover shaders; kept for contract shape
      0.0,
      // 9. uFadeCenter
      fadeOffset.dx,
      fadeOffset.dy,
      // 10. uFadeRadius
      fadeRadius,
      // 11. uIsFading
      isFading ? 1.0 : 0.0,
      // 12. uEdgeThickness
      config.fadeConfig?.edgeThickness ?? 1.0,
    ];
  }

  static List<double> _baseUniforms(
    Rect rect,
    double time,
    double seed,
    Offset fadeOffset,
    bool isFading,
    double fadeRadius,
    SpoilerConfig config,
  ) {
    return [
      ..._coreUniforms(rect, time, seed, config),
      ..._tailUniforms(fadeOffset, isFading, fadeRadius, config),
    ];
  }

  /// Uniforms for the bundled particle shaders (`particles.frag` /
  /// `particles_nosprite.frag`). Density is specks-per-px², speed is
  /// px/s, and the fade uniforms carry the hidden-circle sweep — the
  /// same center/radius driving the child clip.
  ///
  /// The trailing attractor/ripple floats are placeholders — the callback
  /// can't see per-frame state, so `ShaderSpoilerDrawer` patches them in
  /// place before upload.
  static List<double> _particleUniforms(
    Rect rect,
    double time,
    double seed,
    Offset fadeOffset,
    bool isFading,
    double fadeRadius,
    SpoilerConfig config,
  ) {
    final particleConfig = config.particleConfig;
    return [
      ..._coreUniforms(rect, time, seed, config),
      // uDensity — specks per px²
      particleConfig.density,
      // uSize — speck diameter px
      particleConfig.maxParticleSize,
      // uSpeed — max drift px/s
      particleConfig.maxDriftSpeed,
      // uFadeCenter — hidden-circle center
      fadeOffset.dx,
      fadeOffset.dy,
      // uFadeRadius — hidden-circle radius
      fadeRadius,
      // uIsFading
      isFading ? 1.0 : 0.0,
      // uEdgeThickness
      config.fadeConfig?.edgeThickness ?? 1.0,
      // uLifetime — speck lifetime seconds
      particleConfig.lifetime,
      // uUseSprite — 1 when the sprite is bound (see bindsSpriteSampler)
      (config.shaderConfig?.bindsSpriteSampler ?? false) ? 1.0 : 0.0,
      // uAttractor — patched per frame by ShaderSpoilerDrawer
      0.0,
      0.0,
      0.0,
      0.0,
      // uRippleSpeed / uRippleWidth / uRippleStrength — static config
      particleConfig.rippleSpeed,
      particleConfig.rippleWidth,
      particleConfig.rippleStrength,
      // uRipple0..2 — per-slot state patched per frame (3 slots × 4)
      0.0, 0.0, 0.0, 0.0,
      0.0, 0.0, 0.0, 0.0,
      0.0, 0.0, 0.0, 0.0,
    ];
  }

  /// Uniforms for the bundled sequin shader (`sequins.frag`): density is
  /// the 0..1 share of the densest packing, size is the disc diameter at
  /// the focal plane and speed the fall speed there in px/s. The fade
  /// uniforms carry the hidden-circle sweep, like the particle shaders.
  ///
  /// The trailing ripple slots are placeholders — the callback can't see
  /// per-frame state, so `ShaderSpoilerDrawer` patches them in place
  /// before upload.
  static List<double> _sequinUniforms(
    Rect rect,
    double time,
    double seed,
    Offset fadeOffset,
    bool isFading,
    double fadeRadius,
    SpoilerConfig config,
  ) {
    final particleConfig = config.particleConfig;
    return [
      ..._coreUniforms(rect, time, seed, config),
      // uDensity — 0..1, share of the densest packing
      particleConfig.density.clamp(0.0, 1.0),
      // uSize — disc diameter at the focal plane, px
      particleConfig.maxParticleSize,
      // uSpeed — fall speed at the focal plane, px/s
      particleConfig.maxDriftSpeed,
      // uFadeCenter — hidden-circle center
      fadeOffset.dx,
      fadeOffset.dy,
      // uFadeRadius — hidden-circle radius
      fadeRadius,
      // uIsFading
      isFading ? 1.0 : 0.0,
      // uEdgeThickness
      config.fadeConfig?.edgeThickness ?? 1.0,
      // uRippleSpeed / uRippleWidth / uRippleStrength — static config
      particleConfig.rippleSpeed,
      particleConfig.rippleWidth,
      particleConfig.rippleStrength,
      // uRipple0..2 — per-slot state patched per frame (3 slots × 4)
      0.0, 0.0, 0.0, 0.0,
      0.0, 0.0, 0.0, 0.0,
      0.0, 0.0, 0.0, 0.0,
    ];
  }

  /// Default particle shader with sprite support.
  ///
  /// [customShaderPath] overrides the bundled asset path — useful for a
  /// modified copy of `particles.frag`. When null, debug builds default to
  /// the bundled sampler-free variant `particles_nosprite.frag`: runtime-
  /// effect samplers are unsupported in Impeller's interpreter runtime
  /// stage, which iOS uses for every debug build — on-device debug included
  /// (it runs the simarm64 engine flavor). Profile/release builds on real
  /// devices use the Metal runtime stage and get `particles.frag`.
  /// [usesSpriteSampler] controls sprite-texture binding explicitly; leave
  /// it null to infer it from the shader filename.
  factory ShaderConfig.particles({
    String? customShaderPath,
    bool? usesSpriteSampler,
  }) => ShaderConfig(
    customShaderPath:
        customShaderPath ??
        (kDebugMode
            ? 'packages/spoiler_widget/shaders/particles_nosprite.frag'
            : 'packages/spoiler_widget/shaders/particles.frag'),
    usesSpriteSampler: usesSpriteSampler,
    onGetShaderUniforms: _particleUniforms,
  );

  /// 3D sequin field: flat discs tumbling through depth under one light —
  /// lit faces, shadowed faces, four-point glints and out-of-focus bokeh.
  ///
  /// Fully procedural (no sampler), so the same asset runs in debug and
  /// release on every platform. It reads [ParticleConfig] at a larger
  /// scale than dust — pair it with [ParticleConfig.sequins], which
  /// carries matching defaults.
  factory ShaderConfig.sequins() => const ShaderConfig(
    customShaderPath: 'packages/spoiler_widget/shaders/sequins.frag',
    onGetShaderUniforms: _sequinUniforms,
  );

  /// Soft bokeh-style blur cover shader.
  factory ShaderConfig.bokehCover() => const ShaderConfig(
    customShaderPath: 'packages/spoiler_widget/shaders/bokeh_cover.frag',
    onGetShaderUniforms: _baseUniforms,
  );

  /// Liquid Metal (CC0) warped FBM shader.
  factory ShaderConfig.liquidMetal() => const ShaderConfig(
    customShaderPath: 'packages/spoiler_widget/shaders/liquid_metal.frag',
    onGetShaderUniforms: _baseUniforms,
  );

  /// Glitch stripes with RGB splits.
  factory ShaderConfig.glitchStripes() => const ShaderConfig(
    customShaderPath: 'packages/spoiler_widget/shaders/glitch_stripes.frag',
    onGetShaderUniforms: _baseUniforms,
  );

  /// Pixelated mosaic censor blocks.
  factory ShaderConfig.mosaicCensor() => const ShaderConfig(
    customShaderPath: 'packages/spoiler_widget/shaders/mosaic_censor.frag',
    onGetShaderUniforms: _baseUniforms,
  );

  /// Liquid Spectrum (HSV FBM) shader.
  factory ShaderConfig.liquidSpectrum() => const ShaderConfig(
    customShaderPath: 'packages/spoiler_widget/shaders/liquid_spectrum.frag',
    onGetShaderUniforms: _baseUniforms,
  );

  /// Rib lighting for the fluted glass cover: a thin light line at each
  /// rib's left edge and a soft shadow on its right third, [ribWidth]
  /// logical pixels apart. A mostly transparent layer — pair it with a
  /// refraction or blur filter, as `WidgetSpoilerConfig.flutedGlass` does.
  /// Static: it draws the same image every frame.
  factory ShaderConfig.flutedRibs({double ribWidth = 14}) => ShaderConfig(
    customShaderPath: 'packages/spoiler_widget/shaders/fluted_ribs.frag',
    onGetShaderUniforms: _ribUniforms(ribWidth),
  );

  /// One uniform callback per rib width, so configs with equal widths
  /// compare equal (callbacks compare by identity).
  static final Map<double, ShaderCallback> _ribCallbacks = {};

  static ShaderCallback _ribUniforms(double ribWidth) =>
      _ribCallbacks[ribWidth] ??=
          (rect, time, seed, fadeOffset, isFading, fadeRadius, config) => [
            ..._baseUniforms(
              rect,
              time,
              seed,
              fadeOffset,
              isFading,
              fadeRadius,
              config,
            ),
            // uRibWidth — logical px
            ribWidth,
          ];

  /// Loads and compiles the shaders of [configs] ahead of time; omit
  /// [configs] for every bundled shader.
  ///
  /// A shader is loaded when the first spoiler that uses it appears, so
  /// that spoiler shows the particle effect for a frame or two before its
  /// shader takes over, and on the web the first frame that draws a
  /// shader also compiles it (tens of milliseconds in CanvasKit). Call
  /// this at startup, or before a screen with shader spoilers, and every
  /// spoiler starts on its shader:
  ///
  /// ```dart
  /// await ShaderConfig.precache([ShaderConfig.sequins()]);
  /// ```
  ///
  /// Spoilers after the first one of a shader start on it either way, as
  /// a loaded shader is kept for the app's lifetime. A shader that fails
  /// to load is skipped; the spoilers that use it fall back to particles
  /// as before.
  static Future<void> precache([Iterable<ShaderConfig>? configs]) async {
    final all =
        configs ??
        [
          ShaderConfig.particles(),
          ShaderConfig.sequins(),
          ShaderConfig.bokehCover(),
          ShaderConfig.liquidMetal(),
          ShaderConfig.glitchStripes(),
          ShaderConfig.mosaicCensor(),
          ShaderConfig.liquidSpectrum(),
          ShaderConfig.flutedRibs(),
        ];
    await Future.wait([
      for (final config in all)
        if (config.customShaderPath case final path?)
          SpoilerShaderRenderer.warmUp(
            path,
            usesSampler: config.bindsSpriteSampler,
          ),
    ]);
  }

  @override
  int get hashCode =>
      Object.hash(customShaderPath, onGetShaderUniforms, usesSpriteSampler);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ShaderConfig &&
          customShaderPath == other.customShaderPath &&
          onGetShaderUniforms == other.onGetShaderUniforms &&
          usesSpriteSampler == other.usesSpriteSampler;
}

/// Package-internal facts about a [ShaderConfig] — hidden from the public
/// API by the `spoiler_widget.dart` barrel.
extension ShaderConfigInternals on ShaderConfig {
  /// The file name of [customShaderPath], or null without one.
  String? get _fileName => customShaderPath?.split('/').last;

  /// Whether the particle sprite texture is bound to this shader's first
  /// sampler and `uUseSprite` is set: [usesSpriteSampler] when given,
  /// else whether the file is named exactly `particles.frag`.
  bool get bindsSpriteSampler =>
      usesSpriteSampler ?? _fileName == 'particles.frag';

  /// Whether this shader takes the particle-shader uniform layout — the
  /// trailing `uAttractor`/`uRipple` blocks the drawer patches per frame,
  /// and specks kept [FadeConfig.padding] inside each box.
  ///
  /// True for [ShaderConfig.particles] whatever its [customShaderPath]
  /// (the uniforms come from the particle builder), and for a sprite
  /// sampler shader ([usesSpriteSampler]); otherwise inferred from the
  /// bundled file names `particles.frag` / `particles_nosprite.frag`.
  bool get usesParticleUniforms {
    if (onGetShaderUniforms == ShaderConfig._particleUniforms ||
        usesSpriteSampler == true) {
      return true;
    }
    final name = _fileName;
    return name == 'particles.frag' || name == 'particles_nosprite.frag';
  }
}
