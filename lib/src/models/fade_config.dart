part of 'spoiler_configs.dart';

/// Configuration for spoiler fade behavior.
@immutable
class FadeConfig {
  /// Padding used to expand the reveal/cover area.
  final double padding;

  /// Thickness of the fade edge band.
  final double edgeThickness;

  /// Fade sweep duration. When null the controller default applies
  /// (300 ms, or ~550 ms for [ParticlePreset.telegramDust]).
  final Duration? duration;

  const FadeConfig({
    required this.padding,
    required this.edgeThickness,
    this.duration,
  });

  @override
  int get hashCode => Object.hash(padding, edgeThickness, duration);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FadeConfig &&
          padding == other.padding &&
          edgeThickness == other.edgeThickness &&
          duration == other.duration;
}
