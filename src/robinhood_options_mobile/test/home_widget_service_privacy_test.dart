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
  });
}
