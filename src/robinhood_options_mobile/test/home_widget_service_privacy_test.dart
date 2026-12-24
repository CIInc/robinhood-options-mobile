import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/portfolio.dart';
import 'package:robinhood_options_mobile/services/home_widget_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const homeWidgetChannel = MethodChannel('home_widget');
  final Map<String, dynamic> storedWidgetData = {};
  int updateWidgetCalls = 0;

  setUp(() {
    storedWidgetData.clear();
    updateWidgetCalls = 0;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(homeWidgetChannel, (call) async {
      switch (call.method) {
        case 'saveWidgetData':
          final args = Map<String, dynamic>.from(call.arguments as Map);
          final id = args['id'] as String;
          storedWidgetData[id] = args['data'];
          return true;
        case 'updateWidget':
          updateWidgetCalls++;
          return true;
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(homeWidgetChannel, null);
  });

  Portfolio makePortfolio({
    required double equity,
    required double previousClose,
  }) {
    return Portfolio(
      '',
      '',
      DateTime(2026, 12, 23),
      equity,
      equity,
      equity,
      equity,
      equity,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      previousClose,
      previousClose,
      previousClose,
      previousClose,
      null,
      null,
      null,
      DateTime(2026, 12, 23),
    );
  }

  group('HomeWidgetService privacy masking', () {
    test('writes full numeric portfolio values when showBalances is true',
        () async {
      final portfolio = makePortfolio(equity: 12500.0, previousClose: 12000.0);

      await HomeWidgetService.updatePortfolio(portfolio, showBalances: true);

      expect(storedWidgetData['portfolio_balances_hidden'], false);
      expect(storedWidgetData['portfolio_display_mode'], 'full');
      expect(storedWidgetData['portfolio_equity'], 12500.0);
      expect(storedWidgetData['portfolio_change'], 500.0);
      expect(storedWidgetData['portfolio_change_percent'],
          closeTo(500.0 / 12000.0, 0.0001));
      expect(storedWidgetData['portfolio_equity_display'], '');
      expect(storedWidgetData['portfolio_change_display'], '');
      expect(updateWidgetCalls, 1);
    });

    test('scrubs raw dollar values and uses percent_only when masked',
        () async {
      final portfolio = makePortfolio(equity: 50000.0, previousClose: 48000.0);
      await HomeWidgetService.updatePortfolio(portfolio, showBalances: true);
      expect(storedWidgetData['portfolio_equity'], 50000.0);

      // Mask via explicit parameter
      await HomeWidgetService.updatePortfolio(portfolio, showBalances: false);

      expect(storedWidgetData['portfolio_balances_hidden'], true);
      expect(storedWidgetData['portfolio_display_mode'], 'percent_only');
      expect(storedWidgetData['portfolio_equity'], 0.0);
      expect(storedWidgetData['portfolio_change'], 0.0);
      expect(storedWidgetData['portfolio_equity_display'], r'$••••••');
      expect(storedWidgetData['portfolio_change_display'], r'$••••••');
      expect(storedWidgetData['portfolio_change_percent'],
          closeTo(2000.0 / 48000.0, 0.0001));
      expect(updateWidgetCalls, 2);
      expect(storedWidgetData.values.every((v) => v != null), true);
    });

    test('reads persisted show_balances preference when omitted', () async {
      SharedPreferences.setMockInitialValues({'show_balances': false});
      final portfolio = makePortfolio(equity: 10000.0, previousClose: 10500.0);

      await HomeWidgetService.updatePortfolio(portfolio);

      expect(storedWidgetData['portfolio_balances_hidden'], true);
      expect(storedWidgetData['portfolio_equity'], 0.0);
      expect(storedWidgetData['portfolio_change'], 0.0);
      expect(storedWidgetData['portfolio_change_percent'],
          closeTo(-500.0 / 10500.0, 0.0001));
    });

    test('syncPrivacyMode immediately scrubs existing widget storage',
        () async {
      final portfolio = makePortfolio(equity: 25000.0, previousClose: 25000.0);
      await HomeWidgetService.updatePortfolio(portfolio, showBalances: true);
      expect(storedWidgetData['portfolio_equity'], 25000.0);

      await HomeWidgetService.syncPrivacyMode(showBalances: false);

      expect(storedWidgetData['portfolio_balances_hidden'], true);
      expect(storedWidgetData['portfolio_equity'], 0.0);
      expect(storedWidgetData['portfolio_change'], 0.0);
      expect(storedWidgetData['portfolio_equity_display'], r'$••••••');
      expect(storedWidgetData.values.every((v) => v != null), true);
    });

    test(
        'computeMarketStatus classifies open, pre, after-hours, weekend & holiday',
        () {
      // Tuesday Dec 22, 2026 11:00 AM EST (16:00 UTC) -> Open
      expect(
        HomeWidgetService.computeMarketStatus(DateTime.utc(2026, 12, 22, 16, 0))
            .code,
        'OPEN',
      );
      // Tuesday Dec 22, 2026 7:00 AM EST (12:00 UTC) -> Pre-mkt
      expect(
        HomeWidgetService.computeMarketStatus(DateTime.utc(2026, 12, 22, 12, 0))
            .code,
        'PRE_MKT',
      );
      // Tuesday Dec 22, 2026 5:00 PM EST (22:00 UTC) -> After-hrs
      expect(
        HomeWidgetService.computeMarketStatus(DateTime.utc(2026, 12, 22, 22, 0))
            .code,
        'AFTER_HRS',
      );
      // Saturday Dec 26, 2026 11:00 AM EST (16:00 UTC) -> Closed
      expect(
        HomeWidgetService.computeMarketStatus(DateTime.utc(2026, 12, 26, 16, 0))
            .code,
        'CLOSED',
      );
      // Christmas Day Dec 25, 2026 11:00 AM EST (16:00 UTC) -> Closed
      expect(
        HomeWidgetService.computeMarketStatus(DateTime.utc(2026, 12, 25, 16, 0))
            .code,
        'CLOSED',
      );
    });

    test('updatePortfolio stores market_status and last_updated metadata',
        () async {
      final ts = DateTime.utc(2026, 12, 22, 16, 0);
      final portfolio = makePortfolio(equity: 15000.0, previousClose: 14800.0);
      await HomeWidgetService.updatePortfolio(
        portfolio,
        showBalances: true,
        now: ts,
      );

      expect(storedWidgetData['market_status'], 'OPEN');
      expect(storedWidgetData['market_status_label'], 'Open');
      expect(storedWidgetData['portfolio_last_updated_ms'],
          ts.millisecondsSinceEpoch);
    });

    test('syncWidgetConfiguration scrubs dollars on percentOnly override',
        () async {
      final portfolio = makePortfolio(equity: 33000.0, previousClose: 32000.0);
      await HomeWidgetService.updatePortfolio(portfolio, showBalances: true);
      expect(storedWidgetData['portfolio_equity'], 33000.0);

      await HomeWidgetService.syncWidgetConfiguration(
        privacyMode: 'percentOnly',
        accountScope: 'paper',
        watchlistId: 'wl_core',
      );

      expect(storedWidgetData['widget_privacy_mode_override'], 'percentOnly');
      expect(storedWidgetData['widget_account_scope'], 'paper');
      expect(storedWidgetData['widget_configured_watchlist_id'], 'wl_core');
      expect(storedWidgetData['portfolio_balances_hidden'], true);
      expect(storedWidgetData['portfolio_equity'], 0.0);
      expect(storedWidgetData['portfolio_change'], 0.0);
    });

    test(
        'snoozeTrailingStop clamps duration and syncPendingApprovalsCount clamps negative',
        () async {
      final now = DateTime.utc(2026, 12, 24, 15, 0);
      final until = await HomeWidgetService.snoozeTrailingStop(
        duration: const Duration(minutes: 240),
        now: now,
      );
      expect(until.difference(now).inMinutes, 120);
      expect(storedWidgetData['trailing_stop_snooze_until_ms'],
          until.millisecondsSinceEpoch.toDouble());

      await HomeWidgetService.syncPendingApprovalsCount(-3);
      expect(storedWidgetData['pending_approvals_count'], 0);

      await HomeWidgetService.syncPendingApprovalsCount(4);
      expect(storedWidgetData['pending_approvals_count'], 4);
    });

    test('handleNotificationQuickAction handles snooze, mute & review safely',
        () async {
      final now = DateTime.utc(2026, 12, 24, 15, 0);
      expect(
        await HomeWidgetService.handleNotificationQuickAction('snooze_15m',
            now: now),
        isNull,
      );
      expect(
        storedWidgetData['trailing_stop_snooze_until_ms'],
        now.add(const Duration(minutes: 15)).millisecondsSinceEpoch.toDouble(),
      );

      expect(
        await HomeWidgetService.handleNotificationQuickAction('mute_today',
            now: now),
        isNull,
      );
      expect(storedWidgetData['alerts_muted_date'], '2026-12-24');

      expect(
        await HomeWidgetService.handleNotificationQuickAction(
          'review_proposal',
          now: now,
        ),
        'realizealpha://approvals',
      );
    });
  });
}
