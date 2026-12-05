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

  static const FadeConfig _defaultFadeConfig = FadeConfig(
    padding: 3.0,
    edgeThickness: 20.0,
  );

  /// Constructor for the SpoilerConfig class.
  ///
  /// [fadeConfig] defaults to a standard soft fade — pass null explicitly
  /// for instant (unfaded) toggles. In copyWith, passing fadeConfig: null
  /// actively clears the fade (omitting it keeps the current value).
  SpoilerConfig({
    required this.isEnabled,
    required this.enableGestureReveal,
    ParticleConfig? particleConfig,
    this.fadeConfig = _defaultFadeConfig,
    this.maskConfig,
    this.onSpoilerVisibilityChanged,
    this.shaderConfig,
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

  SpoilerConfig copyWith({
    bool? isEnabled,
    bool? enableGestureReveal,
    ParticleConfig? particleConfig,
    Object? fadeConfig = spoilerConfigUnset,
    SpoilerMask? maskConfig,
    ValueChanged<bool>? onSpoilerVisibilityChanged,
    ShaderConfig? shaderConfig,
  }) {
    return SpoilerConfig(
      isEnabled: isEnabled ?? this.isEnabled,
      enableGestureReveal: enableGestureReveal ?? this.enableGestureReveal,
      particleConfig: particleConfig ?? this.particleConfig,
      fadeConfig: identical(fadeConfig, spoilerConfigUnset)
          ? this.fadeConfig
          : fadeConfig as FadeConfig?,
      maskConfig: maskConfig ?? this.maskConfig,
      onSpoilerVisibilityChanged:
          onSpoilerVisibilityChanged ?? this.onSpoilerVisibilityChanged,
      shaderConfig: shaderConfig ?? this.shaderConfig,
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
          shaderConfig == other.shaderConfig;
}
