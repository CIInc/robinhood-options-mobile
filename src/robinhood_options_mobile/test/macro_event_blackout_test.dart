import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/services/macro_event_blackout_service.dart';
import 'package:robinhood_options_mobile/services/portfolio_alert_service.dart';
import 'package:robinhood_options_mobile/widgets/macro_blackout_badge.dart';

void main() {
  group('MacroEventBlackoutService', () {
    test('handles US Eastern EST vs EDT daylight saving transitions', () {
      // January 15, 8:30 AM EST -> 13:30 UTC (-5)
      final winterUtc =
          MacroEventBlackoutService.easternToUtc(2026, 1, 15, 8, 30);
      expect(winterUtc, DateTime.utc(2026, 1, 15, 13, 30));
      expect(MacroEventBlackoutService.isUsEasternDst(winterUtc), isFalse);
      expect(
        MacroEventBlackoutService.formatEasternTimestamp(winterUtc),
        'Jan 15 · 8:30 AM ET',
      );

      // July 15, 8:30 AM EDT -> 12:30 UTC (-4)
      final summerUtc =
          MacroEventBlackoutService.easternToUtc(2026, 7, 15, 8, 30);
      expect(summerUtc, DateTime.utc(2026, 7, 15, 12, 30));
      expect(MacroEventBlackoutService.isUsEasternDst(summerUtc), isTrue);
      expect(
        MacroEventBlackoutService.formatEasternTimestamp(summerUtc),
        'Jul 15 · 8:30 AM ET',
      );
    });

    test('enforces exact pre/post blackout boundaries', () {
      // FOMC at 2:00 PM EST (19:00 UTC) on Dec 16, 2026
      final fomcUtc =
          MacroEventBlackoutService.easternToUtc(2026, 12, 16, 14, 0);
      final catalysts = [
        MacroCatalystEvent(
          type: MacroCatalystType.fomc,
          label: 'FOMC Rate Decision',
          scheduledAtUtc: fomcUtc,
        ),
      ];

      // 61 minutes before -> allowed
      final beforeWindow = MacroEventBlackoutService.evaluateBlackout(
        enabled: true,
        preEventMinutes: 60,
        postEventMinutes: 30,
        catalysts: catalysts,
        now: fomcUtc.subtract(const Duration(minutes: 61)),
      );
      expect(beforeWindow.isBlocked, isFalse);
      expect(beforeWindow.isApproaching, isTrue);

      // Exactly 60 minutes before -> blocked
      final atStart = MacroEventBlackoutService.evaluateBlackout(
        enabled: true,
        preEventMinutes: 60,
        postEventMinutes: 30,
        catalysts: catalysts,
        now: fomcUtc.subtract(const Duration(minutes: 60)),
      );
      expect(atStart.isBlocked, isTrue);
      expect(atStart.rejectionReason, contains('FOMC Rate Decision'));

      // Exactly 30 minutes after -> blocked
      final atEnd = MacroEventBlackoutService.evaluateBlackout(
        enabled: true,
        preEventMinutes: 60,
        postEventMinutes: 30,
        catalysts: catalysts,
        now: fomcUtc.add(const Duration(minutes: 30)),
      );
      expect(atEnd.isBlocked, isTrue);

      // 31 minutes after -> allowed
      final afterWindow = MacroEventBlackoutService.evaluateBlackout(
        enabled: true,
        preEventMinutes: 60,
        postEventMinutes: 30,
        catalysts: catalysts,
        now: fomcUtc.add(const Duration(minutes: 31)),
      );
      expect(afterWindow.isBlocked, isFalse);
    });

    test('disabled gate does not block but surfaces approaching countdown', () {
      final cpiUtc =
          MacroEventBlackoutService.easternToUtc(2026, 12, 16, 8, 30);
      final catalysts = [
        MacroCatalystEvent(
          type: MacroCatalystType.cpi,
          label: 'US CPI Release',
          scheduledAtUtc: cpiUtc,
        ),
      ];

      final res = MacroEventBlackoutService.evaluateBlackout(
        enabled: false,
        catalysts: catalysts,
        now: cpiUtc.subtract(const Duration(minutes: 15)),
      );
      expect(res.isBlocked, isFalse);
      expect(res.isApproaching, isTrue);
      expect(res.activeEvent?.type, MacroCatalystType.cpi);
    });

    test('uses stale-calendar fallback when cached schedule is older than 7d',
        () {
      final now = DateTime.utc(2026, 12, 14, 15, 0);
      final staleCached = [
        MacroCatalystEvent(
          type: MacroCatalystType.cpi,
          label: 'Old CPI',
          scheduledAtUtc: DateTime.utc(2026, 11, 10, 13, 30),
          source: 'macroAssessment Cache',
        ),
      ];

      final staleSchedule = MacroEventBlackoutService.resolveSchedule(
        cachedEvents: staleCached,
        cachedSource: 'macroAssessment Cache',
        cachedUpdatedAt: now.subtract(const Duration(days: 10)),
        now: now,
      );
      expect(staleSchedule.isFromCache, isFalse);
      expect(staleSchedule.isStaleFallback, isTrue);
      expect(staleSchedule.provenanceLabel, contains('Stale Cache Fallback'));
      expect(staleSchedule.events, isNotEmpty);

      final freshSchedule = MacroEventBlackoutService.resolveSchedule(
        cachedEvents: staleCached,
        cachedSource: 'macroAssessment Cache',
        cachedUpdatedAt: now.subtract(const Duration(hours: 4)),
        now: now,
      );
      expect(freshSchedule.isFromCache, isTrue);
      expect(freshSchedule.isStaleFallback, isFalse);
      expect(freshSchedule.provenanceLabel, 'macroAssessment Cache');
    });
  });

  group('AgenticTradingConfig macro blackout serialization', () {
    test('round-trips macro blackout fields with safe defaults', () {
      final defaults = AgenticTradingConfig(
        strategyConfig: TradeStrategyConfig(),
      );
      expect(defaults.macroEventBlackoutEnabled, isFalse);
      expect(defaults.macroPreEventMinutes, 60);
      expect(defaults.macroPostEventMinutes, 30);

      final custom = defaults.copyWith(
        macroEventBlackoutEnabled: true,
        macroPreEventMinutes: 90,
        macroPostEventMinutes: 45,
      );
      final json = custom.toJson();
      expect(json['macroEventBlackoutEnabled'], isTrue);
      expect(json['macroPreEventMinutes'], 90);
      expect(json['macroPostEventMinutes'], 45);

      final restored = AgenticTradingConfig.fromJson(json);
      expect(restored.macroEventBlackoutEnabled, isTrue);
      expect(restored.macroPreEventMinutes, 90);
      expect(restored.macroPostEventMinutes, 45);
    });
  });

  group('PortfolioAlertService & MacroBlackoutBadge UI', () {
    test('emits Action Center hazard alert when catalyst is active', () {
      final fomcUtc =
          MacroEventBlackoutService.easternToUtc(2026, 12, 16, 14, 0);
      final result = MacroEventBlackoutService.evaluateBlackout(
        enabled: true,
        catalysts: [
          MacroCatalystEvent(
            type: MacroCatalystType.fomc,
            label: 'FOMC Rate Decision',
            scheduledAtUtc: fomcUtc,
          ),
        ],
        now: fomcUtc.subtract(const Duration(minutes: 20)),
      );

      final alerts = PortfolioAlertService.buildAlerts(
        instrumentPositions: const [],
        optionPositions: const [],
        macroBlackoutResult: result,
      );
      expect(alerts.any((a) => a.category == 'Macro'), isTrue);
      expect(
        alerts.firstWhere((a) => a.category == 'Macro').title,
        contains('Macro Blackout Active: FOMC'),
      );
    });

    testWidgets('MacroBlackoutBadge renders cleanly at 320px width',
        (tester) async {
      final fomcUtc =
          MacroEventBlackoutService.easternToUtc(2026, 12, 16, 14, 0);
      final result = MacroEventBlackoutService.evaluateBlackout(
        enabled: true,
        catalysts: [
          MacroCatalystEvent(
            type: MacroCatalystType.fomc,
            label: 'FOMC Rate Decision',
            scheduledAtUtc: fomcUtc,
          ),
        ],
        now: fomcUtc.subtract(const Duration(minutes: 20)),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 320,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MacroBlackoutBadge(result: result),
                  const SizedBox(height: 8),
                  MacroBlackoutBadge(result: result, expanded: true),
                ],
              ),
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Macro Blackout Active: FOMC'), findsWidgets);
    });
  });
}
