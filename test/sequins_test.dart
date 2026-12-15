import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/particle.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/models/spoiler_drawing_strategy.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';
import 'package:spoiler_widget/src/models/text_spoiler_configs.dart';
import 'package:spoiler_widget/src/models/widget_spoiler_config.dart';
import 'package:spoiler_widget/src/spoiler_editing_controller.dart';
import 'package:spoiler_widget/src/spoiler_overlay_widget.dart';
import 'package:spoiler_widget/src/spoiler_text_field_wrapper.dart';
import 'package:spoiler_widget/src/spoiler_text_wrapper.dart';
import 'package:spoiler_widget/src/widgets/spoiler_render_object.dart';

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

/// The sequin shader by its path in this package — the package's own
/// assets are not prefixed when it is the app under test. [onDraw] sees
/// every rect the drawer paints, with its seed.
ShaderConfig _localSequins({void Function(Rect rect, double seed)? onDraw}) {
  final uniforms = ShaderConfig.sequins().onGetShaderUniforms!;
  return ShaderConfig(
    customShaderPath: 'shaders/sequins.frag',
    onGetShaderUniforms: onDraw == null
        ? uniforms
        : (rect, time, seed, fadeCenter, isFading, fadeRadius, config) {
            onDraw(rect, seed);
            return uniforms(
              rect,
              time,
              seed,
              fadeCenter,
              isFading,
              fadeRadius,
              config,
            );
          },
  );
}

