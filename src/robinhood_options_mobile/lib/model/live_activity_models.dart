import 'dart:math' as math;
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';

/// Distinguishes the type of Live Activity session shown on the iOS Lock Screen
/// and Dynamic Island.
enum LiveActivitySessionKind {
  manualOption,
  autoTradeAtrStop,
  zeroDteCountdown,
  pendingApproval,
  comboSpread,
  futuresPosition,
}

/// Represents an active iOS Live Activity / Dynamic Island tracking session
/// for an options position, Auto-Trade ATR trailing stop / profit ratchet, or
/// 0DTE expiration countdown.
class OptionLiveActivitySession {
  static const String maskedPlaceholder = r'$••••••';

  // Static attributes
  final String positionId;
  final String symbol;
  final String strategy;
  final double strikePrice;
  final String expirationDate;
  final String optionType; // "call" or "put"
  final double quantity;
  final String direction; // "debit" (long) or "credit" (short)
  final double averageOpenPrice;
  final double trailingStopPercent;
  final bool is0DTE;
  final int dte;
  final LiveActivitySessionKind sessionKind;
  final double? atrValue;
  final double? atrStopMultiplier;
  final String? ratchetPhase;
  final DateTime? expirationTimestamp;

  // Dynamic attributes
  final double currentPrice;
  final double marketValue;
  final double gainLoss;
  final double gainLossPercent;
  final double changeToday;
  final double changePercentToday;
  final double peakPrice;
  final double trailingStopPrice;
  final double trailingStopDistancePercent;
  final bool isTrailingStopTriggered;
  final String statusText;
  final DateTime lastUpdated;

  // Native ActivityKit identifier
  final String? activityId;

  const OptionLiveActivitySession({
    required this.positionId,
    required this.symbol,
    required this.strategy,
    required this.strikePrice,
    required this.expirationDate,
    required this.optionType,
    required this.quantity,
    required this.direction,
    required this.averageOpenPrice,
    required this.trailingStopPercent,
    required this.is0DTE,
    required this.dte,
    required this.currentPrice,
    required this.marketValue,
    required this.gainLoss,
    required this.gainLossPercent,
    required this.changeToday,
    required this.changePercentToday,
    required this.peakPrice,
    required this.trailingStopPrice,
    required this.trailingStopDistancePercent,
    required this.isTrailingStopTriggered,
    required this.statusText,
    required this.lastUpdated,
    this.sessionKind = LiveActivitySessionKind.manualOption,
    this.atrValue,
    this.atrStopMultiplier,
    this.ratchetPhase,
    this.expirationTimestamp,
    this.activityId,
  });

  /// Whether a trailing stop loss alert is configured for this session.
  bool get hasTrailingStop => trailingStopPercent > 0;

  /// Computes trailing stop metrics. When [stopPercent] is `<= 0`, stop-loss
  /// tracking is disabled and never triggers.
  static ({double stopPrice, double distancePercent, bool isTriggered})
      _calculateTrailingStop({
    required double currentPrice,
    required double peakPrice,
    required double stopPercent,
    required bool isShort,
  }) {
    if (stopPercent <= 0) {
      return (stopPrice: 0.0, distancePercent: 0.0, isTriggered: false);
    }
    final rawStop = isShort
        ? peakPrice * (1.0 + (stopPercent / 100.0))
        : peakPrice * (1.0 - (stopPercent / 100.0));
    final stopPrice = math.max(0.01, rawStop);
    final isTriggered =
        isShort ? (currentPrice >= stopPrice) : (currentPrice <= stopPrice);
    final distancePercent = currentPrice > 0
        ? ((currentPrice - stopPrice).abs() / currentPrice) * 100.0
        : 0.0;
    return (
      stopPrice: stopPrice,
      distancePercent: distancePercent,
      isTriggered: isTriggered,
    );
  }

  /// Minutes remaining until [expirationTimestamp], clamped at 0.
  int? get minutesToExpiration {
    if (expirationTimestamp == null) return null;
    final diff = expirationTimestamp!.difference(DateTime.now()).inMinutes;
    return diff < 0 ? 0 : diff;
  }

  /// Human-readable countdown label for 0DTE expiration sessions.
  String? get formattedExpirationCountdown {
    final mins = minutesToExpiration;
    if (mins == null) return null;
    if (mins <= 0) return 'Expired';
    final hours = mins ~/ 60;
    final rem = mins % 60;
    if (hours > 0) return '${hours}h ${rem}m left';
    return '${rem}m left';
  }

