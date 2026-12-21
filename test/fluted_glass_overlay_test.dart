import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';
import 'package:spoiler_widget/src/widgets/spoiler_render_object.dart';

final ui.ImageFilter _marker = ui.ImageFilter.blur(sigmaX: 99, sigmaY: 99);

/// The filter the overlay painted with in the last frame.
ui.ImageFilter? _renderFilter(WidgetTester tester) => tester
    .renderObject<RenderSpoiler>(find.byType(SpoilerRenderObjectWidget))
    .debugPaintFilter;

Widget _app(WidgetSpoilerConfig config, {double left = 0}) => MaterialApp(
  home: Scaffold(
    body: Padding(
      padding: EdgeInsets.only(left: left, top: 10),
      child: Align(
        alignment: Alignment.topLeft,
        child: SpoilerOverlay(
          config: config,
          child: const SizedBox(
            key: ValueKey('glass-child'),
            width: 200,
            height: 100,
          ),
        ),
      ),
    ),
  ),
);

void main() {
  tearDown(() {
    FlutedGlass.debugSupportedOverride = null;
    FlutedGlass.debugShaderFilterBuilder = null;
    FlutedGlass.debugReset();
  });

  testWidgets('falls back while loading, then switches once loaded', (
    tester,
  ) async {
    FlutedGlass.debugSupportedOverride = true;
    FlutedGlass.debugShaderFilterBuilder = (_, _, _, _) => _marker;
    final load = Completer<void>();
    FlutedGlass.debugLoader = () =>
        load.future.then((_) => FlutedGlass.debugMarkLoaded());
    await tester.pumpWidget(_app(WidgetSpoilerConfig.flutedGlass()));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_renderFilter(tester), const FlutedGlass().fallbackFilter);
    load.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(_renderFilter(tester), same(_marker));
  });

  testWidgets('unmounted before the load completes', (tester) async {
    FlutedGlass.debugSupportedOverride = true;
    FlutedGlass.debugShaderFilterBuilder = (_, _, _, _) => _marker;
    final load = Completer<void>();
    FlutedGlass.debugLoader = () =>
        load.future.then((_) => FlutedGlass.debugMarkLoaded());
    await tester.pumpWidget(_app(WidgetSpoilerConfig.flutedGlass()));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pumpWidget(const SizedBox());
    load.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('ribs follow a horizontal scroll without a rebuild', (
    tester,
  ) async {
    FlutedGlass.debugSupportedOverride = true;
    final origins = <Offset>[];
    FlutedGlass.debugShaderFilterBuilder = (_, _, origin, _) {
      origins.add(origin);
      return _marker;
    };
    FlutedGlass.debugMarkLoaded();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 120,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                const SizedBox(width: 50),
                SpoilerOverlay(
                  config: WidgetSpoilerConfig.flutedGlass(),
                  child: const SizedBox(width: 200, height: 100),
                ),
                const SizedBox(width: 2000),
              ],
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(origins.last.dx, 50);
    final gesture = await tester.startGesture(const Offset(400, 60));
    await gesture.moveBy(const Offset(-20, 0));
    await gesture.moveBy(const Offset(-30, 0));
    await tester.pump();
    expect(origins.last.dx, lessThan(50));
    final scrolled = tester.getTopLeft(find.byType(SpoilerOverlay)).dx;
    expect(origins.last.dx, scrolled);
    await gesture.up();
  });

  test('preset fields', () {
    final config = WidgetSpoilerConfig.flutedGlass(ribWidth: 20);
    expect(config.flutedGlass!.ribWidth, 20);
    expect(config.shaderConfig!.customShaderPath, endsWith('fluted_ribs.frag'));
    expect(config.particleConfig.density, 0);
    expect(config.imageFilter, const FlutedGlass(ribWidth: 20).fallbackFilter);
    expect(config.enableGestureReveal, isTrue);
  });

  test('preset freezes the still cover by default', () {
    expect(
      WidgetSpoilerConfig.flutedGlass().behavior.freezeAfter,
      Duration.zero,
    );
    expect(
      WidgetSpoilerConfig.flutedGlass(
        behavior: const SpoilerBehavior(freezeAfter: Duration(seconds: 2)),
      ).behavior.freezeAfter,
      const Duration(seconds: 2),
    );
  });

  test('preset equality and copyWith keep the glass', () {
    expect(
      WidgetSpoilerConfig.flutedGlass(ribWidth: 18),
      WidgetSpoilerConfig.flutedGlass(ribWidth: 18),
    );
    expect(
      WidgetSpoilerConfig.flutedGlass(ribWidth: 18),
      isNot(WidgetSpoilerConfig.flutedGlass(ribWidth: 20)),
    );
    final copy = WidgetSpoilerConfig.flutedGlass(
      ribWidth: 18,
    ).copyWith(isEnabled: false);
    expect(copy.flutedGlass, const FlutedGlass(ribWidth: 18));
    expect(copy.isEnabled, isFalse);
  });

  testWidgets('unsupported backend uses the fallback', (tester) async {
    FlutedGlass.debugSupportedOverride = false;
    FlutedGlass.debugShaderFilterBuilder = (_, _, _, _) =>
        throw StateError('built a shader filter on an unsupported backend');
    await tester.pumpWidget(_app(WidgetSpoilerConfig.flutedGlass()));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_renderFilter(tester), const FlutedGlass().fallbackFilter);
    expect(tester.takeException(), isNull);
  });

  testWidgets('switches to the shader filter once loaded', (tester) async {
    FlutedGlass.debugSupportedOverride = true;
    FlutedGlass.debugShaderFilterBuilder = (_, _, _, _) => _marker;
    FlutedGlass.debugMarkLoaded();
    await tester.pumpWidget(_app(WidgetSpoilerConfig.flutedGlass()));
    await tester.pump(const Duration(milliseconds: 16));
    expect(_renderFilter(tester), same(_marker));
  });

  testWidgets('shader filter gets the overlay geometry', (tester) async {
    FlutedGlass.debugSupportedOverride = true;
    final calls = <(Size, Offset, double)>[];
    FlutedGlass.debugShaderFilterBuilder = (_, size, origin, dpr) {
      calls.add((size, origin, dpr));
      return _marker;
    };
    FlutedGlass.debugMarkLoaded();
    await tester.pumpWidget(_app(WidgetSpoilerConfig.flutedGlass(), left: 30));
    await tester.pump(const Duration(milliseconds: 16));
    expect(calls.last.$1, const Size(200, 100));
    expect(calls.last.$2, const Offset(30, 10));
  });

  testWidgets('filter rebuilt when size or origin changes', (tester) async {
    FlutedGlass.debugSupportedOverride = true;
    var builds = 0;
    FlutedGlass.debugShaderFilterBuilder = (_, _, _, _) {
      builds++;
      return _marker;
    };
    FlutedGlass.debugMarkLoaded();
    final config = WidgetSpoilerConfig.flutedGlass();
    await tester.pumpWidget(_app(config));
    await tester.pump(const Duration(milliseconds: 16));
    final settled = builds;
    await tester.pumpWidget(_app(config));
    await tester.pump(const Duration(milliseconds: 16));
    expect(builds, settled);
    await tester.pumpWidget(_app(config, left: 40));
    await tester.pump(const Duration(milliseconds: 16));
    expect(builds, settled + 1);
  });

  testWidgets('revealed overlay passes no filter', (tester) async {
    FlutedGlass.debugSupportedOverride = true;
    FlutedGlass.debugShaderFilterBuilder = (_, _, _, _) => _marker;
    FlutedGlass.debugMarkLoaded();
    await tester.pumpWidget(_app(WidgetSpoilerConfig.flutedGlass()));
    await tester.pump(const Duration(milliseconds: 16));
    await tester.tap(find.byKey(const ValueKey('glass-child')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(_renderFilter(tester), isNull);
  });

  testWidgets('still cover stops ticking', (tester) async {
    FlutedGlass.debugSupportedOverride = false;
    await tester.pumpWidget(_app(WidgetSpoilerConfig.flutedGlass()));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    final controller =
        (tester.state(find.byType(SpoilerOverlay)) as dynamic).spoilerController
            as SpoilerController;
    expect(controller.debugIsTicking, isFalse);
  });
}
