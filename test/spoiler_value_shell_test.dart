import 'package:flutter/gestures.dart';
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

  testWidgets('a scroll that starts on a value does not reveal it', (
    tester,
  ) async {
    final controller = SpoilerValueController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              SpoilerValue('84 250,17', controller: controller),
              const SizedBox(height: 2000),
            ],
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(SpoilerValue)),
    );
    await tester.pump(const Duration(milliseconds: 150));
    for (var i = 0; i < 5; i++) {
      await gesture.moveBy(const Offset(0, -20));
      await tester.pump();
    }
    await gesture.up();
    // A hidden odometer spins for ever: wait out any fling instead of
    // settling.
    await tester.pump(const Duration(seconds: 2));
    expect(controller.isHidden, isTrue);
  });

  testWidgets('auto-hide holds while the mouse rests on the value', (
    tester,
  ) async {
    final controller = SpoilerValueController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      _app(
        SpoilerValue(
          '42',
          controller: controller,
          behavior: const SpoilerBehavior(
            revealGesture: SpoilerRevealGesture.hover,
            autoHideAfter: Duration(seconds: 1),
          ),
        ),
      ),
    );
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    addTearDown(mouse.removePointer);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(find.byType(SpoilerValue)));
    await tester.pump();
    expect(controller.isHidden, isFalse);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(controller.isHidden, isTrue);
    await mouse.moveBy(const Offset(1, 0));
    await tester.pump();
    expect(controller.isHidden, isTrue);
  });

  testWidgets('a hidden value is nowhere in the widget tree', (tester) async {
    await tester.pumpWidget(_app(const SpoilerValue('84 250,17')));
    expect(
      find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == '84 250,17',
      ),
      findsNothing,
    );
  });
}
