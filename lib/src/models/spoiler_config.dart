part of 'spoiler_configs.dart';

/// Configuration for the spoiler effect.
///
/// This class defines the behavior and appearance of the spoiler animation,
/// including particle properties, fade effects, and gesture interactions.
@immutable
class SpoilerConfig {
  /// Controls whether the spoiler effect is active.
  final bool isEnabled;

  /// Determines whether user gestures can be used to reveal the spoiler.
  final bool enableGestureReveal;

  /// Optional configuration for applying a custom mask to the spoiler.
  final SpoilerMask? maskConfig;

  /// Optional callback that is invoked when the visibility of the spoiler changes.
  final ValueChanged<bool>? onSpoilerVisibilityChanged;

  /// Optional configuration for applying a custom shader to the spoiler.
  final ShaderConfig? shaderConfig;

  /// Particle configuration.
  final ParticleConfig particleConfig;

  /// Fade configuration.
  final FadeConfig? fadeConfig;

  /// Interaction and lifecycle behavior — reveal gesture, auto-hide,
  /// reduce-motion handling and power saving.
  final SpoilerBehavior behavior;

  /// Called whenever the spoiler moves between [SpoilerPhase]s — on
  /// taps, programmatic changes and automatic re-hides alike. Use it to
  /// react to the *end* of a transition ([SpoilerPhase.revealed],
  /// [SpoilerPhase.hidden]); [onSpoilerVisibilityChanged] only reports
  /// the moment a gesture starts one.
  final ValueChanged<SpoilerPhase>? onPhaseChanged;

  /// The fade a config gets when none is passed: a soft circle that
  /// grows from the tap.
  static const FadeConfig defaultFadeConfig = _defaultFadeConfig;

  static const FadeConfig _defaultFadeConfig = FadeConfig(
    padding: 3.0,
    edgeThickness: 20.0,
  );

  /// Constructor for the SpoilerConfig class.
  ///
  /// [fadeConfig] defaults to a standard soft fade — pass null explicitly
  /// for instant (unfaded) toggles.
  SpoilerConfig({
    required this.isEnabled,
    required this.enableGestureReveal,
    ParticleConfig? particleConfig,
    this.fadeConfig = _defaultFadeConfig,
    this.maskConfig,
    this.onSpoilerVisibilityChanged,
    this.shaderConfig,
    this.behavior = const SpoilerBehavior(),
    this.onPhaseChanged,
  }) : particleConfig = particleConfig ?? ParticleConfig.defaultConfig();

  /// Returns a default configuration for the spoiler effect.
  ///
  /// This provides a balanced set of default values suitable for most cases.
  factory SpoilerConfig.defaultConfig() => SpoilerConfig(
    isEnabled: true,
    enableGestureReveal: true,
    particleConfig: ParticleConfig.defaultConfig(),
    fadeConfig: _defaultFadeConfig,
  );

  /// Returns a copy with the given fields replaced.
  ///
  /// The nullable fields [fadeConfig], [maskConfig] and [shaderConfig]
  /// distinguish "omitted" from null: omitting one keeps the current
  /// value, passing null clears it (`copyWith(fadeConfig: null)` turns
  /// the fade off).
  SpoilerConfig copyWith({
    bool? isEnabled,
    bool? enableGestureReveal,
    ParticleConfig? particleConfig,
    Object? fadeConfig = spoilerConfigUnset,
    Object? maskConfig = spoilerConfigUnset,
    ValueChanged<bool>? onSpoilerVisibilityChanged,
    Object? shaderConfig = spoilerConfigUnset,
    SpoilerBehavior? behavior,
    ValueChanged<SpoilerPhase>? onPhaseChanged,
  }) {
    return SpoilerConfig(
      isEnabled: isEnabled ?? this.isEnabled,
      enableGestureReveal: enableGestureReveal ?? this.enableGestureReveal,
      particleConfig: particleConfig ?? this.particleConfig,
      fadeConfig: identical(fadeConfig, spoilerConfigUnset)
          ? this.fadeConfig
          : fadeConfig as FadeConfig?,
      maskConfig: identical(maskConfig, spoilerConfigUnset)
          ? this.maskConfig
          : maskConfig as SpoilerMask?,
      onSpoilerVisibilityChanged:
          onSpoilerVisibilityChanged ?? this.onSpoilerVisibilityChanged,
      shaderConfig: identical(shaderConfig, spoilerConfigUnset)
          ? this.shaderConfig
          : shaderConfig as ShaderConfig?,
      behavior: behavior ?? this.behavior,
      onPhaseChanged: onPhaseChanged ?? this.onPhaseChanged,
    );
  }

  @override
  int get hashCode => Object.hash(
    isEnabled,
    enableGestureReveal,
    particleConfig,
    fadeConfig,
    maskConfig,
    onSpoilerVisibilityChanged,
    shaderConfig,
    behavior,
    onPhaseChanged,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpoilerConfig &&
          isEnabled == other.isEnabled &&
          enableGestureReveal == other.enableGestureReveal &&
          particleConfig == other.particleConfig &&
          fadeConfig == other.fadeConfig &&
          maskConfig == other.maskConfig &&
          onSpoilerVisibilityChanged == other.onSpoilerVisibilityChanged &&
          shaderConfig == other.shaderConfig &&
          behavior == other.behavior &&
          onPhaseChanged == other.onPhaseChanged;
}
