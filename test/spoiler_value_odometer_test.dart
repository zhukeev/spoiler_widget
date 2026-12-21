import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';
import 'package:spoiler_widget/src/widgets/odometer_cell_renderer.dart';

Widget _app(Widget child, {bool disableAnimations = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: disableAnimations),
    child: Scaffold(body: Center(child: child)),
  ),
);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(seconds: 3));
}

String _visible(WidgetTester tester) =>
    tester.state<OdometerRowState>(find.byType(OdometerRow)).debugVisibleText;

double _width(WidgetTester tester) =>
    tester.getSize(find.byType(SpoilerValue)).width;

void main() {
  testWidgets('drum settles on the value', (tester) async {
    await tester.pumpWidget(
      _app(const SpoilerValue('1 200,00', template: '## ###,##')),
    );
    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    expect(_visible(tester), '1 200,00');
  });

  testWidgets('hidden drums leave no digit text', (tester) async {
    await tester.pumpWidget(_app(const SpoilerValue('84 250,17')));
    await tester.pump(const Duration(milliseconds: 300));
    final texts = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(SpoilerValue),
            matching: find.byType(Text),
          ),
        )
        .map((t) => t.data)
        .join();
    expect(texts, isNot(contains(RegExp(r'\d'))));
  });

  testWidgets('extra digits expand', (tester) async {
    await tester.pumpWidget(_app(const SpoilerValue('12345', template: '###')));
    final hidden = _width(tester);
    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    expect(_width(tester), greaterThan(hidden));
    expect(_visible(tester), '12345');
  });

  testWidgets('collapsed slot takes no width', (tester) async {
    await tester.pumpWidget(
      _app(const SpoilerValue('1 200,00', template: '## ###,##')),
    );
    final hidden = _width(tester);
    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    expect(_width(tester), lessThan(hidden));
  });

  testWidgets('non-digit slot cross-fades', (tester) async {
    await tester.pumpWidget(
      _app(const SpoilerValue('84 250,1€', template: '## ###,##')),
    );
    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    expect(_visible(tester), '84 250,1€');
  });

  testWidgets('spins only while hidden', (tester) async {
    await tester.pumpWidget(_app(const SpoilerValue('42')));
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('hide resumes spinning', (tester) async {
    await tester.pumpWidget(_app(const SpoilerValue('42')));
    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    expect(tester.binding.hasScheduledFrame, isTrue);
    expect(_visible(tester), isNot('42'));
  });

  testWidgets('reduce motion', (tester) async {
    await tester.pumpWidget(
      _app(
        const SpoilerValue('42', behavior: SpoilerBehavior(reduceMotion: null)),
        disableAnimations: true,
      ),
    );
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.tap(find.byType(SpoilerValue));
    await tester.pump();
    expect(find.text('4'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
