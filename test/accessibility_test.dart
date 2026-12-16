import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/spoiler_widget.dart';

void main() {
  const sentence = 'the butler did it';

  Widget app(Widget child) => MaterialApp(
    home: Scaffold(body: Center(child: child)),
  );

  SpoilerTextWrapper text({
    List<TextRange>? ranges,
    SpoilerRevealMode mode = SpoilerRevealMode.together,
    SpoilerBehavior behavior = const SpoilerBehavior(),
    String? semanticsLabel,
    bool interactive = true,
  }) => SpoilerTextWrapper(
    semanticsLabel: semanticsLabel,
    config: TextSpoilerConfig(
      enableGestureReveal: interactive,
      textRanges: ranges,
      revealMode: mode,
      behavior: behavior,
    ),
    child: const Text(sentence),
  );

  /// The tap hint a screen reader offers ("double tap to <hint>").
  String? tapHint(SemanticsData data) => [
    for (final id in data.customSemanticsActionIds ?? const <int>[])
      if (CustomSemanticsAction.getAction(id) case final action?
          when action.action == ui.SemanticsAction.tap)
        action.hint,
  ].firstOrNull;

  SemanticsNode node(WidgetTester tester, String label) =>
      tester.getSemantics(find.bySemanticsLabel(label));

  testWidgets('hidden text is read as the label, as a button', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(text()));
    await tester.pump();

    expect(find.bySemanticsLabel(RegExp('butler')), findsNothing);
    final data = node(tester, 'spoiler').getSemanticsData();
    expect(data.hasFlag(ui.SemanticsFlag.isButton), isTrue);
    expect(data.hasAction(ui.SemanticsAction.tap), isTrue);
    expect(tapHint(data), 'reveal');
    handle.dispose();
  });

  testWidgets('visible words stay readable around hidden ranges', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      app(
        text(
          ranges: const [
            TextRange(start: 4, end: 10),
            TextRange(start: 15, end: 17),
          ],
        ),
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('the spoiler did spoiler'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a screen-reader tap reveals, then the text is read', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      app(
        text(
          ranges: const [
            TextRange(start: 4, end: 10),
            TextRange(start: 15, end: 17),
          ],
          mode: SpoilerRevealMode.individual,
        ),
      ),
    );
    await tester.pump();

    tester.semantics.tap(find.semantics.byLabel('the spoiler did spoiler'));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel(sentence), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('spoiler')), findsNothing);
    expect(
      tester.takeAnnouncements().map((a) => a.message),
      contains(sentence),
    );
    handle.dispose();
  });

  testWidgets('readHiddenContent keeps the 2.0 behavior', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      app(text(behavior: const SpoilerBehavior(readHiddenContent: true))),
    );
    await tester.pump();
    expect(find.bySemanticsLabel(sentence), findsOneWidget);
    expect(find.bySemanticsLabel('spoiler'), findsNothing);
    handle.dispose();
  });

  testWidgets('semanticsLabel still replaces everything, even with '
      'readHiddenContent', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      app(
        text(
          semanticsLabel: 'Plot twist',
          ranges: const [TextRange(start: 4, end: 10)],
          behavior: const SpoilerBehavior(readHiddenContent: true),
        ),
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('Plot twist'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('butler')), findsNothing);
    handle.dispose();
  });

  testWidgets('a non-interactive spoiler is read, with no reveal action', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app(text(interactive: false)));
    await tester.pump();
    final data = node(tester, 'spoiler').getSemanticsData();
    expect(data.hasAction(ui.SemanticsAction.tap), isFalse);
    expect(data.hasFlag(ui.SemanticsFlag.isButton), isFalse);
    handle.dispose();
  });

  testWidgets('the label and hint follow the theme', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      app(
        SpoilerTheme(
          data: const SpoilerThemeData(
            behavior: SpoilerBehavior(
              hiddenLabel: 'спойлер',
              revealHint: 'показать',
            ),
          ),
          child: text(ranges: const [TextRange(start: 4, end: 10)]),
        ),
      ),
    );
    await tester.pump();
    final data = node(tester, 'the спойлер did it').getSemanticsData();
    expect(tapHint(data), 'показать');
    handle.dispose();
  });

  testWidgets('keyboardReveal makes the hidden node focusable', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      app(text(behavior: const SpoilerBehavior(keyboardReveal: true))),
    );
    await tester.pump();
    expect(
      node(
        tester,
        'spoiler',
      ).getSemanticsData().hasFlag(ui.SemanticsFlag.isFocusable),
      isTrue,
    );
    handle.dispose();
  });

  testWidgets('SpoilerOverlay hides what it covers', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      app(
        SpoilerOverlay(
          config: WidgetSpoilerConfig(
            imageFilter: ui.ImageFilter.blur(sigmaX: 9, sigmaY: 9),
            enableGestureReveal: true,
          ),
          child: Semantics(
            image: true,
            label: 'photo of the ending',
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.bySemanticsLabel('photo of the ending'), findsNothing);
    expect(find.bySemanticsLabel('spoiler'), findsOneWidget);

    tester.semantics.tap(find.semantics.byLabel('spoiler'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('photo of the ending'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('a field keeps its own semantics', (tester) async {
    final handle = tester.ensureSemantics();
    final controller = SpoilerEditingController(
      text: 'pin 1234',
      mask: const SpoilerRangeSet.empty().add(
        const TextRange(start: 4, end: 8),
      ),
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      app(
        SpoilerTextFieldWrapper(
          config: SpoilerConfig(isEnabled: true, enableGestureReveal: true),
          controller: controller,
          builder: (context, menu) =>
              TextField(controller: controller, contextMenuBuilder: menu),
        ),
      ),
    );
    await tester.pump();
    final field = tester.getSemantics(find.byType(EditableText));
    expect(
      field.getSemanticsData().hasFlag(ui.SemanticsFlag.isTextField),
      isTrue,
    );
    expect(find.bySemanticsLabel('spoiler'), findsNothing);
    handle.dispose();
  });
}
