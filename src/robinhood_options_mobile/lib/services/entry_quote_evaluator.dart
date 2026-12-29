import 'dart:convert';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/services/auto_trading_safety_guard.dart';

/// Pure-Dart helpers for evaluating quote freshness, executable fill prices,
/// and broker response fill prices for automated trading entries and exits.
class EntryQuoteEvaluator {
  const EntryQuoteEvaluator._();

  /// Maximum allowed age for a quote to be considered fresh for execution.
  static const Duration defaultMaxQuoteAge = Duration(minutes: 5);

  /// Widest allowed gap between a stored signal price and a live quote.
  static const double defaultMaxEntryPriceDeviation =
      AutoTradingSafetyGuard.defaultMaxQuoteDeviation;

  /// Returns `true` when [price] deviates from [livePrice] by more than
  /// [maxDeviationFraction].
  static bool isEntryPriceStale(
    double price,
    double livePrice, {
    double maxDeviationFraction = defaultMaxEntryPriceDeviation,
  }) =>
      AutoTradingSafetyGuard.isLiveQuoteDeviationBlocked(
        signalPrice: livePrice,
        livePrice: price,
        maxDeviationFraction: maxDeviationFraction,
      );

  /// Returns `true` when [price] is finite and positive, and [updatedAt] is
  /// within [maxAge] of [now] (and not in the future).
  static bool isQuoteFresh({
    required DateTime? updatedAt,
    required double? price,
    DateTime? now,
    Duration maxAge = defaultMaxQuoteAge,
  }) {
    if (updatedAt == null || price == null || !price.isFinite || price <= 0) {
      return false;
    }
    final age = (now ?? DateTime.now()).difference(updatedAt);
    return age >= Duration.zero && age <= maxAge;
  }

  /// Resolves the best side-aware executable reference price from [quote],
  /// preferring ask/bid, then last trade price, then extended-hours price.
  static double? executablePriceFromQuote({
    required Quote quote,
    required bool isBuy,
  }) {
    final sidePrice = isBuy ? quote.askPrice : quote.bidPrice;
    if (sidePrice != null && sidePrice.isFinite && sidePrice > 0) {
      return sidePrice;
    }
    final lastTradePrice = quote.lastTradePrice;
    if (lastTradePrice != null &&
        lastTradePrice.isFinite &&
        lastTradePrice > 0) {
      return lastTradePrice;
    }
    final extendedHoursPrice = quote.lastExtendedHoursTradePrice;
    return extendedHoursPrice != null &&
            extendedHoursPrice.isFinite &&
            extendedHoursPrice > 0
        ? extendedHoursPrice
        : null;
  }

  /// Extracts a positive finite execution fill price from a broker JSON
  /// [responseBody], returning [fallbackPrice] if unavailable or invalid.
  static double extractFillPrice(String responseBody, double fallbackPrice) {
    try {
      final decoded = jsonDecode(responseBody);
      if (decoded is Map) {
        for (final key in const ['average_price', 'averagePrice', 'price']) {
          final raw = decoded[key];
          if (raw is num && raw.isFinite && raw > 0) {
            return raw.toDouble();
          }
          if (raw is String) {
            final parsed = double.tryParse(raw);
            if (parsed != null && parsed.isFinite && parsed > 0) {
              return parsed;
            }
          }
        }
      }
    } catch (_) {}
    return fallbackPrice;
  }
}