  /// Evaluates whether an expiration date represents a 0DTE contract (expires today)
  static bool calculateIs0DTE(DateTime? expiration) {
    if (expiration == null) return false;
    final now = DateTime.now();
    return expiration.year == now.year &&
        expiration.month == now.month &&
        expiration.day == now.day;
  }

  /// Calculates days to expiration
  static int calculateDTE(DateTime? expiration) {
    if (expiration == null) return 0;
    final now = DateTime.now();
    final todayMidnight = DateTime(now.year, now.month, now.day);
    final expiryMidnight =
        DateTime(expiration.year, expiration.month, expiration.day);
    final diff = expiryMidnight.difference(todayMidnight).inDays;
    return diff < 0 ? 0 : diff;
  }

  /// Factory to initialize a tracking session from an [OptionAggregatePosition].
  factory OptionLiveActivitySession.fromPosition(
    OptionAggregatePosition position, {
    double trailingStopPercent = 0.0,
    double? customInitialPeakPrice,
    String? activityId,
  }) {
    final expDate = position.optionInstrument?.expirationDate;
    final isZeroDte = calculateIs0DTE(expDate);
    final daysToExpiry = calculateDTE(expDate);

    final markPrice =
        position.optionInstrument?.optionMarketData?.adjustedMarkPrice ??
            (position.averageOpenPrice != null
                ? position.averageOpenPrice! / 100.0
                : 0.0);

    final isDebit = position.direction.toLowerCase() != 'credit';
    final peak = customInitialPeakPrice ?? markPrice;

    final stop = _calculateTrailingStop(
      currentPrice: markPrice,
      peakPrice: peak,
      stopPercent: trailingStopPercent,
      isShort: !isDebit,
    );

    final formattedExp = expDate != null
        ? '${expDate.month}/${expDate.day}/${expDate.year.toString().substring(2)}'
        : 'N/A';

    final strike = position.optionInstrument?.strikePrice ??
        (position.legs.isNotEmpty
            ? position.legs.first.strikePrice ?? 0.0
            : 0.0);

    final optType = position.optionInstrument?.type ??
        (position.legs.isNotEmpty ? position.legs.first.optionType : 'call');

    final status = stop.isTriggered
        ? 'STOP TRIGGERED'
        : (isZeroDte ? '0DTE Active' : 'Active');

    return OptionLiveActivitySession(
      positionId: position.id,
      symbol: position.symbol,
      strategy: position.strategy.isNotEmpty ? position.strategy : 'Option',
      strikePrice: strike,
      expirationDate: formattedExp,
      optionType: optType.toLowerCase(),
      quantity: position.quantity ?? 1.0,
      direction: position.direction.toLowerCase(),
      averageOpenPrice: position.averageOpenPrice != null
          ? position.averageOpenPrice! / 100.0
          : 0.0,
      trailingStopPercent: trailingStopPercent,
      is0DTE: isZeroDte,
      dte: daysToExpiry,
      currentPrice: markPrice,
      marketValue: position.marketValue,
      gainLoss: position.gainLoss,
      gainLossPercent: position.gainLossPercent,
      changeToday: position.changeToday,
      changePercentToday: position.changePercentToday,
      peakPrice: peak,
      trailingStopPrice: stop.stopPrice,
      trailingStopDistancePercent: stop.distancePercent,
      isTrailingStopTriggered: stop.isTriggered,
      statusText: status,
      lastUpdated: DateTime.now(),
      activityId: activityId,
    );
  }

