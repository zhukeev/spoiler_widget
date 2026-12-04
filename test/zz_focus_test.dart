import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spoiler_widget/src/models/spoiler_configs.dart';
import 'package:spoiler_widget/src/spoiler_editing_controller.dart';
import 'package:spoiler_widget/src/spoiler_text_field_wrapper.dart';

void main() {
  testWidgets('zz focus: tap focuses the field', (tester) async {
    final controller = SpoilerEditingController(text: 'Secret text');
    addTearDown(controller.dispose);
    final focusNode = FocusNode();
    addTearDown(focusNode.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              child: SpoilerTextFieldWrapper(
                config: SpoilerConfig(
                  isEnabled: true,
                  enableGestureReveal: true,
                  particleConfig: const ParticleConfig(
                    density: 0.3,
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
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    debugPrint('before tap: focused=${focusNode.hasFocus}');
    await tester.tap(find.byType(TextField));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    debugPrint('after tap: focused=${focusNode.hasFocus}');

    // typing test
    if (focusNode.hasFocus) {
      await tester.enterText(find.byType(TextField), 'typed text');
      debugPrint('after enterText: "${controller.text}"');
    }
  });
}
