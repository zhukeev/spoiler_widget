// ignore_for_file: deprecated_member_use_from_same_package

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/models/spoiler_range_set.dart';
import 'package:spoiler_widget/src/models/spoiler_controller.dart';
import 'package:spoiler_widget/src/spoiler_editing_controller.dart';
import 'package:spoiler_widget/src/spoiler_text_field_wrapper.dart';

void main() {
  testWidgets('SpoilerTextFieldWrapper adds menu item and reports mask', (
    tester,
  ) async {
    final controller = SpoilerEditingController(text: 'Secret text');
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
              fadeConfig: null,
              enableGestureReveal: true,
              particleConfig: const ParticleConfig(
                density: 0.0,
                color: Colors.white,
                maxParticleSize: 1.0,
              ),
            ),
            controller: controller,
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
              fadeConfig: null,
              enableGestureReveal: false,
              particleConfig: const ParticleConfig(
                density: 0.0,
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
              fadeConfig: null,
              enableGestureReveal: false,
              particleConfig: const ParticleConfig(
                density: 0.0,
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

  testWidgets('re-masking after Unspoiler re-enables the spoiler', (
    tester,
  ) async {
    final controller = SpoilerEditingController(text: 'Secret text');
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    SpoilerConfig buildConfig() => SpoilerConfig(
      isEnabled: true,
      enableGestureReveal: false,
      particleConfig: const ParticleConfig(
        density: 0.1,
        color: Colors.white,
        maxParticleSize: 1.0,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpoilerTextFieldWrapper(
            config: buildConfig(),
            controller: controller,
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

    // A ticker's clock starts on its first delivered frame — pump a settle
    // frame first so the duration pump actually advances the animation.
    Future<void> playAnimations() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
    }

    // Mask [0,6).
    selectRange(0, 6);
    await tester.pump();
    editable.showToolbar();
    await tester.pump();
    await tester.tap(find.text('Spoiler'));
    await playAnimations();
    expect(controller.mask.ranges, [const TextRange(start: 0, end: 6)]);

    // Remove it — the fade-out plays, then _stopAll disables the spoiler.
    selectRange(0, 6);
    await tester.pump();
    editable.showToolbar();
    await tester.pump();
    await tester.tap(find.text('Unspoiler'));
    await playAnimations();
    expect(controller.mask.isEmpty, isTrue);
    expect(controller.isRevealed, isTrue);

    final state = tester.state<State<SpoilerTextFieldWrapper>>(
      find.byType(SpoilerTextFieldWrapper),
    );
    final spoiler = (state as dynamic).spoilerController as SpoilerController;
    expect(spoiler.isEnabled, isFalse);

    // Mask the same range again — must re-enable.
    selectRange(0, 6);
    await tester.pump();
    editable.showToolbar();
    await tester.pump();
    await tester.tap(find.text('Spoiler'));

    // The reveal fade must actually animate (the circled mask transition),
    // not snap on instantly.
    await tester.pump();
    expect(spoiler.isFading, isTrue);
    await tester.pump(const Duration(milliseconds: 50));
    expect(spoiler.isFading, isTrue);

    await tester.pump(const Duration(milliseconds: 800));

    expect(controller.mask.ranges, [const TextRange(start: 0, end: 6)]);
    expect(spoiler.isEnabled, isTrue);
    expect(spoiler.isInitialized, isTrue);
    expect(controller.isRevealed, isFalse);
  });

  testWidgets('Unspoiler appears on masked selections and removes range', (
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
              fadeConfig: null,
              enableGestureReveal: false,
              particleConfig: const ParticleConfig(
                density: 0.0,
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
    'SpoilerTextFieldWrapper listens for taps only when enabled and masked',
    (tester) async {
      final controller = SpoilerEditingController(text: 'secret');
      addTearDown(controller.dispose);

      Widget buildWrapper({
        required bool enableGestureReveal,
        required bool hasMask,
      }) {
        return MaterialApp(
          home: Scaffold(
            body: SpoilerTextFieldWrapper(
              config: SpoilerConfig(
                isEnabled: true,
                fadeConfig: null,
                enableGestureReveal: enableGestureReveal,
                particleConfig: const ParticleConfig(
                  density: 0.0,
                  color: Colors.white,
                  maxParticleSize: 1.0,
                ),
              ),
              controller: controller,
              builder: (context, contextMenuBuilder) => const Text('secret'),
            ),
          ),
        );
      }

      final listener = find.descendant(
        of: find.byType(SpoilerTextFieldWrapper),
        matching: find.byType(Listener),
      );

      // The Listener is always in the tree — adding it with the first
      // spoiler would remount the field — but it is inert until needed.
      void expectListening(bool listening) {
        final widget = tester.widget<Listener>(listener);
        expect(widget.onPointerDown, listening ? isNotNull : isNull);
        expect(widget.onPointerUp, listening ? isNotNull : isNull);
        expect(
          widget.behavior,
          listening
              ? HitTestBehavior.translucent
              : HitTestBehavior.deferToChild,
        );
      }

      // No gesture reveal → inert.
      await tester.pumpWidget(
        buildWrapper(enableGestureReveal: false, hasMask: false),
      );
      await tester.pump();
      expectListening(false);

      // Gesture reveal but no mask → inert (toggle is a no-op).
      await tester.pumpWidget(
        buildWrapper(enableGestureReveal: true, hasMask: false),
      );
      await tester.pump();
      expectListening(false);

      // Gesture reveal with a mask → listening.
      controller.mask = controller.mask.add(const TextRange(start: 0, end: 6));
      await tester.pumpWidget(
        buildWrapper(enableGestureReveal: true, hasMask: true),
      );
      await tester.pump();
      expectListening(true);
    },
  );

  testWidgets('tap on the mask toggles reveal, long-press does not', (
    tester,
  ) async {
    final controller = SpoilerEditingController(text: 'Secret text');
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpoilerTextFieldWrapper(
            config: SpoilerConfig(
              isEnabled: true,
              fadeConfig: null,
              enableGestureReveal: true,
              particleConfig: const ParticleConfig(
                density: 0.1,
                color: Colors.white,
                maxParticleSize: 1.0,
              ),
            ),
            controller: controller,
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

    final state = tester.state<State<SpoilerTextFieldWrapper>>(
      find.byType(SpoilerTextFieldWrapper),
    );
    final spoiler = (state as dynamic).spoilerController as SpoilerController;

    // Mask the field so the long-press reveal is armed.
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
    expect(spoiler.isEnabled, isTrue);

    // Press inside the masked region (spoiler bounds, mapped to global).
    final origin = tester.getTopLeft(find.byType(SpoilerTextFieldWrapper));
    final maskCenter = origin + spoiler.spoilerBounds.center;

    // A tap toggles the reveal.
    await tester.tapAt(maskCenter);
    await tester.pump();
    expect(spoiler.isEnabled, isFalse);
    expect(controller.isRevealed, isTrue);

    // A second tap re-masks.
    await tester.tapAt(maskCenter);
    await tester.pump();
    expect(spoiler.isEnabled, isTrue);
    expect(controller.isRevealed, isFalse);

    // A long-press stays reserved for selection — no toggle.
    final gesture = await tester.startGesture(maskCenter);
    await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
    expect(spoiler.isEnabled, isTrue);
    expect(controller.isRevealed, isFalse);
    await gesture.up();
    await tester.pump();
  });

  testWidgets('disable keeps particles and clip alive through fade-out', (
    tester,
  ) async {
    final controller = SpoilerEditingController(text: 'Secret text');
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpoilerTextFieldWrapper(
            config: SpoilerConfig(
              isEnabled: true,
              enableGestureReveal: true,
              particleConfig: const ParticleConfig(
                density: 0.1,
                color: Colors.white,
                maxParticleSize: 1.0,
              ),
            ),
            controller: controller,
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

    final state = tester.state<State<SpoilerTextFieldWrapper>>(
      find.byType(SpoilerTextFieldWrapper),
    );
    final spoiler = (state as dynamic).spoilerController as SpoilerController;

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
    // Settle frame then duration pump so the reveal fade actually ticks.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(spoiler.isEnabled, isTrue);
    expect(spoiler.isFading, isFalse);
    expect(controller.isRevealed, isFalse);

    // Tap to reveal — the fade-out must keep drawing through the reverse.
    final origin = tester.getTopLeft(find.byType(SpoilerTextFieldWrapper));
    final maskCenter = origin + spoiler.spoilerBounds.center;
    await tester.tapAt(maskCenter);
    await tester.pump();

    // Mid-reverse invariants.
    expect(
      spoiler.isEnabled,
      isTrue,
      reason: 'stopAll must defer to reverse end',
    );
    expect(spoiler.isFading, isTrue);
    expect(controller.isRevealed, isTrue);
    expect(spoiler.particleCount, greaterThan(0));

    await tester.pump(const Duration(milliseconds: 150));
    expect(spoiler.isEnabled, isTrue);
    expect(spoiler.isFading, isTrue);

    // Center-tap reveals run near the full 550ms base duration
    // (position-dependent scaling shrinks only off-center taps).
    await tester.pump(const Duration(milliseconds: 500));
    expect(spoiler.isEnabled, isFalse);
    expect(spoiler.isFading, isFalse);
    expect(controller.isRevealed, isTrue);
  });

  testWidgets('masking a second range does not restart the reveal sweep', (
    tester,
  ) async {
    final controller = SpoilerEditingController(text: 'Secret text here');
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpoilerTextFieldWrapper(
            config: SpoilerConfig(
              isEnabled: true,
              enableGestureReveal: false,
              particleConfig: const ParticleConfig(
                density: 0.1,
                color: Colors.white,
                maxParticleSize: 1.0,
              ),
            ),
            controller: controller,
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

    final state = tester.state<State<SpoilerTextFieldWrapper>>(
      find.byType(SpoilerTextFieldWrapper),
    );
    final spoiler = (state as dynamic).spoilerController as SpoilerController;

    final editable = tester.state<EditableTextState>(find.byType(EditableText));
    void selectRange(int start, int end) {
      editable.userUpdateTextEditingValue(
        editable.textEditingValue.copyWith(
          selection: TextSelection(baseOffset: start, extentOffset: end),
        ),
        SelectionChangedCause.tap,
      );
    }

    // Mask [0,6) and let its reveal sweep complete.
    selectRange(0, 6);
    await tester.pump();
    editable.showToolbar();
    await tester.pump();
    await tester.tap(find.text('Spoiler'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    expect(spoiler.isFading, isFalse);
    expect(controller.mask.ranges.length, 1);

    // Mask [7,12) — the existing coverage must not re-sweep from 0.
    selectRange(7, 12);
    await tester.pump();
    editable.showToolbar();
    await tester.pump();
    await tester.tap(find.text('Spoiler'));
    await tester.pump();

    expect(spoiler.isEnabled, isTrue);
    expect(
      spoiler.isFading,
      isFalse,
      reason: 're-enable must not restart the sweep',
    );
    expect(controller.mask.ranges.length, 2);
  });

  testWidgets('tap during fade-out bounces the circle back to masked', (
    tester,
  ) async {
    final controller = SpoilerEditingController(text: 'Secret text');
    final focusNode = FocusNode();
    addTearDown(controller.dispose);
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpoilerTextFieldWrapper(
            config: SpoilerConfig(
              isEnabled: true,
              enableGestureReveal: true,
              particleConfig: const ParticleConfig(
                density: 0.1,
                color: Colors.white,
                maxParticleSize: 1.0,
              ),
            ),
            controller: controller,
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

    final state = tester.state<State<SpoilerTextFieldWrapper>>(
      find.byType(SpoilerTextFieldWrapper),
    );
    final spoiler = (state as dynamic).spoilerController as SpoilerController;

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
    await tester.pump(const Duration(milliseconds: 800));
    expect(spoiler.isEnabled, isTrue);
    expect(spoiler.isFading, isFalse);

    final origin = tester.getTopLeft(find.byType(SpoilerTextFieldWrapper));
    final maskCenter = origin + spoiler.spoilerBounds.center;

    // Tap → fade-out begins.
    await tester.tapAt(maskCenter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(spoiler.isFading, isTrue);
    expect(spoiler.isRevealing, isTrue);

    // Tap again mid-reverse — the circle must bounce back toward masked
    // instead of being dropped or continuing the reveal.
    await tester.tapAt(maskCenter);
    await tester.pump();
    expect(spoiler.isEnabled, isTrue);
    expect(spoiler.isRevealing, isFalse, reason: 'direction must flip upward');

    await tester.pump(const Duration(milliseconds: 800));
    expect(spoiler.isEnabled, isTrue);
    expect(spoiler.isFading, isFalse);
    expect(controller.isRevealed, isFalse);
  });

  testWidgets('extraControllers key masks to their own editables', (
    tester,
  ) async {
    final c1 = SpoilerEditingController(text: 'hello one')
      ..mask = SpoilerRangeSet([const TextRange(start: 0, end: 5)]);
    final c2 = SpoilerEditingController(text: 'world two')
      ..mask = SpoilerRangeSet([const TextRange(start: 0, end: 5)]);
    final f1 = FocusNode();
    final f2 = FocusNode();
    addTearDown(c1.dispose);
    addTearDown(c2.dispose);
    addTearDown(f1.dispose);
    addTearDown(f2.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SpoilerTextFieldWrapper(
            config: SpoilerConfig(
              isEnabled: true,
              fadeConfig: null,
              enableGestureReveal: true,
              particleConfig: const ParticleConfig(
                density: 0.1,
                color: Colors.white,
                maxParticleSize: 1.0,
              ),
            ),
            controller: c1,
            extraControllers: [c2],
            builder: (context, contextMenuBuilder) => Column(
              children: [
                TextField(
                  controller: c1,
                  focusNode: f1,
                  contextMenuBuilder: contextMenuBuilder,
                ),
                TextField(controller: c2, focusNode: f2),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    final state = tester.state<State<SpoilerTextFieldWrapper>>(
      find.byType(SpoilerTextFieldWrapper),
    );
    final spoiler = (state as dynamic).spoilerController as SpoilerController;

    // The mask spans both fields — bounds reach into the second field's
    // vertical extent, which running-offset ranges could never express
    // without offset arithmetic.
    final wrapperTop = tester.getTopLeft(find.byType(SpoilerTextFieldWrapper));
    final field2Top = tester.getTopLeft(find.byType(TextField).at(1));
    final field2LocalTop = field2Top.dy - wrapperTop.dy;
    expect(spoiler.spoilerBounds.top, lessThan(field2LocalTop));
    expect(spoiler.spoilerBounds.bottom, greaterThan(field2LocalTop));
    expect(c1.isRevealed, isFalse);
    expect(c2.isRevealed, isFalse);

    // Tap inside the second field's masked glyphs — one shared reveal
    // state flips both controllers.
    final editable2 = tester
        .state<EditableTextState>(find.byType(EditableText).at(1))
        .renderEditable;
    final maskBox = editable2
        .getBoxesForSelection(
          const TextSelection(baseOffset: 0, extentOffset: 5),
        )
        .first;
    await tester.tapAt(editable2.localToGlobal(maskBox.toRect().center));
    await tester.pump();

    expect(spoiler.isEnabled, isFalse);
    expect(c1.isRevealed, isTrue);
    expect(c2.isRevealed, isTrue);

    // Clearing the extra controller's mask shrinks coverage back to the
    // first field — its rebuild path is wired the same as the primary's.
    c2.mask = const SpoilerRangeSet.empty();
    await tester.pump();
    await tester.pump();
    expect(spoiler.spoilerBounds.bottom, lessThanOrEqualTo(field2LocalTop));
  });
}
