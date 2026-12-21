import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';
import 'package:spoiler_widget/src/widgets/decrypt_cell_renderer.dart';
import 'package:spoiler_widget/src/widgets/odometer_cell_renderer.dart';

Widget _app(Widget child, {TextDirection dir = TextDirection.ltr}) =>
    MaterialApp(
      home: Directionality(
        textDirection: dir,
        child: Scaffold(body: Center(child: child)),
      ),
    );

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 3));
}

String _textsUnder(WidgetTester tester, Finder of) => tester
    .widgetList<Text>(find.descendant(of: of, matching: find.byType(Text)))
    .map((t) => t.data)
    .join();

void main() {
  testWidgets('background hides every value sharing a controller at once', (
    tester,
  ) async {
    final controller = SpoilerValueController(hidden: false);
    addTearDown(controller.dispose);
    const behavior = SpoilerBehavior(hideOnAppBackground: true);
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            SpoilerValue('11', controller: controller, behavior: behavior),
            SpoilerValue('22', controller: controller, behavior: behavior),
          ],
        ),
      ),
    );
    await _settle(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(milliseconds: 16));
    expect(
      _textsUnder(tester, find.byType(SpoilerValue)),
      isNot(contains(RegExp(r'\d'))),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('zero settleDuration keeps digits hidden', (tester) async {
    await tester.pumpWidget(
      _app(
        const SpoilerValue(
          '123',
          effect: OdometerEffect(settleDuration: Duration.zero),
        ),
      ),
    );
    await tester.pump();
    expect(
      _textsUnder(tester, find.byType(SpoilerValue)),
      isNot(contains(RegExp(r'\d'))),
    );
  });

  testWidgets('overshooting curve shows no text before a drum settles', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const SpoilerValue(
          '8',
          effect: OdometerEffect(curve: Curves.elasticOut),
        ),
      ),
    );
    await tester.tap(find.byType(SpoilerValue));
    await tester.pump();
    var sawEarlyText = false;
    for (var ms = 0; ms < 800; ms += 40) {
      await tester.pump(const Duration(milliseconds: 40));
      if (ms < 700 &&
          _textsUnder(tester, find.byType(SpoilerValue)).contains('8')) {
        sawEarlyText = true;
      }
    }
    expect(sawEarlyText, isFalse);
  });

  testWidgets('decrypt slots measure the same glyphs for any value', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        const SpoilerValue(
          '123456',
          effect: DecryptEffect(),
          template: '######',
        ),
      ),
    );
    final digits = tester
        .widget<DecryptRow>(find.byType(DecryptRow))
        .measureGlyphs;
    await tester.pumpWidget(
      _app(
        const SpoilerValue(
          'abc123',
          effect: DecryptEffect(),
          template: '######',
        ),
      ),
    );
    final mixed = tester
        .widget<DecryptRow>(find.byType(DecryptRow))
        .measureGlyphs;
    expect(digits, mixed);
  });

  for (final effect in const <SpoilerValueEffect>[
    OdometerEffect(),
    DecryptEffect(),
  ]) {
    testWidgets(
      'RTL keeps the value in reading order (${effect.runtimeType})',
      (tester) async {
        await tester.pumpWidget(
          _app(SpoilerValue('12', effect: effect), dir: TextDirection.rtl),
        );
        await tester.tap(find.byType(SpoilerValue));
        await _settle(tester);
        expect(
          tester.getCenter(find.text('1')).dx,
          lessThan(tester.getCenter(find.text('2')).dx),
        );
      },
    );
  }

  testWidgets('hold does not hide a value it did not reveal', (tester) async {
    final controller = SpoilerValueController(hidden: false);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        SpoilerValue(
          '42',
          controller: controller,
          behavior: const SpoilerBehavior(
            revealGesture: SpoilerRevealGesture.hold,
          ),
        ),
      ),
    );
    await tester.tap(find.byType(SpoilerValue));
    await tester.pump();
    expect(controller.isHidden, isFalse);
  });

  testWidgets('hover exit does not hide a value it did not reveal', (
    tester,
  ) async {
    final controller = SpoilerValueController(hidden: false);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        SpoilerValue(
          '42',
          controller: controller,
          behavior: const SpoilerBehavior(
            revealGesture: SpoilerRevealGesture.hover,
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byType(SpoilerValue)));
    await tester.pump();
    await mouse.moveTo(Offset.zero);
    await tester.pump();
    expect(controller.isHidden, isFalse);
  });

  testWidgets('hover: a mouse click does not toggle', (tester) async {
    final controller = SpoilerValueController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        SpoilerValue(
          '42',
          controller: controller,
          behavior: const SpoilerBehavior(
            revealGesture: SpoilerRevealGesture.hover,
          ),
        ),
      ),
    );
    final center = tester.getCenter(find.byType(SpoilerValue));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(center);
    await tester.pump();
    expect(controller.isHidden, isFalse);
    await mouse.down(center);
    await mouse.up();
    await tester.pump();
    expect(controller.isHidden, isFalse);
  });

  testWidgets('tapOnce: semantics cannot hide a revealed value', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final controller = SpoilerValueController(hidden: false);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        SpoilerValue(
          '42',
          controller: controller,
          behavior: const SpoilerBehavior(
            revealGesture: SpoilerRevealGesture.tapOnce,
          ),
        ),
      ),
    );
    // Like every spoiler, a revealed value offers screen readers nothing
    // to hide it with.
    final node = tester.getSemantics(find.byType(SpoilerValue));
    expect(node.label, '42');
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    expect(controller.isHidden, isFalse);
    semantics.dispose();
  });

  testWidgets('tapOnce: keyboard does not hide', (tester) async {
    final controller = SpoilerValueController(hidden: false);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        SpoilerValue(
          '42',
          controller: controller,
          behavior: const SpoilerBehavior(
            revealGesture: SpoilerRevealGesture.tapOnce,
            keyboardReveal: true,
          ),
        ),
      ),
    );
    Focus.of(tester.element(find.text('4'))).requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(controller.isHidden, isFalse);
  });

  testWidgets('spinning drums do not rebuild the row', (tester) async {
    await tester.pumpWidget(_app(const SpoilerValue('84 250,17')));
    await tester.pump();
    var rebuilds = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is OdometerRow) rebuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(rebuilds, 0);
  });

  testWidgets('drums do not jump when the value outgrows the template', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const SpoilerValue('123', template: '###')));
    await tester.pump(const Duration(milliseconds: 100));
    String visible() => tester
        .state<OdometerRowState>(find.byType(OdometerRow))
        .debugVisibleText;
    final before = visible();
    await tester.pumpWidget(_app(const SpoilerValue('12345', template: '###')));
    expect(visible(), before);
  });
}
