import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/widgets/custom_alerts_widget.dart';

void main() {
  group('CustomAlertsWidget editor validation', () {
    testWidgets(
        'rejects whitespace-only symbol and non-finite threshold values',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: ElevatedButton(
                onPressed: () {
                  CustomAlertsWidget.showAlertEditor(context);
                },
                child: const Text('Open Editor'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Editor'));
      await tester.pumpAndSettle();

      final symbolField = find.widgetWithText(TextFormField, 'Symbol');
      expect(symbolField, findsOneWidget);

      await tester.enterText(symbolField, '   ');

      final valueField = find.byType(TextFormField).last;
      await tester.enterText(valueField, 'NaN');

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(find.text('Required'), findsOneWidget);
      expect(find.text('Invalid number'), findsOneWidget);

      await tester.enterText(valueField, 'Infinity');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(find.text('Invalid number'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
