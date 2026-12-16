import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

const _red = Color(0xFFFF0000);
const _boundaryKey = ValueKey('widget-span-boundary');

/// 'ab ' + a 30x20 red placeholder + ' cd'. The placeholder is document
/// offset 3, so a range of [3, 4) covers exactly the inline widget.
Widget _harness({required bool hidden, required TextRange range}) {
  return Directionality(
    textDirection: TextDirection.ltr,
    child: RepaintBoundary(
      key: _boundaryKey,
      child: ColoredBox(
        color: Colors.black,
        child: Align(
          alignment: Alignment.topLeft,
          child: SpoilerTextWrapper(
            config: TextSpoilerConfig(
              isEnabled: hidden,
              enableGestureReveal: false,
              particleConfig: const ParticleConfig(
                density: 0.2,
                color: Colors.white,
              ),
              textRanges: [range],
            ),
            child: const Text.rich(
              TextSpan(
                style: TextStyle(fontSize: 20, color: Colors.black),
                children: [
                  TextSpan(
                    text: 'ab ',
                    style: TextStyle(color: _red),
                  ),
                  WidgetSpan(
                    child: SizedBox(
                      width: 30,
                      height: 20,
                      child: ColoredBox(color: _red),
                    ),
                  ),
                  TextSpan(text: ' cd'),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<int> _countRed(WidgetTester tester) async {
  final boundary = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(_boundaryKey),
  );
  return (await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    image.dispose();
    var count = 0;
    for (var i = 0; i < data.lengthInBytes; i += 4) {
      if (data.getUint8(i) > 200 &&
          data.getUint8(i + 1) < 60 &&
          data.getUint8(i + 2) < 60) {
        count++;
      }
    }
    return count;
  }))!;
}

Future<int> _render(
  WidgetTester tester, {
  required bool hidden,
  required TextRange range,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(400, 100);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_harness(hidden: hidden, range: range));
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return _countRed(tester);
}

void main() {
  const widgetRange = TextRange(start: 3, end: 4);
  const textRange = TextRange(start: 0, end: 2);

  testWidgets('a WidgetSpan inside a hidden range is masked', (tester) async {
    final visible = await _render(tester, hidden: false, range: widgetRange);
    final hidden = await _render(tester, hidden: true, range: widgetRange);

    // 'ab' (two 20x20 test-font glyphs) and the 30x20 placeholder are red;
    // with the placeholder hidden only the glyphs stay.
    expect(visible, 2 * 20 * 20 + 30 * 20);
    expect(hidden, 2 * 20 * 20);
  });

  testWidgets('a WidgetSpan outside the hidden range stays visible', (
    tester,
  ) async {
    final visible = await _render(tester, hidden: false, range: textRange);
    final hidden = await _render(tester, hidden: true, range: textRange);
    // Only the 30x20 placeholder survives.
    expect(hidden, 30 * 20);
    expect(visible, 2 * 20 * 20 + 30 * 20);
  });
}