  /// Updates the dynamic market state using a fresh [OptionAggregatePosition].
  OptionLiveActivitySession copyWithUpdatedPosition(
    OptionAggregatePosition position,
  ) {
    final markPrice =
        position.optionInstrument?.optionMarketData?.adjustedMarkPrice ??
            currentPrice;

    final isDebit = direction == 'debit';
    // Ratchet peak price: for long/debit positions, track highest mark.
    // For short/credit positions, track lowest mark.
    final updatedPeak = isDebit
        ? math.max(peakPrice, markPrice)
        : math.min(peakPrice, markPrice);

    final stop = _calculateTrailingStop(
      currentPrice: markPrice,
      peakPrice: updatedPeak,
      stopPercent: trailingStopPercent,
      isShort: !isDebit,
    );

    final status = stop.isTriggered
        ? 'STOP TRIGGERED'
        : (is0DTE ? '0DTE Active' : 'Active');

    return OptionLiveActivitySession(
      positionId: positionId,
      symbol: symbol,
      strategy: strategy,
      strikePrice: strikePrice,
      expirationDate: expirationDate,
      optionType: optionType,
      quantity: quantity,
      direction: direction,
      averageOpenPrice: averageOpenPrice,
      trailingStopPercent: trailingStopPercent,
      is0DTE: is0DTE,
      dte: dte,
      currentPrice: markPrice,
      marketValue: position.marketValue,
      gainLoss: position.gainLoss,
      gainLossPercent: position.gainLossPercent,
      changeToday: position.changeToday,
      changePercentToday: position.changePercentToday,
      peakPrice: updatedPeak,
      trailingStopPrice: stop.stopPrice,
      trailingStopDistancePercent: stop.distancePercent,
      isTrailingStopTriggered: stop.isTriggered,
      statusText: status,
      lastUpdated: DateTime.now(),
      sessionKind: sessionKind,
      atrValue: atrValue,
      atrStopMultiplier: atrStopMultiplier,
      ratchetPhase: ratchetPhase,
      expirationTimestamp: expirationTimestamp,
      activityId: activityId,
    );
  }

  /// Returns a copy with updated trailing stop percentage
  OptionLiveActivitySession copyWithTrailingStopPercent(double newPercent) {
    final isDebit = direction == 'debit';
    final stop = _calculateTrailingStop(
      currentPrice: currentPrice,
      peakPrice: peakPrice,
      stopPercent: newPercent,
      isShort: !isDebit,
    );

    return OptionLiveActivitySession(
      positionId: positionId,
      symbol: symbol,
      strategy: strategy,
      strikePrice: strikePrice,
      expirationDate: expirationDate,
      optionType: optionType,
      quantity: quantity,
      direction: direction,
      averageOpenPrice: averageOpenPrice,
      trailingStopPercent: newPercent,
      is0DTE: is0DTE,
      dte: dte,
      currentPrice: currentPrice,
      marketValue: marketValue,
      gainLoss: gainLoss,
      gainLossPercent: gainLossPercent,
      changeToday: changeToday,
      changePercentToday: changePercentToday,
      peakPrice: peakPrice,
      trailingStopPrice: stop.stopPrice,
      trailingStopDistancePercent: stop.distancePercent,
      isTrailingStopTriggered: stop.isTriggered,
      statusText: stop.isTriggered
          ? 'STOP TRIGGERED'
          : (is0DTE
              ? '0DTE Active'
              : (sessionKind == LiveActivitySessionKind.futuresPosition
                  ? 'Futures Active'
                  : 'Active')),
      lastUpdated: DateTime.now(),
      sessionKind: sessionKind,
      atrValue: atrValue,
      atrStopMultiplier: atrStopMultiplier,
      ratchetPhase: ratchetPhase,
      expirationTimestamp: expirationTimestamp,
      activityId: activityId,
    );
  }

  /// Computes a stable Live Activity tracking ID for a futures position map.
  static String futuresPositionId(Map<String, dynamic> position) {
    final contractId = position['contractId']?.toString().trim();
    if (contractId != null && contractId.isNotEmpty) {
      return 'futures_$contractId';
    }
    final contract = position['contract'];
    if (contract is Map) {
      final symbol = contract['displaySymbol']?.toString().trim() ??
          contract['symbol']?.toString().trim();
      if (symbol != null && symbol.isNotEmpty) {
        return 'futures_$symbol';
      }
    }
    final product = position['product'];
    if (product is Map) {
      final symbol = product['displaySymbol']?.toString().trim() ??
          product['symbol']?.toString().trim();
      if (symbol != null && symbol.isNotEmpty) {
        return 'futures_$symbol';
      }
    }
    return 'futures_unknown';
  }

  /// Extracts a display symbol for a futures position map.
  static String futuresDisplaySymbol(Map<String, dynamic> position) {
    final contract = position['contract'];
    final product = position['product'];
    final contractSymbol =
        contract is Map ? contract['displaySymbol']?.toString().trim() : null;
    if (contractSymbol != null && contractSymbol.isNotEmpty) {
      return contractSymbol;
    }
    final productSymbol =
        product is Map ? product['displaySymbol']?.toString().trim() : null;
    if (productSymbol != null && productSymbol.isNotEmpty) {
      return productSymbol;
    }
    final contractId = position['contractId']?.toString().trim();
    if (contractId != null && contractId.isNotEmpty) {
      return contractId;
    }
    return 'FUTURES';
  }

