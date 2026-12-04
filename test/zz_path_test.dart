import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('zz double-inverse clip', () {
    final rect = Path()..addRect(const Rect.fromLTWH(0, 0, 100, 100));
    final hidden = Path()..addRect(const Rect.fromLTWH(10, 10, 30, 30));

    final childClip = Path.combine(PathOperation.difference, rect, hidden);
    final particleClip = Path.combine(
      PathOperation.difference,
      rect,
      childClip,
    );

    print('particleClip bounds: ${particleClip.getBounds()}');
    print('hidden bounds: ${hidden.getBounds()}');
    print('particleClip fillType: ${particleClip.fillType}');

    // evenOdd variant
    final childEO = Path.combine(PathOperation.difference, rect, hidden)
      ..fillType = PathFillType.evenOdd;
    final particleEO = Path.combine(PathOperation.difference, rect, childEO);
    print('evenOdd particleClip bounds: ${particleEO.getBounds()}');
  });
}
