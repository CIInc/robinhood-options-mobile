import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/alert_template.dart';
import 'package:robinhood_options_mobile/model/custom_alert.dart';
import 'package:robinhood_options_mobile/widgets/custom_alerts_widget.dart';
import 'package:robinhood_options_mobile/widgets/shared/alert_template_picker_sheet.dart';

void main() {
  group('AlertTemplateCatalog', () {
    test('contains all 5 curated multi-condition templates with valid rules',
        () {
      expect(AlertTemplateCatalog.defaults.length, 5);
      final ids = AlertTemplateCatalog.defaults.map((t) => t.id).toSet();
      expect(ids.length, 5);

      for (final template in AlertTemplateCatalog.defaults) {
        expect(template.hasValidThresholds, isTrue);
        expect(template.rules.length, greaterThanOrEqualTo(2));
        expect(template.dataSourceLabel.trim(), isNotEmpty);
        expect(template.triggerExplanation.trim(), isNotEmpty);
        // Supported AlertEditorPage cooldown options only.
        expect(
          [15, 60, 240, 1440],
          contains(template.defaultCooldownMinutes),
        );
        // Strictly descriptive monitoring rules (non-advisory invariant).
        final lower = template.triggerExplanation.toLowerCase();
        expect(lower, isNot(contains('buy ')));
        expect(lower, isNot(contains('sell ')));
      }
    });

    test('filters templates accurately by category', () {
      final options = AlertTemplateCatalog.filtered(
        AlertTemplateCategory.options,
      );
      expect(options.length, 2);
      expect(
        options.every((t) => t.category == AlertTemplateCategory.options),
        isTrue,
      );
      expect(
        AlertTemplateCatalog.filtered(null).length,
        AlertTemplateCatalog.defaults.length,
      );
    });

    test('validates thresholds and rejects negative or non-finite values', () {
      const invalid = AlertTemplate(
        id: 'bad',
        title: 'Bad',
        subtitle: 'Bad',
        triggerExplanation: 'Bad',
        dataSourceLabel: 'Test',
        category: AlertTemplateCategory.technical,
        logic: AlertLogic.all,
        rules: [
          SmartAlertRule(
            type: AlertType.rsi,
            condition: AlertCondition.below,
            value: -5,
          ),
        ],
      );
      expect(invalid.hasValidThresholds, isFalse);
      expect(
        () => invalid.toCustomAlert(userId: 'u1', symbol: 'AAPL'),
        throwsArgumentError,
      );

      const nonFinite = AlertTemplate(
        id: 'nan',
        title: 'NaN',
        subtitle: 'NaN',
        triggerExplanation: 'NaN',
        dataSourceLabel: 'Test',
        category: AlertTemplateCategory.technical,
        logic: AlertLogic.all,
        rules: [
          SmartAlertRule(
            type: AlertType.price,
            condition: AlertCondition.above,
            value: double.nan,
          ),
        ],
      );
      expect(nonFinite.hasValidThresholds, isFalse);
    });

    test('toCustomAlert hydrates normalized symbol, rules, logic, and defaults',
        () {
      final template = AlertTemplateCatalog.defaults.first;
      final alert = template.toCustomAlert(
        userId: 'user-1',
        symbol: ' aapl ',
        createdAt: DateTime(2026, 12, 27),
      );
      expect(alert.id, isEmpty);
      expect(alert.userId, 'user-1');
      expect(alert.symbol, 'AAPL');
      expect(alert.logic, template.logic);
      expect(alert.rules.length, template.rules.length);
      expect(alert.type, template.rules.first.type);
      expect(alert.condition, template.rules.first.condition);
      expect(alert.value, template.rules.first.value);
      expect(alert.priority, template.defaultPriority);
      expect(alert.cooldownMinutes, template.defaultCooldownMinutes);
      expect(alert.active, isTrue);
    });
  });

  group('AlertTemplatePickerSheet', () {
    testWidgets(
        'renders cleanly at 320px width, filters categories, and returns selection',
        (tester) async {
      tester.view.physicalSize = const Size(320, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      AlertTemplate? picked;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  picked = await showAlertTemplatePickerSheet(
                    context,
                    symbol: 'NVDA',
                  );
                },
                child: const Text('Open Picker'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Picker'));
      await tester.pumpAndSettle();

      expect(find.text('Alert Templates for NVDA'), findsOneWidget);
      expect(find.text('Oversold Support Bounce'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Filter by Options category
      await tester.tap(find.text('Options'));
      await tester.pumpAndSettle();
      expect(find.text('Short-Option Tested / Pin Proximity'), findsOneWidget);
      expect(find.text('Oversold Support Bounce'), findsNothing);
      expect(tester.takeException(), isNull);

      // Pick template
      await tester.tap(find.text('Short-Option Tested / Pin Proximity'));
      await tester.pumpAndSettle();
      expect(picked, isNotNull);
      expect(picked!.id, 'short_option_pin_proximity');
    });
  });

  group('AlertEditorPage template hydration', () {
    testWidgets('hydrates new alert form as Add Alert with editable rules',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: AlertEditorPage(
            initialSymbol: 'SPY',
            userId: 'u1',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Add Alert'), findsOneWidget);
      expect(find.byTooltip('Use Preset Template'), findsOneWidget);

      await tester.tap(find.byTooltip('Use Preset Template'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Oversold Support Bounce'));
      await tester.pumpAndSettle();

      // Still in Add Alert mode with hydrated dropdown values & rule cards
      expect(find.text('Add Alert'), findsOneWidget);
      expect(find.text('RSI'), findsOneWidget);
      expect(find.text('BELOW'), findsOneWidget);
      expect(find.text('Rule 1'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Rule 2'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Rule 2'), findsOneWidget);
      expect(find.text('DYNAMIC_THRESHOLD'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