/// Lets the fragment program load, then runs the field for a moment.
Future<void> _startField(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 16));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ParticleConfig.sequins', () {
    test('carries sequin-scale defaults', () {
      const config = ParticleConfig.sequins();
      const dust = ParticleConfig();

      // discs are an order of magnitude larger than dust
      expect(config.maxParticleSize, greaterThan(dust.maxParticleSize * 4));
      // density is a 0..1 fill of the field, airy by default
      expect(config.density, inInclusiveRange(0.05, 0.25));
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
          density: 0.12,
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
            density: 0.3,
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

      expect(uniforms[_density], 0.3);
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
                        density: 0.14,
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
      // one line of ~20px text, under fine glitter tuned by hand: small
      // discs at a density well past the default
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
                          density: 0.24,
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

  group('text spoilers', () {
    late List<String> logs;

    setUp(() {
      logs = <String>[];
      final previousLogger = debugSpoilerLogger;
      debugSpoilerLogger = logs.add;
      addTearDown(() => debugSpoilerLogger = previousLogger);
    });

    bool shaderLoaded() =>
        logs.any((line) => line.contains('Switched to ShaderSpoiler'));

    test('only the sequin shader covers a range as line runs', () {
      expect(
        ShaderSpoilerDrawer.coversLineRuns(ShaderConfig.sequins()),
        isTrue,
      );
      // by filename, like the uniform patch: a copy of the asset counts
      expect(ShaderSpoilerDrawer.coversLineRuns(_localSequins()), isTrue);

      expect(ShaderSpoilerDrawer.coversLineRuns(null), isFalse);
      expect(
        ShaderSpoilerDrawer.coversLineRuns(ShaderConfig.particles()),
        isFalse,
      );
      expect(
        ShaderSpoilerDrawer.coversLineRuns(ShaderConfig.bokehCover()),
        isFalse,
      );
    });

    testWidgets('the text wrappers switch line runs on for sequins only', (
      tester,
    ) async {
      final controller = SpoilerEditingController(
        text: 'my secret code',
        mask: SpoilerRangeSet([const TextRange(start: 3, end: 14)]),
      );
      addTearDown(controller.dispose);

      Future<List<bool>> coverLineRuns(ShaderConfig? shader) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  SpoilerTextWrapper(
                    config: TextSpoilerConfig(
                      shaderConfig: shader,
                      particleConfig: const ParticleConfig.sequins(),
                    ),
                    child: const Text('my secret code'),
                  ),
                  SpoilerTextFieldWrapper(
                    config: SpoilerConfig(
                      isEnabled: true,
                      enableGestureReveal: true,
                      shaderConfig: shader,
                      particleConfig: const ParticleConfig.sequins(),
                    ),
                    controller: controller,
                    builder: (context, contextMenuBuilder) => TextField(
                      controller: controller,
                      contextMenuBuilder: contextMenuBuilder,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        return [
          for (final widget in tester.widgetList<SpoilerRenderObjectWidget>(
            find.byType(SpoilerRenderObjectWidget),
          ))
            widget.coverLineRuns,
        ];
      }

      // No fragment program is needed for this: the switch is made from
      // the config, so the CPU fallback covers the same region.
      expect(await coverLineRuns(ShaderConfig.sequins()), [true, true]);
      expect(await coverLineRuns(ShaderConfig.particles()), [false, false]);
      expect(await coverLineRuns(null), [false, false]);
    });

    testWidgets('boxes that touch are one draw, seeded once', (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(480, 200);
      addTearDown(tester.view.reset);

      final draws = <(Rect, double)>[];
      final shader = _localSequins(
        onDraw: (rect, seed) => draws.add((rect, seed)),
      );

      Widget scene({required double top, required double gap}) =>
          Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SpoilerTextWrapper(
                config: TextSpoilerConfig(
                  particleConfig: const ParticleConfig.sequins(),
                  shaderConfig: shader,
                ),
                child: Padding(
                  padding: EdgeInsets.only(top: top, left: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('aa bb', style: TextStyle(fontSize: 20)),
                      SizedBox(width: gap),
                      const Text('cc', style: TextStyle(fontSize: 20)),
                    ],
                  ),
                ),
              ),
            ),
          );

      Future<List<(Rect, double)>> frame() async {
        draws.clear();
        await tester.pump(const Duration(milliseconds: 50));
        return List.of(draws);
      }

      await tester.pumpWidget(scene(top: 0, gap: 0));
      await _startField(tester);
      if (!shaderLoaded()) {
        markTestSkipped('fragment shaders are unavailable on this host: $logs');
        return;
      }

      // Two words, the space between them and a second paragraph that
      // starts where the first ends: four boxes, one field.
      final joined = await frame();
      expect(joined.map((draw) => draw.$1), [
        const Rect.fromLTRB(10, 0, 150, 20),
      ]);

      // The text moves inside the spoiler (a scroll inside a field does
      // this every frame): the field goes with it instead of re-dealing.
      await tester.pumpWidget(scene(top: 13, gap: 0));
      await tester.pump(const Duration(milliseconds: 50));
      final moved = await frame();
      expect(moved.map((draw) => draw.$1), [
        const Rect.fromLTRB(10, 13, 150, 33),
      ]);
      expect(moved.single.$2, joined.single.$2);

      // A gap between the paragraphs is not text: the runs stay apart,
      // each with its own field.
      await tester.pumpWidget(scene(top: 13, gap: 8));
      await tester.pump(const Duration(milliseconds: 50));
      final apart = await frame();
      expect(apart.map((draw) => draw.$1), [
        const Rect.fromLTRB(10, 13, 110, 33),
        const Rect.fromLTRB(118, 13, 158, 33),
      ]);
      expect(apart[0].$2, joined.single.$2);
      expect(apart[1].$2, isNot(apart[0].$2));
    });

    testWidgets('a saturated color shows as two tones of itself in a line', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(480, 120);
      addTearDown(tester.view.reset);

      // A light backdrop is where a translucent shadow would show as a
      // gray film: whatever is not opaque lets the white through.
      const background = Color(0xFFFFFFFF);
      const gold = Color(0xFFFFC94D);

      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: const ValueKey('line'),
            child: ColoredBox(
              color: background,
              child: Center(
                child: SpoilerTextWrapper(
                  config: TextSpoilerConfig(
                    particleConfig: const ParticleConfig.sequins(color: gold),
                    shaderConfig: _localSequins(),
                  ),
                  child: const Text(
                    'aaaaaaaaaaaaaaaa',
                    style: TextStyle(fontSize: 24, color: background),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await _startField(tester);
      if (!shaderLoaded()) {
        markTestSkipped('fragment shaders are unavailable on this host: $logs');
        return;
      }

      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(const ValueKey('line')),
      );
      // Red is full in both the backdrop and the lit gold, so a low red
      // is a face turned from the light. Blue then tells what it is made
      // of: the color keeps it low, the backdrop showing through lifts it.
      var shadowed = 0;
      var toned = 0;
      for (var frame = 0; frame < 6; frame++) {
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
        for (var i = 0; i < pixels.lengthInBytes; i += 4) {
          final red = pixels.getUint8(i);
          if (red > 150) continue;
          shadowed++;
          if (pixels.getUint8(i + 2) < red * 0.75) toned++;
        }
      }

      // Faces turned from the light are bronze discs, not gray smudges.
      expect(shadowed, greaterThan(300), reason: 'no shadowed faces to judge');
      expect(
        toned / shadowed,
        greaterThan(0.7),
        reason: 'shadowed faces wash out into the backdrop',
      );
    });

    for (final fontSize in [14.0, 24.0]) {
      testWidgets('default discs fill a ${fontSize.toInt()}px text line', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1.0;
        tester.view.physicalSize = const Size(480, 120);
        addTearDown(tester.view.reset);

        const background = Color(0xFF000000);
        // two words a long way apart: half of the line is whitespace
        const text = 'aaaa        bbbb';

        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: RepaintBoundary(
              key: const ValueKey('line'),
              child: ColoredBox(
                color: background,
                child: Center(
                  child: SpoilerTextWrapper(
                    config: TextSpoilerConfig(
                      // nothing tuned to the font: the discs fit the line
                      particleConfig: const ParticleConfig.sequins(),
                      shaderConfig: _localSequins(),
                    ),
                    // same color as the backdrop: every bright pixel
                    // below is a sequin, never a glyph
                    child: Text(
                      text,
                      style: TextStyle(fontSize: fontSize, color: background),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await _startField(tester);
        if (!shaderLoaded()) {
          markTestSkipped(
            'fragment shaders are unavailable on this host: $logs',
          );
          return;
        }

        final paragraph = tester.renderObject<RenderParagraph>(
          find.byType(RichText),
        );
        final origin = paragraph.localToGlobal(Offset.zero);
        Rect boxOf(int start, int end) => paragraph
            .getBoxesForSelection(
              TextSelection(baseOffset: start, extentOffset: end),
            )
            .single
            .toRect()
            .shift(origin);
        final line = boxOf(0, text.length);
        final words = [boxOf(0, 4).deflate(1), boxOf(12, 16).deflate(1)];
        final spaces = boxOf(4, 12).deflate(1);

        final boundary = tester.renderObject<RenderRepaintBoundary>(
          find.byKey(const ValueKey('line')),
        );
        const width = 480;
        const height = 120;
        const frames = 10;
        final rowCount = line.height.round();
        // mean brightness of each pixel row of the line, over two
        // seconds of the fall
        final rows = List<double>.filled(rowCount, 0);
        var lit = 0;
        var overWords = 0;
        var overSpaces = 0;
        var outside = 0;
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
            for (var x = 0; x < width; x++) {
              final value = pixels.getUint8((y * width + x) * 4);
              final point = Offset(x + 0.5, y + 0.5);
              if (!line.contains(point)) {
                if (value > 8) outside++;
                continue;
              }
              rows[y - line.top.round()] += value / (line.width * 255 * frames);
              if (value > 40) lit++;
              if (value > 96) {
                if (spaces.contains(point)) overSpaces++;
                if (words.any((word) => word.contains(point))) overWords++;
              }
            }
          }
        }

        // The discs are sized and packed for the line: a filled ribbon.
        // (Laid out as on a full screen — 12px discs, a few per 100px —
        // the same line lights about one pixel in a hundred.)
        expect(
          lit / (line.width * line.height * frames),
          greaterThan(0.12),
          reason: 'the line is nearly empty',
        );
        final middle = (rows[rowCount ~/ 2 - 1] + rows[rowCount ~/ 2]) / 2;
        expect(middle, greaterThan(0.12));

        // The field runs through the whitespace between the words…
        expect(
          overSpaces / (spaces.width * spaces.height * frames),
          greaterThan(0.06),
          reason: 'no sequins over the spaces',
        );
        // …the same field that covers the words themselves.
        expect(
          overWords /
              (words.fold<double>(0, (sum, w) => sum + w.width * w.height) *
                  frames),
          greaterThan(0.06),
          reason: 'no sequins over the words',
        );

        // It dies out before the line box, on every side: a disc or glow
        // cut by the box edge would draw the box.
        expect(rows.first, lessThan(middle * 0.05), reason: 'cut at the top');
        expect(rows.last, lessThan(middle * 0.05), reason: 'cut at the bottom');
        expect(outside, 0, reason: 'field leaked outside the line');
      });
    }
  });

  group('density', () {
    // Share of a 360x260 field that differs from the backdrop, the shader
    // driven directly with the uniforms the drawer would send.
    Future<double?> coverage(
      WidgetTester tester, {
      required double density,
      required double size,
    }) => tester.runAsync<double?>(() async {
      final ui.FragmentProgram program;
      try {
        program = await ui.FragmentProgram.fromAsset('shaders/sequins.frag');
      } catch (_) {
        return null;
      }
      const rect = Rect.fromLTWH(0, 0, 360, 260);
      final uniforms = _uniforms(
        _config(
          particleConfig: ParticleConfig.sequins(
            density: density,
            maxParticleSize: size,
          ),
        ),
        rect: rect,
      );
      final shader = program.fragmentShader();
      for (var i = 0; i < uniforms.length; i++) {
        shader.setFloat(i, uniforms[i]);
      }
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
        ..drawRect(rect, Paint()..color = const Color(0xFF202020))
        ..drawRect(rect, Paint()..shader = shader);
      final image = await recorder.endRecording().toImage(360, 260);
      final bytes = (await image.toByteData())!;
      image.dispose();
      shader.dispose();
      var lit = 0;
      for (var i = 0; i < bytes.lengthInBytes; i += 4) {
        if (bytes.getUint8(i) > 0x30) lit++;
      }
      return lit / (360 * 260);
    });

    test('is clamped to 0..1 on its way to the shader', () {
      double sent(double density) => _uniforms(
        _config(particleConfig: ParticleConfig.sequins(density: density)),
      )[_density];

      expect(sent(-0.5), 0.0);
      expect(sent(0.4), 0.4);
      expect(sent(3.0), 1.0);
    });

    testWidgets('fills the field from a scatter to full, at any disc size', (
      tester,
    ) async {
      final sparse = await coverage(tester, density: 0.1, size: 15);
      if (sparse == null) {
        markTestSkipped('fragment shaders cannot load here');
        return;
      }
      // 0.25 is where a disc's full glint still fits its cell — the
      // field used to stop getting denser there.
      final touching = (await coverage(tester, density: 0.25, size: 15))!;
      final half = (await coverage(tester, density: 0.5, size: 15))!;
      final full = (await coverage(tester, density: 1.0, size: 15))!;

      expect(touching, greaterThan(sparse + 0.08));
      expect(half, greaterThan(touching + 0.08));
      expect(full, greaterThan(half));

      // the same density reads as full with small discs as with large
      final fine = (await coverage(tester, density: 0.5, size: 8))!;
      expect(fine, closeTo(half, 0.08));
    });
  });
}
