import 'dart:ui';
import 'package:flutter/material.dart';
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
  });

  /// Returns a default configuration for the widget spoiler effect.
  ///
  /// This includes a strong blur effect and other default settings.
  factory WidgetSpoilerConfig.defaultConfig() => WidgetSpoilerConfig(
    imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
  );

  @override
  WidgetSpoilerConfig copyWith({
    bool? isEnabled,
    bool? enableGestureReveal,
    SpoilerMask? maskConfig,
    ValueChanged<bool>? onSpoilerVisibilityChanged,
    ShaderConfig? shaderConfig,
    Object? fadeConfig = spoilerConfigUnset,
    ParticleConfig? particleConfig,
    ImageFilter? imageFilter,
  }) {
    return WidgetSpoilerConfig(
      imageFilter: imageFilter ?? this.imageFilter,
      shaderConfig: shaderConfig ?? this.shaderConfig,
      particleConfig: particleConfig ?? this.particleConfig,
      fadeConfig: identical(fadeConfig, spoilerConfigUnset)
          ? this.fadeConfig
          : fadeConfig as FadeConfig?,
      isEnabled: isEnabled ?? this.isEnabled,
      enableGestureReveal: enableGestureReveal ?? this.enableGestureReveal,
      maskConfig: maskConfig ?? this.maskConfig,
      onSpoilerVisibilityChanged:
          onSpoilerVisibilityChanged ?? this.onSpoilerVisibilityChanged,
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
          shaderConfig == other.shaderConfig;
}
