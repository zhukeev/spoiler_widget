import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/particle.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';
import 'package:spoiler_widget/src/models/widget_spoiler_config.dart';
import 'package:spoiler_widget/src/spoiler_overlay_widget.dart';

// Float offsets of the sequin layout (see shaders/sequins.frag): the
// shared 11-float core, then density/size/speed, the fade block, the
// static ripple config and three per-frame ripple slots.
const int _density = 11;
const int _size = 12;
const int _speed = 13;
const int _fadeCenter = 14;
const int _fadeRadius = 16;
const int _isFading = 17;
const int _edgeThickness = 18;
const int _rippleConfig = 19;
const int _rippleSlots = 22;
const int _floatCount = 34;

List<double> _uniforms(
  SpoilerConfig config, {
  Rect rect = const Rect.fromLTWH(10, 20, 300, 200),
  double time = 1.5,
  double seed = 7.0,
  Offset fadeCenter = Offset.zero,
  bool isFading = false,
  double fadeRadius = 0.0,
}) => ShaderConfig.sequins().onGetShaderUniforms!(
  rect,
  time,
  seed,
  fadeCenter,
  isFading,
  fadeRadius,
  config,
);

SpoilerConfig _config({
  ParticleConfig particleConfig = const ParticleConfig.sequins(),
  ShaderConfig? shaderConfig,
  FadeConfig? fadeConfig = const FadeConfig(padding: 3, edgeThickness: 20),
}) => SpoilerConfig(
  isEnabled: true,
  enableGestureReveal: true,
  particleConfig: particleConfig,
  fadeConfig: fadeConfig,
  shaderConfig: shaderConfig ?? ShaderConfig.sequins(),
);

