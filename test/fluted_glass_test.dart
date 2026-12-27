import 'dart:typed_data';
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

  // The rib layer is clipped to the hidden region by the overlay, so the
  // shader draws every rib whatever the fade is doing. The radius of a
  // finished cover sweep reaches past the whole box: a mask on it once
  // erased the ribs of every card that was revealed and covered again.
  testWidgets('ribs are drawn in full at every fade radius', (tester) async {
    final still = await _ribPixels(tester, isFading: false, fadeRadius: 0);
    if (still == null) {
      markTestSkipped('fragment shaders are unavailable on this host');
      return;
    }
    expect(still.toSet().length, greaterThan(1), reason: 'no ribs at all');

    final recovered = await _ribPixels(
      tester,
      isFading: false,
      fadeRadius: 500,
    );
    expect(recovered, still, reason: 'covered again after a reveal');

    final sweeping = await _ribPixels(tester, isFading: true, fadeRadius: 40);
    expect(sweeping, still, reason: 'mid-sweep');
  });

  // Impeller's OpenGL ES backend stores the filter input bottom-up up to
  // Flutter 3.44. This host's build has none of the backend macros, like
  // OpenGL ES and Metal on 3.32, so it runs the uNotMetal branch.
  testWidgets('the glass flips its input when told it is not on Metal', (
    tester,
  ) async {
    final metal = await _glassTopAndBottom(tester, notMetal: 0);
    if (metal == null) {
      markTestSkipped('fragment shaders are unavailable on this host');
      return;
    }
    expect(metal, ('red', 'blue'));
    expect(await _glassTopAndBottom(tester, notMetal: 1), ('blue', 'red'));
  });
}

/// The rib layer over a 120x60 grey box, as RGBA bytes, or null where
/// shaders don't run.
Future<Uint8List?> _ribPixels(
  WidgetTester tester, {
  required bool isFading,
  required double fadeRadius,
}) => tester.runAsync<Uint8List?>(() async {
  final ui.FragmentProgram program;
  try {
    program = await ui.FragmentProgram.fromAsset('shaders/fluted_ribs.frag');
  } catch (_) {
    return null;
  }
  const rect = Rect.fromLTWH(0, 0, 120, 60);
  final uniforms = ShaderConfig.flutedRibs().onGetShaderUniforms!(
    rect,
    0,
    0,
    rect.center,
    isFading,
    fadeRadius,
    WidgetSpoilerConfig.flutedGlass(),
  );
  final shader = program.fragmentShader();
  for (var i = 0; i < uniforms.length; i++) {
    shader.setFloat(i, uniforms[i]);
  }
  final recorder = ui.PictureRecorder();
  Canvas(recorder)
    ..drawRect(rect, Paint()..color = const Color(0xFF808080))
    ..drawRect(rect, Paint()..shader = shader);
  final image = await recorder.endRecording().toImage(120, 60);
  final bytes = (await image.toByteData())!.buffer.asUint8List();
  image.dispose();
  shader.dispose();
  return bytes;
});

/// The glass over an image that is red on top and blue below: the colours
/// near the top and the bottom edge, or null where shaders don't run.
Future<(String, String)?> _glassTopAndBottom(
  WidgetTester tester, {
  required double notMetal,
}) => tester.runAsync<(String, String)?>(() async {
  final ui.FragmentProgram program;
  try {
    program = await ui.FragmentProgram.fromAsset('shaders/fluted_glass.frag');
  } catch (_) {
    return null;
  }
  const size = 60;
  const rect = Rect.fromLTWH(0, 0, 60, 60);
  final source = ui.PictureRecorder();
  Canvas(source)
    ..drawRect(rect, Paint()..color = const Color(0xFFFF0000))
    ..drawRect(
      const Rect.fromLTWH(0, 30, 60, 30),
      Paint()..color = const Color(0xFF0000FF),
    );
  final input = await source.endRecording().toImage(size, size);

  // uSize, uOrigin, uRibWidth, uRefraction, uFrost, uNotMetal
  final uniforms = <double>[60, 60, 0, 0, 14, 0.6, 1, notMetal];
  final shader = program.fragmentShader()..setImageSampler(0, input);
  for (var i = 0; i < uniforms.length; i++) {
    shader.setFloat(i, uniforms[i]);
  }
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(rect, Paint()..shader = shader);
  final image = await recorder.endRecording().toImage(size, size);
  final bytes = (await image.toByteData())!;
  image.dispose();
  shader.dispose();
  input.dispose();

  String colorAt(int y) {
    final i = (y * size + size ~/ 2) * 4;
    return bytes.getUint8(i) > bytes.getUint8(i + 2) ? 'red' : 'blue';
  }

  return (colorAt(8), colorAt(size - 8));
});
