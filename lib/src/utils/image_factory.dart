import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

@immutable
class CircleImage {
  final ui.Image image;
  final ui.Color color;
  final double dimension;
  final double rasterDimension;

  const CircleImage({
    required this.image,
    required this.color,
    required this.dimension,
    required this.rasterDimension,
  });
}

@immutable
class FittedPathMetrics {
  final Rect bounds;
  final double maxDimension;
  final double centerX;
  final double centerY;

  const FittedPathMetrics({
    required this.bounds,
    required this.maxDimension,
    required this.centerX,
    required this.centerY,
  });

  bool get isDrawable => !bounds.isEmpty && maxDimension > 0.0;

  double scaleForDiameter(double targetDiameter) {
    final targetSize = math.max(targetDiameter - 1.0, 1.0);
    return isDrawable ? targetSize / maxDimension : 0.0;
  }

  Rect fittedBounds(ui.Offset center, double targetDiameter) {
    final scale = scaleForDiameter(targetDiameter);
    if (scale <= 0.0) {
      return Rect.zero;
    }

    final halfWidth = bounds.width * scale * 0.5;
    final halfHeight = bounds.height * scale * 0.5;
    return Rect.fromCenter(
      center: center,
      width: halfWidth * 2.0,
      height: halfHeight * 2.0,
    );
  }
}

FittedPathMetrics fittedPathMetricsFor(ui.Path path) {
  final bounds = path.getBounds();
  final maxDim = math.max(bounds.width, bounds.height);
  return FittedPathMetrics(
    bounds: bounds,
    maxDimension: maxDim,
    centerX: bounds.left + bounds.width * 0.5,
    centerY: bounds.top + bounds.height * 0.5,
  );
}

void drawFittedPath(
  ui.Canvas canvas,
  ui.Path path, {
  required ui.Offset center,
  required double targetDiameter,
  required ui.Paint paint,
  FittedPathMetrics? metrics,
}) {
  final fitted = metrics ?? fittedPathMetricsFor(path);
  if (!fitted.isDrawable) return;

  final scale = fitted.scaleForDiameter(targetDiameter);

  canvas.save();
  canvas.translate(center.dx, center.dy);
  canvas.scale(scale, scale);
  canvas.translate(-fitted.centerX, -fitted.centerY);
  canvas.drawPath(path, paint);
  canvas.restore();
}

/// A factory class for creating circular images using Flutter's low-level
/// [dart:ui] drawing APIs.
class CircleImageFactory {
  /// Creates a circular [ui.Image] of the given [diameter] and [color].
  ///
  /// The image is drawn using a [ui.PictureRecorder] and [ui.Canvas].
  /// The resulting [ui.Image] has a width and height equal to [diameter].
  ///
  /// **Parameters:**
  /// - [diameter]: The diameter of the circle in pixels.
  /// - [color]: The fill color of the circle.
  ///
  /// **Returns:**
  /// A [ui.Image] containing a circle of the specified size and color.
  ///
  /// **Example Usage:**
  /// ```dart
  /// final image = CircleImageFactory.create(
  ///   diameter: 100.0,
  ///   color: ui.Color(0xFFFF0000), // Red color
  /// );
  /// ```
  static CircleImage create({
    required double diameter,
    required ui.Color color,
    ui.Path? shapePath,
    double? rasterDiameter,
  }) {
    final safeRasterDiameter = rasterDiameter ?? diameter;
    final rasterSize = math.max(safeRasterDiameter.ceil(), 1);

    // Create a PictureRecorder to record drawing commands
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawColor(const ui.Color(0x00000000), ui.BlendMode.clear);
    // Shapes are laid out at [diameter]; the raster may be larger (a
    // high-DPI atlas) or smaller — scale so the shape fills it exactly.
    final scale = rasterSize / diameter;
    if (scale != 1 && scale.isFinite && scale > 0) canvas.scale(scale);

    // Prepare the paint with the given color
    final paint = ui.Paint()..color = color;

    // Calculate the radius
    final radius = diameter / 2;
    final center = ui.Offset(radius, radius);

    if (shapePath != null) {
      _drawCustomPath(canvas, shapePath, center, diameter, paint);
    } else {
      canvas.drawCircle(center, radius, paint);
    }

    // End recording and convert it to an image
    final picture = recorder.endRecording();
    return CircleImage(
      image: picture.toImageSync(rasterSize, rasterSize),
      color: color,
      dimension: diameter,
      rasterDimension: rasterSize.toDouble(),
    );
  }

  static void _drawCustomPath(
    ui.Canvas canvas,
    ui.Path path,
    ui.Offset center,
    double diameter,
    ui.Paint paint,
  ) {
    drawFittedPath(
      canvas,
      path,
      center: center,
      targetDiameter: diameter,
      paint: paint,
    );
  }
}

/// Factory for the grainy speckle sprite of the dust field.
///
/// Produces a [grainSizeFor]² per-texel noise texture — random alpha
/// per texel approximates the reference speckle noise sprite. Unlike
/// [CircleImageFactory] the whole image is the speck (no padding), so
/// atlas/shader consumers map the full quad onto it; backends that draw
/// geometry directly compensate via `maxParticleSize / rasterDimension`.
class SpeckleImageFactory {
  /// Grain texture edge length in texels. the speckle is 4×4;
  /// scale up for larger particles so minification keeps grain contrast.
  static int grainSizeFor(double rasterDiameter) {
    return math.min(math.max((rasterDiameter * 2).ceil(), 4), 32);
  }

  /// Creates a [CircleImage] holding the speckle noise texture.
  ///
  /// [diameter] is the logical speck size (stored on the result, matching
  /// [CircleImageFactory]'s convention); [rasterDiameter] drives the grain
  /// resolution via [grainSizeFor].
  static CircleImage create({
    required double diameter,
    double? rasterDiameter,
    int seed = 0x5EED,
  }) {
    final grain = grainSizeFor(rasterDiameter ?? diameter);
    final recorder = ui.PictureRecorder();
    final canvas = ui.Canvas(recorder);
    canvas.drawColor(const ui.Color(0x00000000), ui.BlendMode.clear);

    final random = math.Random(seed);
    final paint = ui.Paint();
    for (var y = 0; y < grain; y++) {
      for (var x = 0; x < grain; x++) {
        // Round soft-edged dot: normalized texel radius drives a radial
        // alpha falloff (solid core ~62%, short feathered rim), with only a
        // subtle brightness noise so dense fields read as dust rather
        // than a checkerboard.
        final nx = ((x + 0.5) / grain) * 2.0 - 1.0;
        final ny = ((y + 0.5) / grain) * 2.0 - 1.0;
        final dist = math.sqrt(nx * nx + ny * ny);
        const coreEnd = 0.62;
        const rimEnd = 1.0;
        if (dist >= rimEnd) continue;
        final profile = dist <= coreEnd
            ? 1.0
            : 1.0 - (dist - coreEnd) / (rimEnd - coreEnd);
        final noise = 0.9 + random.nextDouble() * 0.1;
        paint.color = ui.Color.from(
          alpha: profile * noise,
          red: 1.0,
          green: 1.0,
          blue: 1.0,
        );
        canvas.drawRect(
          ui.Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1),
          paint,
        );
      }
    }

    final picture = recorder.endRecording();
    return CircleImage(
      image: picture.toImageSync(grain, grain),
      color: const ui.Color(0xFFFFFFFF),
      dimension: diameter,
      rasterDimension: grain.toDouble(),
    );
  }
}
