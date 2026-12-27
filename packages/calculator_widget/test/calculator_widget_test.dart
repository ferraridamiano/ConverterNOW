import 'package:calculator_widget/calculator_widget.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:translations/app_localizations.dart';

void main() {
  testWidgets('Enter computes the result and does not trigger paste', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.getData') {
        return <String, dynamic>{'text': 'e'};
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: Locale('en'),
        home: Scaffold(body: CalculatorWidget()),
      ),
    );
    await tester.pump();

    Future<void> typeKey(LogicalKeyboardKey key, String character) async {
      await tester.sendKeyDownEvent(key, character: character);
      await tester.sendKeyUpEvent(key);
    }

    await typeKey(LogicalKeyboardKey.digit2, '2');
    await typeKey(LogicalKeyboardKey.numpadAdd, '+');
    await typeKey(LogicalKeyboardKey.digit3, '3');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();

    final display = tester
        .widgetList<SelectableText>(find.byType(SelectableText))
        .first
        .data;
    expect(display, '5');
  });
}
