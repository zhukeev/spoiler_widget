part of 'spoiler_configs.dart';

/// Configuration for the reveal sparkle — the ornamental burst played at
/// the tap point when a spoiler is revealed (hand-ported from Telegram
/// iOS' `anim_spoiler`). Disabled when [SpoilerConfig.sparkleConfig] is
/// null.
@immutable
class SparkleConfig {
  const SparkleConfig({this.color, this.extent = 160});

  /// Tint for the sparkle art. Falls back to
  /// [ParticleConfig.color] when null.
  final Color? color;

  /// Approximate on-screen diameter of the whole effect in logical
  /// pixels.
  final double extent;

  @override
  int get hashCode => Object.hash(color, extent);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SparkleConfig && color == other.color && extent == other.extent;
}