  /// Parses a futures expiration date string if present and valid.
  static DateTime? parseFuturesExpiration(dynamic raw) {
    if (raw == null) return null;
    if (raw is DateTime) return raw;
    final text = raw.toString().trim();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text);
  }

  /// Factory to initialize a tracking session from a futures position map.
  factory OptionLiveActivitySession.fromFuturesPosition(
    Map<String, dynamic> position, {
    double trailingStopPercent = 0.0,
    double? customInitialPeakPrice,
    String? activityId,
  }) {
    final positionId = futuresPositionId(position);
    final symbol = futuresDisplaySymbol(position);
    final contract = position['contract'];
    final expDate = contract is Map
        ? parseFuturesExpiration(contract['expirationDate'])
        : null;
    final isZeroDte = calculateIs0DTE(expDate);
    final daysToExpiry = calculateDTE(expDate);

    final quantity =
        double.tryParse(position['quantity']?.toString() ?? '0') ?? 0.0;
    final isShort = quantity < 0;
    final absQty = quantity.abs();
    final multiplier = contract is Map
        ? double.tryParse(contract['multiplier']?.toString() ?? '1') ?? 1.0
        : 1.0;

    final avgPrice =
        double.tryParse(position['avgTradePrice']?.toString() ?? '0') ?? 0.0;
    final lastPrice =
        double.tryParse(position['lastTradePrice']?.toString() ?? '') ??
            avgPrice;
    final prevClose =
        double.tryParse(position['previousClosePrice']?.toString() ?? '');

    final marketValue = lastPrice * quantity * multiplier;
    final costBasis = avgPrice * absQty * multiplier;
    final openPnl =
        double.tryParse(position['openPnlCalc']?.toString() ?? '') ??
            (lastPrice - avgPrice) * quantity * multiplier;
    final gainLossPercent =
        costBasis > 0 ? openPnl / costBasis : 0.0;

    final dayPnl =
        double.tryParse(position['dayPnlCalc']?.toString() ?? '') ??
            (prevClose != null
                ? (lastPrice - prevClose) * quantity * multiplier
                : 0.0);
    final changePercentToday = (prevClose != null && prevClose > 0)
        ? (lastPrice - prevClose) / prevClose
        : 0.0;

    final peak = customInitialPeakPrice ?? lastPrice;
    final stop = _calculateTrailingStop(
      currentPrice: lastPrice,
      peakPrice: peak,
      stopPercent: trailingStopPercent,
      isShort: isShort,
    );

    final formattedExp = expDate != null
        ? '${expDate.month}/${expDate.day}/${expDate.year.toString().substring(2)}'
        : (contract is Map &&
                (contract['expirationDate']?.toString().isNotEmpty ?? false)
            ? contract['expirationDate'].toString()
            : 'N/A');

    final status = stop.isTriggered
        ? 'STOP TRIGGERED'
        : (isZeroDte ? '0DTE Active' : 'Futures Active');

    return OptionLiveActivitySession(
      positionId: positionId,
      symbol: symbol,
      strategy: isShort ? 'Futures Short' : 'Futures Long',
      strikePrice: 0.0,
      expirationDate: formattedExp,
      optionType: 'futures',
      quantity: quantity,
      direction: isShort ? 'credit' : 'debit',
      averageOpenPrice: avgPrice,
      trailingStopPercent: trailingStopPercent,
      is0DTE: isZeroDte,
      dte: daysToExpiry,
      sessionKind: LiveActivitySessionKind.futuresPosition,
      currentPrice: lastPrice,
      marketValue: marketValue,
      gainLoss: openPnl,
      gainLossPercent: gainLossPercent,
      changeToday: dayPnl,
      changePercentToday: changePercentToday,
      peakPrice: peak,
      trailingStopPrice: stop.stopPrice,
      trailingStopDistancePercent: stop.distancePercent,
      isTrailingStopTriggered: stop.isTriggered,
      statusText: status,
      lastUpdated: DateTime.now(),
      activityId: activityId,
    );
  }

  /// Updates the dynamic market state using a fresh futures position map.
  OptionLiveActivitySession copyWithUpdatedFuturesPosition(
    Map<String, dynamic> position,
  ) {
    final contract = position['contract'];
    final quantity =
        double.tryParse(position['quantity']?.toString() ?? '') ?? this.quantity;
    final isShort = direction == 'credit' || quantity < 0;
    final absQty = quantity.abs();
    final multiplier = contract is Map
        ? double.tryParse(contract['multiplier']?.toString() ?? '1') ?? 1.0
        : 1.0;

    final lastPrice =
        double.tryParse(position['lastTradePrice']?.toString() ?? '') ??
            currentPrice;
    final prevClose =
        double.tryParse(position['previousClosePrice']?.toString() ?? '');
    final marketValue = lastPrice * quantity * multiplier;
    final costBasis = averageOpenPrice * absQty * multiplier;
    final openPnl =
        double.tryParse(position['openPnlCalc']?.toString() ?? '') ??
            (lastPrice - averageOpenPrice) * quantity * multiplier;
    final gainLossPercent =
        costBasis > 0 ? openPnl / costBasis : 0.0;

    final dayPnl =
        double.tryParse(position['dayPnlCalc']?.toString() ?? '') ??
            (prevClose != null
                ? (lastPrice - prevClose) * quantity * multiplier
                : changeToday);
    final changePercentToday = (prevClose != null && prevClose > 0)
        ? (lastPrice - prevClose) / prevClose
        : this.changePercentToday;

    final updatedPeak = isShort
        ? math.min(peakPrice, lastPrice)
        : math.max(peakPrice, lastPrice);
    final stop = _calculateTrailingStop(
      currentPrice: lastPrice,
      peakPrice: updatedPeak,
      stopPercent: trailingStopPercent,
      isShort: isShort,
    );

    final status = stop.isTriggered
        ? 'STOP TRIGGERED'
        : (is0DTE ? '0DTE Active' : 'Futures Active');

    return OptionLiveActivitySession(
      positionId: positionId,
      symbol: symbol,
      strategy: strategy,
      strikePrice: strikePrice,
      expirationDate: expirationDate,
      optionType: optionType,
      quantity: quantity,
      direction: isShort ? 'credit' : 'debit',
      averageOpenPrice: averageOpenPrice,
      trailingStopPercent: trailingStopPercent,
      is0DTE: is0DTE,
      dte: dte,
      sessionKind: sessionKind,
      atrValue: atrValue,
      atrStopMultiplier: atrStopMultiplier,
      ratchetPhase: ratchetPhase,
      expirationTimestamp: expirationTimestamp,
      currentPrice: lastPrice,
      marketValue: marketValue,
      gainLoss: openPnl,
      gainLossPercent: gainLossPercent,
      changeToday: dayPnl,
      changePercentToday: changePercentToday,
      peakPrice: updatedPeak,
      trailingStopPrice: stop.stopPrice,
      trailingStopDistancePercent: stop.distancePercent,
      isTrailingStopTriggered: stop.isTriggered,
      statusText: status,
      lastUpdated: DateTime.now(),
      activityId: activityId,
    );
  }

  /// Factory for an active Auto-Trade ATR trailing-stop / profit-ratchet session.
  factory OptionLiveActivitySession.forAutoTradeAtrStop({
    required String positionId,
    required String symbol,
    required double currentPrice,
    required double averageEntryPrice,
    required double quantity,
    required double atrValue,
    double atrStopMultiplier = 1.5,
    double? peakPrice,
    String ratchetPhase = 'Normal',
    bool isShort = false,
    String? activityId,
  }) {
    final peak = peakPrice ?? currentPrice;
    final stopDistance = math.max(0.01, atrValue * atrStopMultiplier);
    final stopPrice =
        isShort ? peak + stopDistance : math.max(0.01, peak - stopDistance);
    final isTriggered =
        isShort ? currentPrice >= stopPrice : currentPrice <= stopPrice;
    final distancePercent = currentPrice > 0
        ? ((currentPrice - stopPrice).abs() / currentPrice) * 100.0
        : 0.0;
    final stopPercent = peak > 0 ? (stopDistance / peak) * 100.0 : 0.0;
    final signedQty = isShort ? -quantity.abs() : quantity.abs();
    final marketValue = signedQty * currentPrice;
    final costBasis = signedQty * averageEntryPrice;
    final gainLoss = marketValue - costBasis;
    final gainLossPercent =
        costBasis.abs() > 0 ? gainLoss / costBasis.abs() : 0.0;

    return OptionLiveActivitySession(
      positionId: positionId,
      symbol: symbol.toUpperCase(),
      strategy: 'Auto-Trade ATR Stop',
      strikePrice: 0.0,
      expirationDate: 'N/A',
      optionType: 'equity',
      quantity: signedQty,
      direction: isShort ? 'credit' : 'debit',
      averageOpenPrice: averageEntryPrice,
      trailingStopPercent: stopPercent,
      is0DTE: false,
      dte: 0,
      currentPrice: currentPrice,
      marketValue: marketValue,
      gainLoss: gainLoss,
      gainLossPercent: gainLossPercent,
      changeToday: 0.0,
      changePercentToday: 0.0,
      peakPrice: peak,
      trailingStopPrice: stopPrice,
      trailingStopDistancePercent: distancePercent,
      isTrailingStopTriggered: isTriggered,
      statusText: isTriggered ? 'ATR STOP TRIGGERED' : 'ATR $ratchetPhase',
      lastUpdated: DateTime.now(),
      sessionKind: LiveActivitySessionKind.autoTradeAtrStop,
      atrValue: atrValue,
      atrStopMultiplier: atrStopMultiplier,
      ratchetPhase: ratchetPhase,
      activityId: activityId,
    );
  }

  /// Factory for a 0DTE option expiration countdown Live Activity session.
  factory OptionLiveActivitySession.forZeroDteCountdown(
    OptionAggregatePosition position, {
    required DateTime expirationTimestamp,
    double trailingStopPercent = 10.0,
    double? customInitialPeakPrice,
    String? activityId,
  }) {
    final base = OptionLiveActivitySession.fromPosition(
      position,
      trailingStopPercent: trailingStopPercent,
      customInitialPeakPrice: customInitialPeakPrice,
      activityId: activityId,
    );
    final mins = expirationTimestamp.difference(DateTime.now()).inMinutes;
    final clamped = mins < 0 ? 0 : mins;
    final countdown = clamped <= 0
        ? 'Expired'
        : clamped >= 60
            ? '${clamped ~/ 60}h ${clamped % 60}m left'
            : '${clamped}m left';
    return OptionLiveActivitySession(
      positionId: base.positionId,
      symbol: base.symbol,
      strategy: base.strategy,
      strikePrice: base.strikePrice,
      expirationDate: base.expirationDate,
      optionType: base.optionType,
      quantity: base.quantity,
      direction: base.direction,
      averageOpenPrice: base.averageOpenPrice,
      trailingStopPercent: base.trailingStopPercent,
      is0DTE: true,
      dte: 0,
      currentPrice: base.currentPrice,
      marketValue: base.marketValue,
      gainLoss: base.gainLoss,
      gainLossPercent: base.gainLossPercent,
      changeToday: base.changeToday,
      changePercentToday: base.changePercentToday,
      peakPrice: base.peakPrice,
      trailingStopPrice: base.trailingStopPrice,
      trailingStopDistancePercent: base.trailingStopDistancePercent,
      isTrailingStopTriggered: base.isTrailingStopTriggered,
      statusText:
          base.isTrailingStopTriggered ? 'STOP TRIGGERED' : '0DTE · $countdown',
      lastUpdated: DateTime.now(),
      sessionKind: LiveActivitySessionKind.zeroDteCountdown,
      expirationTimestamp: expirationTimestamp,
      activityId: activityId,
    );
  }

  /// Attaches the native iOS activity ID once started.
  OptionLiveActivitySession copyWithActivityId(String? newActivityId) {
    return OptionLiveActivitySession(
      positionId: positionId,
      symbol: symbol,
      strategy: strategy,
      strikePrice: strikePrice,
      expirationDate: expirationDate,
      optionType: optionType,
      quantity: quantity,
      direction: direction,
      averageOpenPrice: averageOpenPrice,
      trailingStopPercent: trailingStopPercent,
      is0DTE: is0DTE,
      dte: dte,
      currentPrice: currentPrice,
      marketValue: marketValue,
      gainLoss: gainLoss,
      gainLossPercent: gainLossPercent,
      changeToday: changeToday,
      changePercentToday: changePercentToday,
      peakPrice: peakPrice,
      trailingStopPrice: trailingStopPrice,
      trailingStopDistancePercent: trailingStopDistancePercent,
      isTrailingStopTriggered: isTrailingStopTriggered,
      statusText: statusText,
      lastUpdated: lastUpdated,
      sessionKind: sessionKind,
      atrValue: atrValue,
      atrStopMultiplier: atrStopMultiplier,
      ratchetPhase: ratchetPhase,
      expirationTimestamp: expirationTimestamp,
      activityId: newActivityId,
    );
  }

  /// Converts session data to Map payload passed over MethodChannel to iOS ActivityKit.
  /// When [maskBalances] is `true`, dollar values and quantities are scrubbed
  /// for lock-screen / Dynamic Island `%`-only privacy mode.
  Map<String, dynamic> toChannelPayload({bool maskBalances = false}) {
    final safeMarketValue = maskBalances ? 0.0 : marketValue;
    final safeGainLoss = maskBalances ? 0.0 : gainLoss;
    final safeChangeToday = maskBalances ? 0.0 : changeToday;
    final safeQuantity = maskBalances ? 0.0 : quantity;
    return {
      'positionId': positionId,
      'symbol': symbol,
      'strategy': strategy,
      'strikePrice': strikePrice,
      'expirationDate': expirationDate,
      'optionType': optionType,
      'quantity': safeQuantity,
      'direction': direction,
      'averageOpenPrice': averageOpenPrice,
      'trailingStopPercent': trailingStopPercent,
      'is0DTE': is0DTE,
      'dte': dte,
      'sessionKind': sessionKind.name,
      if (atrValue != null) 'atrValue': atrValue,
      if (atrStopMultiplier != null) 'atrStopMultiplier': atrStopMultiplier,
      if (ratchetPhase != null) 'ratchetPhase': ratchetPhase,
      if (expirationTimestamp != null)
        'expirationTimestampMillis':
            expirationTimestamp!.millisecondsSinceEpoch.toDouble(),
      if (formattedExpirationCountdown != null)
        'expirationCountdown': formattedExpirationCountdown,
      'balancesMasked': maskBalances,
      'displayMode': maskBalances ? 'percent_only' : 'full',
      if (maskBalances) 'marketValueDisplay': maskedPlaceholder,
      if (maskBalances) 'gainLossDisplay': maskedPlaceholder,
      'currentPrice': currentPrice,
      'marketValue': safeMarketValue,
      'gainLoss': safeGainLoss,
      'gainLossPercent': gainLossPercent,
      'changeToday': safeChangeToday,
      'changePercentToday': changePercentToday,
      'peakPrice': peakPrice,
      'trailingStopPrice': trailingStopPrice,
      'trailingStopDistancePercent': trailingStopDistancePercent,
      'isTrailingStopTriggered': isTrailingStopTriggered,
      'statusText': statusText,
      'lastUpdatedMillis': lastUpdated.millisecondsSinceEpoch.toDouble(),
      if (activityId != null) 'activityId': activityId,
    };
  }

  /// Builds a Live Activity session tracking a pending Auto-Trade approval
  /// proposal and countdown to expiry.
  factory OptionLiveActivitySession.forPendingApproval({
    required String proposalId,
    required String symbol,
    required String actionLabel,
    required double currentPrice,
    required double estimatedValue,
    required DateTime expiresAt,
    String strategy = 'Approval Required',
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final mins = expiresAt.difference(ts).inMinutes;
    final status = mins <= 0
        ? '$actionLabel · Expired'
        : '$actionLabel · ${mins}m left to approve';
    return OptionLiveActivitySession(
      positionId: proposalId,
      symbol: symbol.toUpperCase(),
      strategy: strategy,
      strikePrice: 0.0,
      expirationDate: '',
      optionType: 'call',
      quantity: 1.0,
      direction:
          actionLabel.toLowerCase().contains('sell') ? 'credit' : 'debit',
      averageOpenPrice: currentPrice,
      trailingStopPercent: 0.0,
      is0DTE: false,
      dte: 0,
      sessionKind: LiveActivitySessionKind.pendingApproval,
      expirationTimestamp: expiresAt,
      currentPrice: currentPrice,
      marketValue: estimatedValue,
      gainLoss: 0.0,
      gainLossPercent: 0.0,
      changeToday: 0.0,
      changePercentToday: 0.0,
      peakPrice: currentPrice,
      trailingStopPrice: 0.0,
      trailingStopDistancePercent: 0.0,
      isTrailingStopTriggered: false,
      statusText: status,
      lastUpdated: ts,
    );
  }

  /// Builds a Live Activity session tracking a multi-leg combo / spread
  /// position with net debit/credit mark and breakeven distance.
  factory OptionLiveActivitySession.forComboSpread({
    required String comboId,
    required String symbol,
    required String strategy,
    required String expirationDate,
    required int dte,
    required double quantity,
    required bool isCredit,
    required double netEntryPrice,
    required double netMarkPrice,
    required double breakevenDistancePercent,
    double trailingStopPercent = 15.0,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final basis = netEntryPrice.abs() * quantity * 100.0;
    final signedPerContract = isCredit
        ? (netEntryPrice - netMarkPrice)
        : (netMarkPrice - netEntryPrice);
    final gainLoss = signedPerContract * quantity * 100.0;
    final gainLossPercent = basis > 0 ? (gainLoss / basis) * 100.0 : 0.0;
    final marketValue =
        (isCredit ? -netMarkPrice : netMarkPrice) * quantity * 100.0;
    final status =
        'BE ${breakevenDistancePercent >= 0 ? '+' : ''}${breakevenDistancePercent.toStringAsFixed(1)}% · ${isCredit ? 'Credit' : 'Debit'}';
    return OptionLiveActivitySession(
      positionId: comboId,
      symbol: symbol.toUpperCase(),
      strategy: strategy,
      strikePrice: 0.0,
      expirationDate: expirationDate,
      optionType: 'call',
      quantity: quantity,
      direction: isCredit ? 'credit' : 'debit',
      averageOpenPrice: netEntryPrice,
      trailingStopPercent: trailingStopPercent,
      is0DTE: dte == 0,
      dte: dte,
      sessionKind: LiveActivitySessionKind.comboSpread,
      currentPrice: netMarkPrice,
      marketValue: marketValue,
      gainLoss: gainLoss,
      gainLossPercent: gainLossPercent,
      changeToday: 0.0,
      changePercentToday: 0.0,
      peakPrice: math.max(netEntryPrice, netMarkPrice),
      trailingStopPrice: 0.0,
      trailingStopDistancePercent: breakevenDistancePercent.abs(),
      isTrailingStopTriggered: false,
      statusText: status,
      lastUpdated: ts,
    );
  }

  /// Serializes to JSON Map for persistent local state / debugging.
  Map<String, dynamic> toJson() => toChannelPayload();

  /// Deserializes from Map.
  factory OptionLiveActivitySession.fromJson(Map<String, dynamic> json) {
    final kindRaw = json['sessionKind'] as String?;
    final kind = LiveActivitySessionKind.values.firstWhere(
      (k) => k.name == kindRaw,
      orElse: () => LiveActivitySessionKind.manualOption,
    );
    return OptionLiveActivitySession(
      positionId: json['positionId'] as String? ?? '',
      symbol: json['symbol'] as String? ?? '',
      strategy: json['strategy'] as String? ?? '',
      strikePrice: (json['strikePrice'] as num?)?.toDouble() ?? 0.0,
      expirationDate: json['expirationDate'] as String? ?? '',
      optionType: json['optionType'] as String? ?? 'call',
      quantity: (json['quantity'] as num?)?.toDouble() ?? 1.0,
      direction: json['direction'] as String? ?? 'debit',
      averageOpenPrice: (json['averageOpenPrice'] as num?)?.toDouble() ?? 0.0,
      trailingStopPercent:
          (json['trailingStopPercent'] as num?)?.toDouble() ?? 10.0,
      is0DTE: json['is0DTE'] as bool? ?? false,
      dte: json['dte'] as int? ?? 0,
      sessionKind: kind,
      atrValue: (json['atrValue'] as num?)?.toDouble(),
      atrStopMultiplier: (json['atrStopMultiplier'] as num?)?.toDouble(),
      ratchetPhase: json['ratchetPhase'] as String?,
      expirationTimestamp: json['expirationTimestampMillis'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              (json['expirationTimestampMillis'] as num).toInt())
          : null,
      currentPrice: (json['currentPrice'] as num?)?.toDouble() ?? 0.0,
      marketValue: (json['marketValue'] as num?)?.toDouble() ?? 0.0,
      gainLoss: (json['gainLoss'] as num?)?.toDouble() ?? 0.0,
      gainLossPercent: (json['gainLossPercent'] as num?)?.toDouble() ?? 0.0,
      changeToday: (json['changeToday'] as num?)?.toDouble() ?? 0.0,
      changePercentToday:
          (json['changePercentToday'] as num?)?.toDouble() ?? 0.0,
      peakPrice: (json['peakPrice'] as num?)?.toDouble() ?? 0.0,
      trailingStopPrice: (json['trailingStopPrice'] as num?)?.toDouble() ?? 0.0,
      trailingStopDistancePercent:
          (json['trailingStopDistancePercent'] as num?)?.toDouble() ?? 0.0,
      isTrailingStopTriggered:
          json['isTrailingStopTriggered'] as bool? ?? false,
      statusText: json['statusText'] as String? ?? '',
      lastUpdated: json['lastUpdatedMillis'] != null
          ? DateTime.fromMillisecondsSinceEpoch(
              (json['lastUpdatedMillis'] as num).toInt())
          : DateTime.now(),
      activityId: json['activityId'] as String?,
    );
  }
}
