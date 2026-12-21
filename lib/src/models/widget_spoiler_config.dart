import 'dart:ui';
import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';

/// Configuration for the widget-based spoiler effect.
///
/// This extends [SpoilerConfig] and adds additional properties specific to
/// widgets — the image filter that obscures the content before reveal.
@immutable
class WidgetSpoilerConfig extends SpoilerConfig {
  /// The image filter applied to the widget when the spoiler is active.
  ///
  /// This can be used to blur, pixelate, or otherwise obscure the content
  /// before it is revealed.
  final ImageFilter imageFilter;

  /// Creates a widget spoiler configuration with the specified parameters.
  WidgetSpoilerConfig({
    required this.imageFilter,
    super.isEnabled = true,
    super.enableGestureReveal = false,
    super.maskConfig,
    super.onSpoilerVisibilityChanged,
    super.shaderConfig,
    super.particleConfig,
    super.fadeConfig,
    super.behavior,
    super.onPhaseChanged,
  });

  /// A ready-made cover for photos and video thumbnails, the way
  /// messengers hide sensitive media: a heavy blur, a sparse field of
  /// bright specks, and a tap that reveals for good
  /// ([SpoilerRevealGesture.tapOnce]).
  ///
  /// ```dart
  /// SpoilerOverlay(
  ///   config: WidgetSpoilerConfig.media(),
  ///   child: Image.network(url),
  /// )
  /// ```
  factory WidgetSpoilerConfig.media({
    double blurSigma = 30,
    Color particleColor = const Color(0xFFFFFFFF),
    bool isEnabled = true,
    SpoilerRevealGesture revealGesture = SpoilerRevealGesture.tapOnce,
    Duration? autoHideAfter,
    ValueChanged<bool>? onSpoilerVisibilityChanged,
    ValueChanged<SpoilerPhase>? onPhaseChanged,
  }) => WidgetSpoilerConfig(
    imageFilter: ImageFilter.blur(
      sigmaX: blurSigma,
      sigmaY: blurSigma,
      // Clamp keeps the blur from pulling transparent pixels in at the
      // edges, which would show the media's outline through the cover.
      tileMode: TileMode.clamp,
    ),
    isEnabled: isEnabled,
    enableGestureReveal: true,
    particleConfig: ParticleConfig(
      density: 0.035,
      color: particleColor,
      maxParticleSize: 2.2,
    ),
    behavior: SpoilerBehavior(
      revealGesture: revealGesture,
      autoHideAfter: autoHideAfter,
    ),
    onSpoilerVisibilityChanged: onSpoilerVisibilityChanged,
    onPhaseChanged: onPhaseChanged,
  );

  /// Returns a default configuration for the widget spoiler effect.
  ///
  /// This includes a strong blur effect and other default settings.
  factory WidgetSpoilerConfig.defaultConfig() => WidgetSpoilerConfig(
    imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
  );

  /// Returns a copy with the given fields replaced.
  ///
  /// As with [SpoilerConfig.copyWith], passing null for [fadeConfig],
  /// [maskConfig] or [shaderConfig] clears the field; omitting it keeps
  /// the current value.
  @override
  WidgetSpoilerConfig copyWith({
    bool? isEnabled,
    bool? enableGestureReveal,
    Object? maskConfig = spoilerConfigUnset,
    ValueChanged<bool>? onSpoilerVisibilityChanged,
    Object? shaderConfig = spoilerConfigUnset,
    Object? fadeConfig = spoilerConfigUnset,
    ParticleConfig? particleConfig,
    ImageFilter? imageFilter,
    SpoilerBehavior? behavior,
    ValueChanged<SpoilerPhase>? onPhaseChanged,
  }) {
    return WidgetSpoilerConfig(
      imageFilter: imageFilter ?? this.imageFilter,
      shaderConfig: identical(shaderConfig, spoilerConfigUnset)
          ? this.shaderConfig
          : shaderConfig as ShaderConfig?,
      particleConfig: particleConfig ?? this.particleConfig,
      fadeConfig: identical(fadeConfig, spoilerConfigUnset)
          ? this.fadeConfig
          : fadeConfig as FadeConfig?,
      isEnabled: isEnabled ?? this.isEnabled,
      enableGestureReveal: enableGestureReveal ?? this.enableGestureReveal,
      maskConfig: identical(maskConfig, spoilerConfigUnset)
          ? this.maskConfig
          : maskConfig as SpoilerMask?,
      onSpoilerVisibilityChanged:
          onSpoilerVisibilityChanged ?? this.onSpoilerVisibilityChanged,
      behavior: behavior ?? this.behavior,
      onPhaseChanged: onPhaseChanged ?? this.onPhaseChanged,
    );
  }

  @override
  int get hashCode => Object.hash(
    imageFilter,
    particleConfig,
    fadeConfig,
    isEnabled,
    enableGestureReveal,
    maskConfig,
    onSpoilerVisibilityChanged,
    shaderConfig,
    behavior,
    onPhaseChanged,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WidgetSpoilerConfig &&
          imageFilter == other.imageFilter &&
          particleConfig == other.particleConfig &&
          fadeConfig == other.fadeConfig &&
          isEnabled == other.isEnabled &&
          enableGestureReveal == other.enableGestureReveal &&
          maskConfig == other.maskConfig &&
          onSpoilerVisibilityChanged == other.onSpoilerVisibilityChanged &&
          shaderConfig == other.shaderConfig &&
          behavior == other.behavior &&
          onPhaseChanged == other.onPhaseChanged;
}
