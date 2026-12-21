import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

/// SpoilerValue shares the gesture, keyboard and semantics shell of the
/// other spoilers (SpoilerInteraction): these pin what that shell adds.

Widget _app(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('screen-reader reveal announces the value', (tester) async {
    final semantics = tester.ensureSemantics();
    final announced = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(
      SystemChannels.accessibility,
      (message) async {
        final data = (message as Map)['data'] as Map;
        if (data['message'] case final String text) announced.add(text);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<dynamic>(
            SystemChannels.accessibility,
            null,
          ),
    );
    await tester.pumpWidget(
      _app(const SpoilerValue('482 913', effect: DecryptEffect())),
    );
    tester.semantics.tap(find.semantics.byLabel('spoiler'));
    await tester.pump();
    expect(announced, ['482 913']);
    semantics.dispose();
  });

  testWidgets('keyboard focus shows the spoiler focus ring', (tester) async {
    await tester.pumpWidget(
      _app(
        const SpoilerValue(
          '42',
          behavior: SpoilerBehavior(keyboardReveal: true),
        ),
      ),
    );
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final rings = tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byType(SpoilerValue),
            matching: find.byType(DecoratedBox),
          ),
        )
        .where((box) => (box.decoration as BoxDecoration?)?.border != null);
    expect(rings, isNotEmpty);
  });
}
