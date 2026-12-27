import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';
import 'package:spoiler_widget/src/widgets/decrypt_cell_renderer.dart';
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
    tester.state<DecryptRowState>(find.byType(DecryptRow)).debugVisibleText;

String _texts(WidgetTester tester) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.byType(SpoilerValue),
        matching: find.byType(Text),
      ),
    )
    .map((t) => t.data)
    .join();

void main() {
  testWidgets('scrambles only charset characters', (tester) async {
    await tester.pumpWidget(
      _app(const SpoilerValue('482 913', effect: DecryptEffect(charset: 'X'))),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(_texts(tester), 'XXX XXX');
  });

  testWidgets('scramble changes over time', (tester) async {
    await tester.pumpWidget(
      _app(const SpoilerValue('kettle-otter-19', effect: DecryptEffect())),
    );
    await tester.pump();
    final seen = <String>{};
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      seen.add(_visible(tester));
    }
    expect(seen.length, greaterThan(1));
    expect(_texts(tester), isNot(contains('kettle')));
  });

  testWidgets('settles left to right', (tester) async {
    await tester.pumpWidget(
      _app(const SpoilerValue('kettle-otter-19', effect: DecryptEffect())),
    );
    await tester.tap(find.byType(SpoilerValue));
    await tester.pump();
    // 15 cells × 90 ms: half way is 675 ms.
    await tester.pump(const Duration(milliseconds: 680));
    final half = _visible(tester);
    expect(half, startsWith('kettle-'));
    expect(half, isNot(endsWith('otter-19')));
    await _settle(tester);
    expect(_visible(tester), 'kettle-otter-19');
    expect(_texts(tester), 'kettle-otter-19');
  });

  testWidgets('password length hidden', (tester) async {
    const template = '################';
    await tester.pumpWidget(
      _app(
        const SpoilerValue(
          'kettle-otter-19',
          effect: DecryptEffect(),
          template: template,
        ),
      ),
    );
    final long = tester.getSize(find.byType(SpoilerValue));
    await tester.pumpWidget(
      _app(
        const SpoilerValue('pw', effect: DecryptEffect(), template: template),
      ),
    );
    await tester.pump();
    expect(tester.getSize(find.byType(SpoilerValue)), long);
  });

  testWidgets('collapsed cells vanish on reveal', (tester) async {
    await tester.pumpWidget(
      _app(
        const SpoilerValue(
          'pw',
          effect: DecryptEffect(),
          template: '################',
        ),
      ),
    );
    final hidden = tester.getSize(find.byType(SpoilerValue)).width;
    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    expect(tester.getSize(find.byType(SpoilerValue)).width, lessThan(hidden));
    expect(_visible(tester), 'pw');
  });

  testWidgets('effect swap mid-scramble', (tester) async {
    await tester.pumpWidget(
      _app(const SpoilerValue('482913', effect: DecryptEffect())),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(_app(const SpoilerValue('482913')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    expect(find.byType(OdometerRow), findsOneWidget);
    expect(find.byType(DecryptRow), findsNothing);
  });

  testWidgets('stops ticking when revealed', (tester) async {
    await tester.pumpWidget(
      _app(const SpoilerValue('42', effect: DecryptEffect())),
    );
    await tester.pump(const Duration(milliseconds: 16));
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.tap(find.byType(SpoilerValue));
    await _settle(tester);
    // One trailing frame may follow the last setState; nothing after it.
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  testWidgets('reduce motion', (tester) async {
    await tester.pumpWidget(
      _app(
        const SpoilerValue(
          '42',
          effect: DecryptEffect(),
          behavior: SpoilerBehavior(reduceMotion: null),
        ),
        disableAnimations: true,
      ),
    );
    await tester.pump();
    expect(tester.binding.hasScheduledFrame, isFalse);
    await tester.tap(find.byType(SpoilerValue));
    await tester.pump();
    expect(_texts(tester), '42');
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
