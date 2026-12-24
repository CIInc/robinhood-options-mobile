import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:home_widget/home_widget.dart';
import 'package:robinhood_options_mobile/model/portfolio.dart';
import 'package:robinhood_options_mobile/model/watchlist_item.dart';
import 'package:robinhood_options_mobile/model/group_watchlist_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class HomeWidgetService {
  static const String appGroupId =
      'group.com.robinhood_options_mobile'; // Will need to be configured in iOS/Android
  static const String androidWidgetName =
      'PortfolioWidget'; // Class name of Android WidgetProvider
  static const String iOSWidgetName = 'PortfolioWidget'; // Name of iOS Widget
  static const String maskedPlaceholder = r'$••••••';
  static const String _showBalancesPrefKey = 'show_balances';

  /// Reads the persisted balance-visibility preference when callers do not
  /// explicitly supply [showBalances].
  static Future<bool> _resolveShowBalances(bool? showBalances) async {
    if (showBalances != null) return showBalances;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_showBalancesPrefKey) ?? true;
  }

  /// Scrubs raw numeric portfolio dollar values from shared widget storage
  /// and forces `%`-only display mode.
  ///
  /// Uses `0.0` instead of `null` because `home_widget` on iOS treats Dart
  /// `null` as `NSNull()` and calls `UserDefaults.setValue(NSNull(), ...)`,
  /// which crashes with `SIGABRT` inside `CFPreferences`.
  static Future<void> scrubPortfolioBalances({
    double? changePercent,
    bool triggerWidgetReload = true,
  }) async {
    await HomeWidget.saveWidgetData<double>('portfolio_equity', 0.0);
    await HomeWidget.saveWidgetData<double>('portfolio_change', 0.0);
    await HomeWidget.saveWidgetData<bool>('portfolio_balances_hidden', true);
    await HomeWidget.saveWidgetData<String>(
        'portfolio_display_mode', 'percent_only');
    await HomeWidget.saveWidgetData<String>(
        'portfolio_equity_display', maskedPlaceholder);
    await HomeWidget.saveWidgetData<String>(
        'portfolio_change_display', maskedPlaceholder);
    if (changePercent != null) {
      await HomeWidget.saveWidgetData<double>(
          'portfolio_change_percent', changePercent);
    }

    if (triggerWidgetReload) {
      await HomeWidget.updateWidget(
        name: androidWidgetName,
        iOSName: iOSWidgetName,
      );
    }
  }

  /// Synchronizes widget storage privacy flags with [AccountStore.showBalances].
  /// Immediately scrubs cached raw dollar values when [showBalances] is `false`.
  static Future<void> syncPrivacyMode({required bool showBalances}) async {
    if (!showBalances) {
      await scrubPortfolioBalances();
      return;
    }
    await HomeWidget.saveWidgetData<bool>('portfolio_balances_hidden', false);
    await HomeWidget.saveWidgetData<String>('portfolio_display_mode', 'full');
    await HomeWidget.updateWidget(
      name: androidWidgetName,
      iOSName: iOSWidgetName,
    );
  }

  static Future<void> updatePortfolio(
    Portfolio portfolio, {
    bool? showBalances,
  }) async {
    final visible = await _resolveShowBalances(showBalances);
    final equity = portfolio.equity ?? 0;
    final previousClose = portfolio.equityPreviousClose ?? equity;
    final change = equity - previousClose;
    final changePercent = previousClose != 0 ? change / previousClose : 0.0;

    if (!visible) {
      await scrubPortfolioBalances(
        changePercent: changePercent,
        triggerWidgetReload: true,
      );
      return;
    }

    await HomeWidget.saveWidgetData<bool>('portfolio_balances_hidden', false);
    await HomeWidget.saveWidgetData<String>('portfolio_display_mode', 'full');
    await HomeWidget.saveWidgetData<double>('portfolio_equity', equity);
    await HomeWidget.saveWidgetData<double>('portfolio_change', change);
    await HomeWidget.saveWidgetData<double>(
        'portfolio_change_percent', changePercent);
    await HomeWidget.saveWidgetData<String>('portfolio_equity_display', '');
    await HomeWidget.saveWidgetData<String>('portfolio_change_display', '');

    await HomeWidget.updateWidget(
      name: androidWidgetName,
      iOSName: iOSWidgetName,
    );
  }

  static Future<void> updateWatchlist(List<WatchlistItem> items) async {
    final List<Map<String, dynamic>> watchlistData = items.take(5).map((item) {
      String symbol = '';
      double price = 0.0;
      double changePercent = 0.0;

      if (item.instrumentObj != null) {
        symbol = item.instrumentObj!.symbol;
        price = item.instrumentObj!.quoteObj?.lastTradePrice ?? 0.0;
        // Calculate change if available
        if (item.instrumentObj!.quoteObj != null) {
          final previousClose =
              item.instrumentObj!.quoteObj!.previousClose ?? 0.0;
          if (previousClose != 0) {
            changePercent = (price - previousClose) / previousClose;
          }
        }
      }

      return {
        'symbol': symbol,
        'price': price,
        'changePercent': changePercent,
      };
    }).toList();

    await HomeWidget.saveWidgetData<String>(
        'watchlist_data', jsonEncode(watchlistData));

    await HomeWidget.updateWidget(
      name: 'WatchlistWidget',
      iOSName: 'WatchlistWidget',
    );
  }

  static Future<void> updateGroupWatchlist(GroupWatchlist groupWatchlist,
      Map<String, Map<String, dynamic>> quoteData) async {
    final List<Map<String, dynamic>> watchlistData =
        groupWatchlist.symbols.take(5).map((symbol) {
      final symbolQuote = quoteData[symbol.symbol];
      final price = symbolQuote?['lastTradePrice'] as double? ?? 0.0;
      final previousClose = symbolQuote?['previousClose'] as double? ?? 0.0;
      final changePercent =
          previousClose != 0 ? (price - previousClose) / previousClose : 0.0;

      return {
        'symbol': symbol.symbol,
        'price': price,
        'changePercent': changePercent,
      };
    }).toList();

    await HomeWidget.saveWidgetData<String>(
        'group_watchlist_data', jsonEncode(watchlistData));
    await HomeWidget.saveWidgetData<String>(
        'group_watchlist_name', groupWatchlist.name);
    await HomeWidget.saveWidgetData<String>(
        'group_watchlist_id', groupWatchlist.id);
    await HomeWidget.saveWidgetData<String>(
        'group_watchlist_group_id', groupWatchlist.groupId);

    await HomeWidget.updateWidget(
      name: 'WatchlistWidget',
      iOSName: 'WatchlistWidget',
    );
  }

  static Future<void> setSelectedGroupWatchlist(
      String? groupId, String? watchlistId) async {
    final prefs = await SharedPreferences.getInstance();
    if (groupId != null && watchlistId != null) {
      await prefs.setString(
          'widget_selected_group_watchlist', '$groupId:$watchlistId');
    } else {
      await prefs.remove('widget_selected_group_watchlist');
    }
  }

  static Future<void> updateTradeSignals(
      List<Map<String, dynamic>> signals) async {
    final List<Map<String, dynamic>> signalsData =
        signals.take(5).map((signal) {
      final symbol = signal['symbol'] as String? ?? 'N/A';
      final signalType = signal['signal'] as String? ?? 'HOLD';
      final multiIndicatorResult =
          signal['multiIndicatorResult'] as Map<String, dynamic>?;
      final strength = multiIndicatorResult?['signalStrength'] as int? ?? 0;

      return {
        'symbol': symbol,
        'signalType': signalType,
        'strength': strength,
      };
    }).toList();

    final jsonString = jsonEncode(signalsData);
    debugPrint(
        'HomeWidgetService: Updating trade signals widget with ${signalsData.length} signals');
    debugPrint('HomeWidgetService: JSON data: $jsonString');

    await HomeWidget.saveWidgetData<String>('trade_signals_data', jsonString);

    await HomeWidget.updateWidget(
      name: androidWidgetName,
      iOSName: 'TradeSignalsWidget',
    );

    debugPrint('HomeWidgetService: Trade signals widget update completed');
  }

  static Future<Map<String, String>?> getSelectedGroupWatchlist() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString('widget_selected_group_watchlist');
    if (value != null) {
      final parts = value.split(':');
      if (parts.length == 2) {
        return {'groupId': parts[0], 'watchlistId': parts[1]};
      }
    }
    return null;
  }
}
