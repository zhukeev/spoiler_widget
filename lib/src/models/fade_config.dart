part of 'spoiler_configs.dart';

/// Configuration for spoiler fade behavior.
@immutable
class FadeConfig {
  /// How far the particles keep from the edges of each box they fill, in
  /// logical pixels — like CSS padding, a clear margin inside the box.
  ///
  /// Applies to the particle field (the CPU backends and the bundled dust
  /// shaders); full-surface covers and sequins fill the whole box. The
  /// content itself stays hidden up to the box edge. On a box smaller
  /// than twice the padding, a 1 px band through its middle is kept.
  final double padding;

  /// Thickness of the fade edge band.
  final double edgeThickness;

  /// Fade sweep duration. When null the controller default applies:
  /// 550 ms, with tap reveals of the circle shape shortened toward the
  /// region's edge (down to 220 ms). An explicit value is used as is.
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
