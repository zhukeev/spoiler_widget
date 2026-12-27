// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:example/main.dart';
import 'package:example/pages/balance_page.dart';
import 'package:example/pages/playground/playground_page.dart';
import 'package:example/pages/spoiler_chat_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('MainApp shows demo list', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MainApp());

    // Verify that the demo list is shown.
    expect(find.text('Spoiler Widget Demos'), findsOneWidget);
    expect(find.text('Playground'), findsOneWidget);
    expect(find.text('Chat'), findsOneWidget);
  });

  test('web links name a demo', () async {
    expect(demoFromLink(Uri.parse('https://x/')), isNull);
    expect(demoFromLink(Uri.parse('https://x/?demo=nope')), isNull);

    final balance = demoFromLink(Uri.parse('https://x/?demo=balance'));
    expect(await balance!(), isA<BalancePage>());

    final chat = demoFromLink(Uri.parse('https://x/?demo=chat'));
    expect(await chat!(), isA<SpoilerChatPage>());

    final sequins = demoFromLink(
      Uri.parse('https://x/?demo=playground&effect=sequins'),
    );
    final page = await sequins!() as PlaygroundPage;
    expect(page.initialEffect, 'sequins');
  });
}
