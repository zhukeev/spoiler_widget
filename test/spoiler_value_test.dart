import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

/// Runs a transition to its end: a settle frame starts the ticker, the
/// second pump moves the clock past any reveal duration.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 3));
}

Iterable<String> _texts(WidgetTester tester) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byType(SpoilerValue),
        matching: find.byType(Text),
      ),
    )
    .map((t) => t.data ?? t.textSpan?.toPlainText() ?? '');

void main() {
  testWidgets('hidden value is not in the tree', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(const SpoilerValue('84 250,17')));
    await tester.pump();

    expect(_texts(tester).join(), isNot(contains('8')));
    expect(_texts(tester).join(), isNot(contains('2')));
    expect(find.bySemanticsLabel(RegExp('84')), findsNothing);
    expect(find.bySemanticsLabel('spoiler'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('tap reveals and hides', (tester) async {
    final semantics = tester.ensureSemantics();
    final changes = <bool>[];
    await tester.pumpWidget(
      _app(SpoilerValue('84 250,17', onVisibilityChanged: changes.add)),
    );

    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    expect(find.bySemanticsLabel('84 250,17'), findsOneWidget);
    expect(_texts(tester).join(), '84 250,17');
    expect(changes, [true]);

    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    expect(find.bySemanticsLabel('spoiler'), findsOneWidget);
    expect(changes, [true, false]);
    semantics.dispose();
  });

  testWidgets('template hides length', (tester) async {
    await tester.pumpWidget(
      _app(const SpoilerValue('1 200,00', template: '## ###,##')),
    );
    final short = tester.getSize(find.byType(SpoilerValue));
    await tester.pumpWidget(
      _app(const SpoilerValue('84 250,17', template: '## ###,##')),
    );
    final long = tester.getSize(find.byType(SpoilerValue));
    expect(short, long);
    expect(short.width, greaterThan(0));
  });

  testWidgets('value change while hidden keeps size', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(const SpoilerValue('84 250,17', template: '## ###,##')),
    );
    final before = tester.getSize(find.byType(SpoilerValue));
    await tester.pumpWidget(
      _app(const SpoilerValue('3,50', template: '## ###,##')),
    );
    await tester.pump();
    expect(tester.getSize(find.byType(SpoilerValue)), before);

    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    expect(find.bySemanticsLabel('3,50'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('tapOnce does not hide', (tester) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      _app(
        SpoilerValue(
          '42',
          behavior: const SpoilerBehavior(
            revealGesture: SpoilerRevealGesture.tapOnce,
          ),
          onVisibilityChanged: changes.add,
        ),
      ),
    );
    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    expect(changes, [true]);
  });

  testWidgets('hold reveals while pressed', (tester) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      _app(
        SpoilerValue(
          '42',
          behavior: const SpoilerBehavior(
            revealGesture: SpoilerRevealGesture.hold,
          ),
          onVisibilityChanged: changes.add,
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(SpoilerValue)),
    );
    await _settle(tester);
    expect(changes, [true]);
    await gesture.up();
    await _settle(tester);
    expect(changes, [true, false]);
  });

  testWidgets('autoHideAfter hides', (tester) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      _app(
        SpoilerValue(
          '42',
          behavior: const SpoilerBehavior(autoHideAfter: Duration(seconds: 1)),
          onVisibilityChanged: changes.add,
        ),
      ),
    );
    await tester.tap(find.byType(SpoilerValue));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await _settle(tester);
    expect(changes, [true, false]);
  });

  testWidgets('background hides', (tester) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      _app(
        SpoilerValue(
          '42',
          behavior: const SpoilerBehavior(hideOnAppBackground: true),
          onVisibilityChanged: changes.add,
        ),
      ),
    );
    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(changes, [true, false]);
    expect(_texts(tester).join(), isNot(contains('4')));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('readHiddenContent exposes value', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        const SpoilerValue(
          '84 250,17',
          behavior: SpoilerBehavior(readHiddenContent: true),
        ),
      ),
    );
    expect(find.bySemanticsLabel('84 250,17'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('external controller drives it', (tester) async {
    final controller = SpoilerValueController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        Column(
          children: [
            SpoilerValue('11', controller: controller),
            SpoilerValue('22', controller: controller),
          ],
        ),
      ),
    );
    controller.reveal();
    await _settle(tester);
    expect(_texts(tester).join(), '1122');
  });

  testWidgets('theme behavior applies', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      _app(
        const SpoilerTheme(
          data: SpoilerThemeData(
            behavior: SpoilerBehavior(hiddenLabel: 'скрыто'),
          ),
          child: SpoilerValue('42'),
        ),
      ),
    );
    expect(find.bySemanticsLabel('скрыто'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('disabled gesture ignores taps', (tester) async {
    final changes = <bool>[];
    await tester.pumpWidget(
      _app(
        SpoilerValue(
          '42',
          enableGestureReveal: false,
          onVisibilityChanged: changes.add,
        ),
      ),
    );
    await tester.tap(find.byType(SpoilerValue), warnIfMissed: false);
    await _settle(tester);
    expect(changes, isEmpty);
  });

  testWidgets('dispose mid-reveal', (tester) async {
    await tester.pumpWidget(_app(const SpoilerValue('84 250,17')));
    await tester.tap(find.byType(SpoilerValue));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(_app(const SizedBox()));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
