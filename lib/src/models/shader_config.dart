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
  static List<double> _tailUniforms(
    Offset fadeOffset,
    bool isFading,
    double fadeRadius,
    SpoilerConfig config, {
    required bool scaleEdgeThickness,
    required bool clampDensity,
  }) {
    return [
      // 6. uDensity
      clampDensity
          ? config.particleConfig.density.clamp(0.0, 1.0)
          : config.particleConfig.density,
      // 7. uSize
      config.particleConfig.maxParticleSize,
      // 8. uSpeed
      config.particleConfig.speed,
      // 9. uFadeCenter
      fadeOffset.dx,
      fadeOffset.dy,
      // 10. uFadeRadius
      fadeRadius,
      // 11. uIsFading
      isFading ? 1.0 : 0.0,
      // 12. uEdgeThickness
      scaleEdgeThickness
          ? (config.fadeConfig?.edgeThickness ?? 1.0) * 10.0
          : (config.fadeConfig?.edgeThickness ?? 1.0),
    ];
  }

  static List<double> _particleUniforms(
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
      ..._tailUniforms(
        fadeOffset,
        isFading,
        fadeRadius,
        config,
        scaleEdgeThickness: false,
        clampDensity: true,
      ),
      // 13. uEnableWaves
      config.particleConfig.enableWaves ? 1.0 : 0.0,
      // 14. uMaxWaveRadius
      config.particleConfig.maxWaveRadius,
      // 15. uMaxWaveCount
      config.particleConfig.maxWaveCount.toDouble(),
      // 16. uShapeArea
      config.particleConfig.areaFactor,
      // 17. uUseSprite
      config.particleConfig.shapePreset?.path != null ? 1.0 : 0.0,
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
      ..._tailUniforms(
        fadeOffset,
        isFading,
        fadeRadius,
        config,
        scaleEdgeThickness: true,
        clampDensity: false,
      ),
    ];
  }

  /// Uniforms for the bundled dust shaders (`dust.frag` /
  /// `dust_nosprite.frag`). The tail diverges from [_tailUniforms]: dust
  /// density is specks-per-px² (not a 0..1 coverage fraction), speed is
  /// px/s, and the fade uniforms carry the *revealed spot* (the drawer
  /// passes `spotRadius` as `fadeRadius` for the dust preset).
  ///
  /// The last four floats are `uAttractor` placeholders — the callback
  /// can't see the per-frame attractor, so `ShaderSpoilerDrawer` patches
  /// them in place before upload.
  static List<double> _dustUniforms(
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
      particleConfig.dustDensity,
      // uSize — speck diameter px
      particleConfig.maxParticleSize,
      // uSpeed — max drift px/s
      particleConfig.dustMaxSpeed,
      // uFadeCenter — revealed-spot center
      fadeOffset.dx,
      fadeOffset.dy,
      // uFadeRadius — revealed-spot radius
      fadeRadius,
      // uIsFading
      isFading ? 1.0 : 0.0,
      // uEdgeThickness
      config.fadeConfig?.edgeThickness ?? 1.0,
      // uLifetime — speck lifetime seconds
      particleConfig.dustLifetime,
      // uUseSprite — 1 for the sampler variant, 0 for nosprite
      config.shaderConfig?.customShaderPath?.split('/').last == 'dust.frag'
          ? 1.0
          : 0.0,
      // uAttractor — patched per frame by ShaderSpoilerDrawer
      0.0,
      0.0,
      0.0,
      0.0,
      // uRippleSpeed / uRippleWidth / uRippleStrength — static config
      particleConfig.dustRippleSpeed,
      particleConfig.dustRippleWidth,
      particleConfig.dustRippleStrength,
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

  /// the reference-style ballistic dust shader.
  ///
  /// Same Impeller sampler rule as [ShaderConfig.particles]: debug builds
  /// default to the sampler-free `dust_nosprite.frag` (iOS debug runs the
  /// interpreter runtime stage), release builds get `dust.frag` with the
  /// speckle sprite bound as `uParticleTex`.
  factory ShaderConfig.dust({
    String? customShaderPath,
    bool? usesSpriteSampler,
  }) => ShaderConfig(
    customShaderPath:
        customShaderPath ??
        (kDebugMode
            ? 'packages/spoiler_widget/shaders/dust_nosprite.frag'
            : 'packages/spoiler_widget/shaders/dust.frag'),
    usesSpriteSampler: usesSpriteSampler,
    onGetShaderUniforms: _dustUniforms,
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