SpoilerContext _context(
  SpoilerConfig config, {
  List<(Offset, double)> ripples = const [],
  ParticleAttractor? attractor,
}) {
  const bounds = Rect.fromLTWH(0, 0, 300, 200);
  return SpoilerContext(
    isFading: false,
    fadeRadius: 0,
    fadeCenter: Offset.zero,
    spoilerBounds: bounds,
    // one small rect — the dust coverage correction would kick in here
    spoilerRects: const [Rect.fromLTWH(0, 0, 60, 20)],
    config: config,
    attractor: attractor,
    ripples: ripples,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ParticleConfig.sequins', () {
    test('carries sequin-scale defaults', () {
      const config = ParticleConfig.sequins();
      const dust = ParticleConfig();

      // discs are an order of magnitude larger and sparser than dust
      expect(config.maxParticleSize, greaterThan(dust.maxParticleSize * 4));
      expect(config.density, lessThan(dust.density / 10));
      expect(config.maxDriftSpeed, greaterThan(0));
      // ambient ripples are opt-in; a shape preset would disable the shader
      expect(config.rippleInterval, 0.0);
      expect(config.shapePreset, isNull);
    });

    test('is a plain ParticleConfig value', () {
      expect(const ParticleConfig.sequins(), const ParticleConfig.sequins());
      expect(
        const ParticleConfig.sequins(color: Colors.amber),
        isNot(const ParticleConfig.sequins()),
      );
      expect(
        const ParticleConfig.sequins(),
        const ParticleConfig(
          density: 0.0015,
          maxParticleSize: 12.0,
          maxDriftSpeed: 40.0,
          rippleInterval: 0.0,
        ),
      );
    });
  });

  group('ShaderConfig.sequins', () {
    test('points at the bundled asset and keeps value equality', () {
      final config = ShaderConfig.sequins();
      expect(
        config.customShaderPath,
        'packages/spoiler_widget/shaders/sequins.frag',
      );
      expect(config, ShaderConfig.sequins());
      expect(config.hashCode, ShaderConfig.sequins().hashCode);
      expect(config, isNot(ShaderConfig.bokehCover()));
      // no sprite sampler: the same asset runs in debug and release
      expect(
        ShaderSpoilerDrawer.isSpriteShaderPath(config.customShaderPath),
        isFalse,
      );
    });

    test('maps ParticleConfig onto the shader uniforms', () {
      final uniforms = _uniforms(
        _config(
          particleConfig: const ParticleConfig.sequins(
            density: 0.003,
            maxParticleSize: 9.0,
            maxDriftSpeed: 25.0,
            color: Color(0xFFFF8000),
            rippleSpeed: 200.0,
            rippleWidth: 30.0,
            rippleStrength: 0.5,
          ),
        ),
        fadeCenter: const Offset(40, 50),
        isFading: true,
        fadeRadius: 120.0,
      );

      expect(uniforms, hasLength(_floatCount));
      // core: uResolution, uTime, uRect, uSeed
      expect(uniforms.sublist(0, 8), [300, 200, 1.5, 10, 20, 300, 200, 7.0]);
      // uColor
      expect(uniforms[8], closeTo(1.0, 1e-6));
      expect(uniforms[9], closeTo(128 / 255, 1e-6));
      expect(uniforms[10], closeTo(0.0, 1e-6));

      expect(uniforms[_density], 0.003);
      expect(uniforms[_size], 9.0);
      expect(uniforms[_speed], 25.0);
      expect(uniforms.sublist(_fadeCenter, _fadeCenter + 2), [40, 50]);
      expect(uniforms[_fadeRadius], 120.0);
      expect(uniforms[_isFading], 1.0);
      // raw px — the cover shaders' ×10 scaling does not apply
      expect(uniforms[_edgeThickness], 20.0);
      expect(uniforms.sublist(_rippleConfig, _rippleConfig + 3), [
        200.0,
        30.0,
        0.5,
      ]);
      // ripple slots are placeholders until the drawer patches them
      expect(uniforms.sublist(_rippleSlots), List.filled(12, 0.0));
    });

    test('falls back to a 1px edge band without a fade config', () {
      final uniforms = _uniforms(_config(fadeConfig: null));
      expect(uniforms[_isFading], 0.0);
      expect(uniforms[_edgeThickness], 1.0);
    });
  });

  group('per-frame uniform patch', () {
    test('writes live ripples into the trailing slots', () {
      final config = _config();
      final params = _uniforms(config);
      final patched = ShaderSpoilerDrawer.debugParamsForShader(
        params,
        config,
        _context(
          config,
          ripples: const [(Offset(30, 40), 0.25), (Offset(100, 60), 1.0)],
        ),
      );

      expect(patched, hasLength(_floatCount));
      expect(patched.sublist(_rippleSlots), [
        30.0, 40.0, 0.25, 1.0, // slot 0 — active
        100.0, 60.0, 1.0, 1.0, // slot 1 — active
        0.0, 0.0, 0.0, 0.0, // slot 2 — idle
      ]);
      // the callback's list is never mutated in place
      expect(params.sublist(_rippleSlots), List.filled(12, 0.0));
    });

    test('renders at most three ripples', () {
      final config = _config();
      final patched = ShaderSpoilerDrawer.debugParamsForShader(
        _uniforms(config),
        config,
        _context(
          config,
          ripples: const [
            (Offset(1, 1), 0.1),
            (Offset(2, 2), 0.2),
            (Offset(3, 3), 0.3),
            (Offset(4, 4), 0.4),
          ],
        ),
      );

      expect(patched.sublist(_rippleSlots), [
        1.0, 1.0, 0.1, 1.0, //
        2.0, 2.0, 0.2, 1.0, //
        3.0, 3.0, 0.3, 1.0, //
      ]);
    });

    test('leaves everything but the ripple slots alone', () {
      final config = _config();
      final params = _uniforms(config);
      final patched = ShaderSpoilerDrawer.debugParamsForShader(
        params,
        config,
        _context(
          config,
          ripples: const [(Offset(30, 40), 0.25)],
          // dust-only state: no attractor block exists in this layout,
          // and the dust coverage correction must not rescale density
          attractor: const ParticleAttractor(
            center: Offset(5, 5),
            radius: 80,
            stiffness: 4,
          ),
        ),
      );

      expect(patched.sublist(0, _rippleSlots), params.sublist(0, _rippleSlots));
    });

    test('ignores a foreign layout under the sequin filename', () {
      final config = _config(
        shaderConfig: ShaderConfig(
          customShaderPath: 'shaders/sequins.frag',
          onGetShaderUniforms: ShaderConfig.bokehCover().onGetShaderUniforms,
        ),
      );
      final params = config.shaderConfig!.onGetShaderUniforms!(
        const Rect.fromLTWH(0, 0, 10, 10),
        0,
        0,
        Offset.zero,
        false,
        0,
        config,
      );

      final patched = ShaderSpoilerDrawer.debugParamsForShader(
        params,
        config,
        _context(config, ripples: const [(Offset(30, 40), 0.25)]),
      );

      expect(patched, same(params));
    });
  });

  group('rendering', () {
    test('a shape preset routes away from the shader', () {
      final controller = SpoilerController(vsync: const TestVSync());
      addTearDown(controller.dispose);

      controller.initializeParticles(
        Path()..addRect(const Rect.fromLTWH(0, 0, 200, 100)),
        _config(
          particleConfig: ParticleConfig(
            maxParticleSize: 12.0,
            density: 0.0015,
            shapePreset: ParticlePathPreset.star,
          ),
        ),
      );

      expect(
        controller.debugParticleRenderBackend,
        isNot(ParticleRenderBackend.shader),
      );
    });

    testWidgets('paints lit and shadowed discs inside the spoiler only', (
      tester,
    ) async {
      final logs = <String>[];
      final previousLogger = debugSpoilerLogger;
      debugSpoilerLogger = logs.add;
      addTearDown(() => debugSpoilerLogger = previousLogger);

      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(360, 240);
      addTearDown(tester.view.reset);

      const background = Color(0xFF808080);
      const spoilerRect = Rect.fromLTWH(60, 20, 240, 200);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: const ValueKey('sequins'),
            child: ColoredBox(
              color: background,
              child: Center(
                child: SizedBox.fromSize(
                  size: spoilerRect.size,
                  child: SpoilerOverlay(
                    config: WidgetSpoilerConfig(
                      imageFilter: ui.ImageFilter.blur(sigmaX: 0, sigmaY: 0),
                      isEnabled: true,
                      enableGestureReveal: false,
                      shaderConfig: ShaderConfig(
                        // the package's own assets are not prefixed when
                        // it is the app under test
                        customShaderPath: 'shaders/sequins.frag',
                        onGetShaderUniforms:
                            ShaderConfig.sequins().onGetShaderUniforms,
                      ),
                      particleConfig: const ParticleConfig.sequins(
                        density: 0.004,
                        maxParticleSize: 8.0,
                      ),
                    ),
                    child: const ColoredBox(
                      color: background,
                      child: SizedBox.expand(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      // let the fragment program load, then run the field for a second
      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      if (!logs.any((line) => line.contains('Switched to ShaderSpoiler'))) {
        markTestSkipped('fragment shaders are unavailable on this host: $logs');
        return;
      }

      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('sequins')),
      );
      final ByteData pixels = (await tester.runAsync(() async {
        final image = await boundary.toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        return data!;
      }))!;

      var lit = 0;
      var shadowed = 0;
      var outside = 0;
      const width = 360;
      const height = 240;
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final red = pixels.getUint8((y * width + x) * 4);
          final delta = red - 0x80;
          if (delta.abs() < 24) continue;
          if (!spoilerRect.contains(Offset(x + 0.5, y + 0.5))) {
            outside++;
          } else if (delta > 0) {
            lit++;
          } else {
            shadowed++;
          }
        }
      }

      // White sequins over mid-gray: lit faces and glints go brighter than
      // the backdrop, faces turned away from the light go darker — and
      // nothing leaks past the spoiler rect.
      expect(lit, greaterThan(200), reason: 'no lit discs painted');
      expect(shadowed, greaterThan(100), reason: 'no shadowed discs painted');
      expect(outside, 0, reason: 'field leaked outside the spoiler rect');
      // a sparse field, not a cover
      expect(
        lit + shadowed,
        lessThan(spoilerRect.width * spoilerRect.height / 2),
      );
    });

    testWidgets('keeps discs and glints inside a text-line rect', (
      tester,
    ) async {
      final logs = <String>[];
      final previousLogger = debugSpoilerLogger;
      debugSpoilerLogger = logs.add;
      addTearDown(() => debugSpoilerLogger = previousLogger);

      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(400, 100);
      addTearDown(tester.view.reset);

      const background = Color(0xFF000000);
      // one line of ~20px text, with the discs sized the way the docs
      // recommend for it
      const line = Rect.fromLTWH(40, 30, 320, 24);
      const discSize = 5.0;

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: const ValueKey('line'),
            child: ColoredBox(
              color: background,
              child: Stack(
                children: [
                  Positioned.fromRect(
                    rect: line,
                    child: SpoilerOverlay(
                      config: WidgetSpoilerConfig(
                        imageFilter: ui.ImageFilter.blur(sigmaX: 0, sigmaY: 0),
                        isEnabled: true,
                        enableGestureReveal: false,
                        shaderConfig: ShaderConfig(
                          customShaderPath: 'shaders/sequins.frag',
                          onGetShaderUniforms:
                              ShaderConfig.sequins().onGetShaderUniforms,
                        ),
                        particleConfig: const ParticleConfig.sequins(
                          maxParticleSize: discSize,
                          density: 0.45 / (discSize * discSize),
                          maxDriftSpeed: 18.0,
                        ),
                      ),
                      child: const ColoredBox(
                        color: background,
                        child: SizedBox.expand(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 16));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump(const Duration(milliseconds: 50));

      if (!logs.any((line) => line.contains('Switched to ShaderSpoiler'))) {
        markTestSkipped('fragment shaders are unavailable on this host: $logs');
        return;
      }

      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('line')),
      );
      const width = 400;
      final height = line.height.toInt();
      // mean brightness of each pixel row of the line, over a few seconds
      // of the fall
      final rows = List<double>.filled(height, 0);
      const frames = 12;
      for (var frame = 0; frame < frames; frame++) {
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        final ByteData pixels = (await tester.runAsync(() async {
          final image = await boundary.toImage();
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawRgba,
          );
          image.dispose();
          return data!;
        }))!;
        for (var y = 0; y < height; y++) {
          var sum = 0;
          for (var x = line.left.toInt(); x < line.right.toInt(); x++) {
            sum += pixels.getUint8(((line.top.toInt() + y) * width + x) * 4);
          }
          rows[y] += sum / (line.width * 255 * frames);
        }
      }

      final middle = (rows[height ~/ 2 - 1] + rows[height ~/ 2]) / 2;
      // the line is not empty …
      expect(middle, greaterThan(0.05), reason: 'no sequins in the line');
      // … and the field dies out before the line box: a disc or glow cut
      // by the box edge would draw the box
      expect(rows[1], lessThan(middle * 0.07), reason: 'cut at the top edge');
      expect(
        rows[height - 2],
        lessThan(middle * 0.07),
        reason: 'cut at the bottom edge',
      );
    });
  });
}
