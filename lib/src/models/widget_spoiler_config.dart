import 'dart:ui';
import 'package:flutter/widgets.dart';
import 'package:spoiler_widget/src/models/fluted_glass.dart';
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

  /// Fluted glass parameters, set by [WidgetSpoilerConfig.flutedGlass].
  ///
  /// When set and the backend supports shader filters, the overlay
  /// refracts the content through the glass instead of applying
  /// [imageFilter], which stays the fallback (and the filter used while
  /// the shader loads).
  final FlutedGlass? flutedGlass;

  /// Creates a widget spoiler configuration with the specified parameters.
  WidgetSpoilerConfig({
    required this.imageFilter,
    this.flutedGlass,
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

  /// Fluted (reeded) glass: the content stays visible as shapes through
  /// vertical glass ribs, but cannot be read. A calm cover for balance
  /// cards, amounts and photos.
  ///
  /// ```dart
  /// SpoilerOverlay(
  ///   config: WidgetSpoilerConfig.flutedGlass(),
  ///   child: BalanceCard(),
  /// )
  /// ```
  ///
  /// On Impeller (iOS, modern Android) the ribs refract the real content;
  /// on Skia and the web the cover is a blur of [fallbackBlur] with the
  /// same rib lighting on top. Call [FlutedGlass.precache] before the
  /// screen so the refraction shows from the first frame instead of the
  /// blur. The glass does not animate: unless [behavior] sets its own
  /// [SpoilerBehavior.freezeAfter], the cover stops ticking as soon as it
  /// is hidden and still.
  factory WidgetSpoilerConfig.flutedGlass({
    double ribWidth = 14,
    double refraction = 0.6,
    double frost = 6,
    double fallbackBlur = 12,
    bool isEnabled = true,
    bool enableGestureReveal = true,
    SpoilerBehavior behavior = const SpoilerBehavior(),
    FadeConfig? fadeConfig,
    ValueChanged<bool>? onSpoilerVisibilityChanged,
    ValueChanged<SpoilerPhase>? onPhaseChanged,
  }) {
    final glass = FlutedGlass(
      ribWidth: ribWidth,
      refraction: refraction,
      frost: frost,
      fallbackBlur: fallbackBlur,
    );
    return WidgetSpoilerConfig(
      imageFilter: glass.fallbackFilter,
      flutedGlass: glass,
      shaderConfig: ShaderConfig.flutedRibs(ribWidth: ribWidth),
      particleConfig: const ParticleConfig(density: 0),
      fadeConfig: fadeConfig ?? SpoilerConfig.defaultFadeConfig,
      isEnabled: isEnabled,
      enableGestureReveal: enableGestureReveal,
      behavior: behavior.freezeAfter == null
          ? behavior.copyWith(freezeAfter: Duration.zero)
          : behavior,
      onSpoilerVisibilityChanged: onSpoilerVisibilityChanged,
      onPhaseChanged: onPhaseChanged,
    );
  }

  /// Returns a default configuration for the widget spoiler effect.
  ///
  /// This includes a strong blur effect and other default settings.
  factory WidgetSpoilerConfig.defaultConfig() => WidgetSpoilerConfig(
    imageFilter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
  );

  /// Returns a copy with the given fields replaced.
  ///
  /// As with [SpoilerConfig.copyWith], only [fadeConfig] can be cleared
  /// by passing null.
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
    SpoilerBehavior? behavior,
    ValueChanged<SpoilerPhase>? onPhaseChanged,
  }) {
    return WidgetSpoilerConfig(
      imageFilter: imageFilter ?? this.imageFilter,
      flutedGlass: flutedGlass,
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
      behavior: behavior ?? this.behavior,
      onPhaseChanged: onPhaseChanged ?? this.onPhaseChanged,
    );
  }

  @override
  int get hashCode => Object.hash(
    imageFilter,
    flutedGlass,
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
          flutedGlass == other.flutedGlass &&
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
