import 'dart:math';

import 'package:flutter/rendering.dart';

/// Geometry helpers for [Rect].
extension RectX on Rect {
  /// Check if {offset} is inside the rectangle
  ///
  /// Example:
  /// ```dart
  /// final rect = Rect.fromLTWH(0, 0, 100, 100);
  /// final offset = Offset(50, 50);
  ///
  /// rect.containsOffset(offset); // true
  /// ```
  ///
  bool containsOffset(Offset offset) {
    return bottom >= offset.dy &&
        top <= offset.dy &&
        left <= offset.dx &&
        right >= offset.dx;
  }

  /// Get the farthest corner from {offset}
  Offset getFarthestPoint(Offset offset) {
    final corners = [topLeft, topRight, bottomLeft, bottomRight];

    var farthest = corners.first;
    var maxDistance = (farthest - offset).distanceSquared;

    for (final corner in corners.skip(1)) {
      final distance = (corner - offset).distanceSquared;
      if (distance > maxDistance) {
        maxDistance = distance;
        farthest = corner;
      }
    }

    return farthest;
  }

  /// The point on or inside the rectangle nearest to [offset]: [offset]
  /// itself when it lies inside, else [offset] clamped onto the nearest
  /// edge (a corner only when [offset] is diagonally outside).
  Offset getNearestPoint(Offset offset) {
    // Clamp the x-coordinate of the offset within the rect's horizontal boundaries
    final nearestX = offset.dx.clamp(left, right);

    // Clamp the y-coordinate of the offset within the rect's vertical boundaries
    final nearestY = offset.dy.clamp(top, bottom);

    // Return the nearest corner
    return Offset(nearestX, nearestY);
  }

  /// Get random offset inside the rectangle
  ///
  /// [random] optionally supplies the random source so callers can share a
  /// single [Random] instance across many lookups.
  Offset randomOffset([Random? random]) {
    final rng = random ?? Random();
    final maxX = (width + left);
    final minX = left;
    final maxY = (height + top);
    final minY = top;

    return Offset(
      minX + (rng.nextDouble() * (maxX - minX)),
      minY + (rng.nextDouble() * (maxY - minY)),
    );
  }
}

/// Collection helpers for lists of [Rect].
extension ListRectX on List<Rect> {
  /// Returns a bounding rect covering all items.
  Rect getBounds() {
    if (isEmpty) {
      return Rect.zero;
    }

    var left = first.left;
    var top = first.top;
    var right = first.right;
    var bottom = first.bottom;

    for (final rect in this) {
      if (rect.left < left) {
        left = rect.left;
      }

      if (rect.top < top) {
        top = rect.top;
      }

      if (rect.right > right) {
        right = rect.right;
      }

      if (rect.bottom > bottom) {
        bottom = rect.bottom;
      }
    }

    return Rect.fromLTRB(left, top, right, bottom);
  }

  /// Merges adjacent rects that touch horizontally.
  List<Rect> mergeRects() {
    final merged = <Rect>[];

    for (final rect in this) {
      if (merged.isEmpty) {
        merged.add(rect);
      } else {
        final last = merged.last;
        if (rect.left == last.right) {
          merged[merged.length - 1] = last.expandToInclude(rect);
        } else {
          merged.add(rect);
        }
      }
    }

    return merged;
  }

  /// Joins consecutive boxes that sit on one text line and touch or
  /// overlap into runs (editable boxes carry a 2px leading pad, so
  /// neighbours overlap). Boxes separated by a gap stay apart, and so do
  /// boxes on different lines — unlike [mergeRects], which only looks at
  /// the shared edge.
  ///
  /// Vertically a run keeps to what all of its boxes cover, so it never
  /// leaves the region the boxes describe.
  List<Rect> joinLineRuns() {
    if (length < 2) return this;
    final runs = <Rect>[];
    var run = first;
    for (var i = 1; i < length; i++) {
      final next = this[i];
      final sameLine =
          (next.top - run.top).abs() <= 0.5 &&
          (next.bottom - run.bottom).abs() <= 0.5;
      // Reading order may run either way (RTL boxes come right to left).
      final gap = next.left >= run.left
          ? next.left - run.right
          : run.left - next.right;
      if (sameLine && gap <= 0.1 && gap >= -3.0) {
        run = Rect.fromLTRB(
          min(run.left, next.left),
          max(run.top, next.top),
          max(run.right, next.right),
          min(run.bottom, next.bottom),
        );
      } else {
        runs.add(run);
        run = next;
      }
    }
    runs.add(run);
    return runs;
  }
}
