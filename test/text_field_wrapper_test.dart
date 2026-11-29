// ignore_for_file: deprecated_member_use_from_same_package

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/models/spoiler_configs.dart';
import 'package:spoiler_widget/models/spoiler_range_set.dart';
import 'package:spoiler_widget/spoiler_editing_controller.dart';
import 'package:spoiler_widget/spoiler_text_form_field.dart';

void main() {
  testWidgets('SpoilerTextFieldWrapper adds menu item and reports mask', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'Secret text');
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    SpoilerRangeSet? receivedMask;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpoilerTextFieldWrapper(
            config: SpoilerConfig(
              isEnabled: true,
              enableGestureReveal: true,
              enableFadeAnimation: false,
              particleConfig: const ParticleConfig(
                density: 0.0,
                speed: 0.0,
                color: Colors.white,
                maxParticleSize: 1.0,
              ),
            ),
            onRangesChanged: (mask) => receivedMask = mask,
            builder: (context, contextMenuBuilder) => TextField(
              controller: controller,
              focusNode: focusNode,
              contextMenuBuilder: contextMenuBuilder,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    focusNode.requestFocus();
    await tester.pump();

    final editable = tester.state<EditableTextState>(find.byType(EditableText));
    const selection = TextSelection(baseOffset: 0, extentOffset: 6);

    editable.userUpdateTextEditingValue(
      editable.textEditingValue.copyWith(selection: selection),
      SelectionChangedCause.tap,
    );
    await tester.pump();

    editable.showToolbar();
    await tester.pump();

    expect(find.text('Spoiler'), findsOneWidget);

    await tester.tap(find.text('Spoiler'));
    await tester.pump();

    expect(receivedMask, isNotNull);
    expect(receivedMask!.ranges, [const TextRange(start: 0, end: 6)]);
  });

  testWidgets('mask ranges track text edits through the controller', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'Secret text');
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    SpoilerRangeSet? lastMask;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpoilerTextFieldWrapper(
            config: SpoilerConfig(
              isEnabled: true,
              enableGestureReveal: false,
              enableFadeAnimation: false,
              particleConfig: const ParticleConfig(
                density: 0.0,
                speed: 0.0,
                color: Colors.white,
                maxParticleSize: 1.0,
              ),
            ),
            controller: controller,
            onRangesChanged: (mask) => lastMask = mask,
            builder: (context, contextMenuBuilder) => TextField(
              controller: controller,
              focusNode: focusNode,
              contextMenuBuilder: contextMenuBuilder,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    focusNode.requestFocus();
    await tester.pump();

    final editable = tester.state<EditableTextState>(find.byType(EditableText));
    editable.userUpdateTextEditingValue(
      editable.textEditingValue.copyWith(
        selection: const TextSelection(baseOffset: 7, extentOffset: 11),
      ),
      SelectionChangedCause.tap,
    );
    await tester.pump();

    editable.showToolbar();
    await tester.pump();
    await tester.tap(find.text('Spoiler'));
    await tester.pump();

    expect(lastMask!.ranges, [const TextRange(start: 7, end: 11)]);

    // Insert two characters before the masked range — it must shift.
    controller.text = 'XXSecret text';
    await tester.pump();

    expect(lastMask!.ranges, [const TextRange(start: 9, end: 13)]);

    // Deleting part of the masked text shrinks the range.
    controller.text = 'XXSecret txt';
    await tester.pump();

    expect(lastMask!.ranges, [const TextRange(start: 9, end: 12)]);
  });

  testWidgets('mask lives in SpoilerEditingController and hides glyphs', (
    tester,
  ) async {
    final controller = SpoilerEditingController(text: 'Secret text');
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    SpoilerRangeSet? lastMask;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpoilerTextFieldWrapper(
            config: SpoilerConfig(
              isEnabled: true,
              enableGestureReveal: false,
              enableFadeAnimation: false,
              particleConfig: const ParticleConfig(
                density: 0.0,
                speed: 0.0,
                color: Colors.white,
                maxParticleSize: 1.0,
              ),
            ),
            controller: controller,
            onRangesChanged: (mask) => lastMask = mask,
            builder: (context, contextMenuBuilder) => TextField(
              controller: controller,
              focusNode: focusNode,
              contextMenuBuilder: contextMenuBuilder,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    focusNode.requestFocus();
    await tester.pump();

    final editable = tester.state<EditableTextState>(find.byType(EditableText));
    editable.userUpdateTextEditingValue(
      editable.textEditingValue.copyWith(
        selection: const TextSelection(baseOffset: 0, extentOffset: 6),
      ),
      SelectionChangedCause.tap,
    );
    await tester.pump();

    editable.showToolbar();
    await tester.pump();
    await tester.tap(find.text('Spoiler'));
    await tester.pump();

    // Mask landed in the controller itself.
    expect(controller.mask.ranges, [const TextRange(start: 0, end: 6)]);
    expect(lastMask!.ranges, [const TextRange(start: 0, end: 6)]);

    // Edits shift the controller-owned mask — no listener bookkeeping.
    controller.text = 'XXSecret text';
    await tester.pump();
    expect(controller.mask.ranges, [const TextRange(start: 2, end: 8)]);

    // And the rendered spans hide the masked glyphs.
    final editableWidget = tester.widget<EditableText>(
      find.byType(EditableText),
    );
    final span = editableWidget.controller.buildTextSpan(
      context: tester.element(find.byType(EditableText)),
      style: editableWidget.style,
      withComposing: false,
    );
    final masked = span.children!.cast<TextSpan>().where(
      (s) => s.style?.color == Colors.transparent,
    );
    expect(masked.single.text, 'Secret');
  });

  testWidgets('Unspoiler appears on masked selections and removes range', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'Secret text');
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    SpoilerRangeSet? lastMask;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpoilerTextFieldWrapper(
            config: SpoilerConfig(
              isEnabled: true,
              enableGestureReveal: false,
              enableFadeAnimation: false,
              particleConfig: const ParticleConfig(
                density: 0.0,
                speed: 0.0,
                color: Colors.white,
                maxParticleSize: 1.0,
              ),
            ),
            controller: controller,
            onRangesChanged: (mask) => lastMask = mask,
            builder: (context, contextMenuBuilder) => TextField(
              controller: controller,
              focusNode: focusNode,
              contextMenuBuilder: contextMenuBuilder,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    focusNode.requestFocus();
    await tester.pump();

    final editable = tester.state<EditableTextState>(find.byType(EditableText));
    void selectRange(int start, int end) {
      editable.userUpdateTextEditingValue(
        editable.textEditingValue.copyWith(
          selection: TextSelection(baseOffset: start, extentOffset: end),
        ),
        SelectionChangedCause.tap,
      );
    }

    // No mask yet → no Unspoiler item.
    selectRange(0, 6);
    await tester.pump();
    editable.showToolbar();
    await tester.pump();
    expect(find.text('Unspoiler'), findsNothing);

    // Mask the range.
    await tester.tap(find.text('Spoiler'));
    await tester.pump();

    // Reselect overlapping text → Unspoiler shows.
    selectRange(2, 6);
    await tester.pump();
    editable.showToolbar();
    await tester.pump();
    expect(find.text('Unspoiler'), findsOneWidget);

    await tester.tap(find.text('Unspoiler'));
    await tester.pump();

    expect(lastMask!.ranges, [const TextRange(start: 0, end: 2)]);
  });

  testWidgets(
    'SpoilerTextFieldWrapper adds gesture detector only when enabled',
    (tester) async {
      Widget buildWrapper({required bool enableGestureReveal}) {
        return MaterialApp(
          home: Scaffold(
            body: SpoilerTextFieldWrapper(
              config: SpoilerConfig(
                isEnabled: true,
                enableGestureReveal: enableGestureReveal,
                enableFadeAnimation: false,
                particleConfig: const ParticleConfig(
                  density: 0.0,
                  speed: 0.0,
                  color: Colors.white,
                  maxParticleSize: 1.0,
                ),
              ),
              builder: (context, contextMenuBuilder) => const Text('secret'),
            ),
          ),
        );
      }

      final gestureDetector = find.descendant(
        of: find.byType(SpoilerTextFieldWrapper),
        matching: find.byType(GestureDetector),
      );

      await tester.pumpWidget(buildWrapper(enableGestureReveal: false));
      await tester.pump();
      expect(gestureDetector, findsNothing);

      await tester.pumpWidget(buildWrapper(enableGestureReveal: true));
      await tester.pump();
      expect(gestureDetector, findsOneWidget);
    },
  );
}
