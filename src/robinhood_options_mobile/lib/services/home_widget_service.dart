import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:home_widget/home_widget.dart';
import 'package:robinhood_options_mobile/model/portfolio.dart';
import 'package:robinhood_options_mobile/model/watchlist_item.dart';
import 'package:robinhood_options_mobile/model/group_watchlist_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MarketSessionStatus {
  final String code; // OPEN, PRE_MKT, AFTER_HRS, CLOSED
  final String label; // Open, Pre-mkt, After-hrs, Closed

  const MarketSessionStatus({
    required this.code,
    required this.label,
  });

  static const open = MarketSessionStatus(code: 'OPEN', label: 'Open');
  static const preMarket =
      MarketSessionStatus(code: 'PRE_MKT', label: 'Pre-mkt');
  static const afterHours =
      MarketSessionStatus(code: 'AFTER_HRS', label: 'After-hrs');
  static const closed = MarketSessionStatus(code: 'CLOSED', label: 'Closed');
}

class HomeWidgetService {
  static const String appGroupId =
      'group.com.robinhood_options_mobile'; // Will need to be configured in iOS/Android
  static const String androidWidgetName =
      'PortfolioWidget'; // Class name of Android WidgetProvider
  static const String iOSWidgetName = 'PortfolioWidget'; // Name of iOS Widget
  static const String maskedPlaceholder = r'$••••••';
  static const String _showBalancesPrefKey = 'show_balances';

  /// Returns true if [utcDate] falls on a standard US equity market holiday.
  static bool _isUsMarketHoliday(DateTime etDate) {
    final m = etDate.month;
    final d = etDate.day;
    // Fixed-date holidays (New Year's Day, Juneteenth, Independence Day, Christmas)
    if ((m == 1 && d == 1) ||
        (m == 6 && d == 19) ||
        (m == 7 && d == 4) ||
        (m == 12 && d == 25)) {
      return true;
    }
    return false;
  }

  /// Determines approximate US Eastern DST offset (-4 EDT, -5 EST) for [utc].
  static int _usEasternOffsetHours(DateTime utc) {
    final y = utc.year;
    // 2nd Sunday in March at 07:00 UTC -> DST starts
    final march1 = DateTime.utc(y, 3, 1);
    final marchFirstSun = 1 + ((7 - march1.weekday) % 7);
    final dstStart = DateTime.utc(y, 3, marchFirstSun + 7, 7);
    // 1st Sunday in November at 06:00 UTC -> DST ends
    final nov1 = DateTime.utc(y, 11, 1);
    final novFirstSun = 1 + ((7 - nov1.weekday) % 7);
    final dstEnd = DateTime.utc(y, 11, novFirstSun, 6);
    final isDst = !utc.isBefore(dstStart) && utc.isBefore(dstEnd);
    return isDst ? -4 : -5;
  }

  /// Computes US equity market session status for [now].
  static MarketSessionStatus computeMarketStatus([DateTime? now]) {
    final utc = (now ?? DateTime.now()).toUtc();
    final et = utc.add(Duration(hours: _usEasternOffsetHours(utc)));
    if (et.weekday == DateTime.saturday ||
        et.weekday == DateTime.sunday ||
        _isUsMarketHoliday(et)) {
      return MarketSessionStatus.closed;
    }
    final minutes = et.hour * 60 + et.minute;
    if (minutes >= 9 * 60 + 30 && minutes < 16 * 60) {
      return MarketSessionStatus.open;
    }
    if (minutes >= 4 * 60 && minutes < 9 * 60 + 30) {
      return MarketSessionStatus.preMarket;
    }
    if (minutes >= 16 * 60 && minutes < 20 * 60) {
      return MarketSessionStatus.afterHours;
    }
    return MarketSessionStatus.closed;
  }

  /// Persists market-hours metadata and last-updated timestamp for widgets.
  static Future<void> syncMarketStatus({DateTime? now}) async {
    final ts = now ?? DateTime.now();
    final status = computeMarketStatus(ts);
    await HomeWidget.saveWidgetData<String>('market_status', status.code);
    await HomeWidget.saveWidgetData<String>(
        'market_status_label', status.label);
    await HomeWidget.saveWidgetData<int>(
        'portfolio_last_updated_ms', ts.millisecondsSinceEpoch);
  }

