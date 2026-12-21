import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() => FlutedGlass.debugSupportedOverride = null);

  test('defaults', () {
    const glass = FlutedGlass();
    expect(glass.ribWidth, 14);
    expect(glass.refraction, 0.6);
    expect(glass.frost, 6);
    expect(glass.fallbackBlur, 12);
  });

  test('equality covers every field', () {
    expect(const FlutedGlass(), const FlutedGlass());
    expect(const FlutedGlass().hashCode, const FlutedGlass().hashCode);
    expect(const FlutedGlass(ribWidth: 20), isNot(const FlutedGlass()));
    expect(const FlutedGlass(refraction: 0.2), isNot(const FlutedGlass()));
    expect(const FlutedGlass(frost: 1), isNot(const FlutedGlass()));
    expect(const FlutedGlass(fallbackBlur: 3), isNot(const FlutedGlass()));
  });

  test('fallback filter is a clamped blur of fallbackBlur', () {
    expect(
      const FlutedGlass().fallbackFilter,
      ui.ImageFilter.blur(sigmaX: 12, sigmaY: 12, tileMode: TileMode.clamp),
    );
    expect(
      const FlutedGlass(fallbackBlur: 5).fallbackFilter,
      ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5, tileMode: TileMode.clamp),
    );
  });

  test('isSupported follows the debug override', () {
    FlutedGlass.debugSupportedOverride = false;
    expect(FlutedGlass.isSupported, isFalse);
    FlutedGlass.debugSupportedOverride = true;
    expect(FlutedGlass.isSupported, isTrue);
  });

  test('unsupported backend never builds a shader filter', () async {
    FlutedGlass.debugSupportedOverride = false;
    await FlutedGlass.precache();
    expect(FlutedGlass.isLoaded, isFalse);
    expect(
      const FlutedGlass().shaderFilter(
        size: const Size(200, 100),
        origin: Offset.zero,
        devicePixelRatio: 3,
      ),
      isNull,
    );
  });
}
