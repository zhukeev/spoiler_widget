part of 'spoiler_configs.dart';

/// Configuration for spoiler fade behavior.
@immutable
class FadeConfig {
  /// Padding used to expand the reveal/cover area.
  final double padding;

  /// Thickness of the fade edge band.
  final double edgeThickness;

  /// Fade sweep duration. When null the controller default applies
  /// (300 ms, or ~550 ms for the dust preset).
  final Duration? duration;

  /// The silhouette the transition sweeps with. Non-circle shapes have
  /// a crisp edge: the soft per-particle falloff only exists for the
  /// circle.
  final SpoilerTransitionShape shape;

  const FadeConfig({
    required this.padding,
    required this.edgeThickness,
    this.duration,
    this.shape = SpoilerTransitionShape.circle,
  });

  @override
  int get hashCode => Object.hash(padding, edgeThickness, duration, shape);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FadeConfig &&
          padding == other.padding &&
          edgeThickness == other.edgeThickness &&
          duration == other.duration &&
          shape == other.shape;
}