  /// Persists per-widget configuration preferences (`#577`) without storing
  /// any credentials or account numbers.
  static Future<void> syncWidgetConfiguration({
    required String privacyMode,
    required String accountScope,
    String? watchlistId,
  }) async {
    await HomeWidget.saveWidgetData<String>(
        'widget_privacy_mode_override', privacyMode);
    await HomeWidget.saveWidgetData<String>(
        'widget_account_scope', accountScope);
    await HomeWidget.saveWidgetData<String>(
        'widget_configured_watchlist_id', watchlistId ?? '');
    if (privacyMode == 'percentOnly') {
      await scrubPortfolioBalances(triggerWidgetReload: true);
      return;
    }
    await HomeWidget.updateWidget(
      name: androidWidgetName,
      iOSName: iOSWidgetName,
    );
  }

  /// Reads the trailing-stop alert snooze timestamp set by
  /// `SnoozeTrailingStopIntent`, if still active.
  static Future<DateTime?> readTrailingStopSnoozeUntil({DateTime? now}) async {
    final ms = await HomeWidget.getWidgetData<num>(
      'trailing_stop_snooze_until_ms',
    );
    if (ms == null || ms <= 0) return null;
    final until = DateTime.fromMillisecondsSinceEpoch(ms.toInt());
    if (until.isBefore(now ?? DateTime.now())) return null;
    return until;
  }

  /// Clears any active trailing-stop alert snooze timestamp.
  static Future<void> clearTrailingStopSnooze() async {
    await HomeWidget.saveWidgetData<double>(
        'trailing_stop_snooze_until_ms', 0.0);
  }

  /// Snoozes trailing-stop alerts (used by interactive notification actions
  /// such as `snooze15m`). Clamped to 1–120 minutes.
  static Future<DateTime> snoozeTrailingStop({
    Duration duration = const Duration(minutes: 15),
    DateTime? now,
  }) async {
    final clampedMinutes = duration.inMinutes.clamp(1, 120);
    final until =
        (now ?? DateTime.now()).add(Duration(minutes: clampedMinutes));
    await HomeWidget.saveWidgetData<double>(
      'trailing_stop_snooze_until_ms',
      until.millisecondsSinceEpoch.toDouble(),
    );
    return until;
  }

  /// Syncs the current pending Auto-Trade approval proposal count into shared
  /// widget storage so Siri (`CheckPendingApprovalsIntent`) stays accurate.
  static Future<void> syncPendingApprovalsCount(int count) async {
    final safeCount = count < 0 ? 0 : count;
    await HomeWidget.saveWidgetData<int>('pending_approvals_count', safeCount);
  }

  /// Handles strictly non-executing interactive push notification actions:
  /// - `snooze_15m`: snoozes trailing-stop alerts for 15 minutes
  /// - `mute_today`: mutes alerts for the current UTC calendar date
  /// - `review_proposal`: returns `'realizealpha://approvals'` to open in-app review
  ///
  /// Order execution always remains behind in-app confirmation + RiskGuard.
  static Future<String?> handleNotificationQuickAction(
    String actionId, {
    DateTime? now,
  }) async {
    final ref = now ?? DateTime.now();
    switch (actionId) {
      case 'snooze_15m':
        await snoozeTrailingStop(
          duration: const Duration(minutes: 15),
          now: ref,
        );
        return null;
      case 'mute_today':
        final utc = ref.toUtc();
        final dateKey =
            '${utc.year}-${utc.month.toString().padLeft(2, '0')}-${utc.day.toString().padLeft(2, '0')}';
        await HomeWidget.saveWidgetData<String>('alerts_muted_date', dateKey);
        return null;
      case 'review_proposal':
        return 'realizealpha://approvals';
      default:
        return null;
    }
  }

  /// Reads the persisted balance-visibility preference when callers do not
  /// explicitly supply [showBalances].
  static Future<bool> _resolveShowBalances(bool? showBalances) async {
    if (showBalances != null) return showBalances;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_showBalancesPrefKey) ?? true;
    } catch (e) {
      debugPrint(
          'HomeWidgetService: failed to read showBalances preference, masking balances: $e');
      return false;
    }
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
    DateTime? now,
  }) async {
    final visible = await _resolveShowBalances(showBalances);
    final equity = portfolio.equity ?? 0;
    final previousClose = portfolio.equityPreviousClose ?? equity;
    final change = equity - previousClose;
    final changePercent = previousClose != 0 ? change / previousClose : 0.0;

    await syncMarketStatus(now: now);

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
      name: 'TradeSignalsWidget',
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
