import 'package:robinhood_options_mobile/model/option_marketdata.dart';
import 'package:robinhood_options_mobile/model/quote.dart';
import 'package:robinhood_options_mobile/utils/market_hours.dart';

/// Liquidity severity classification based on relative bid-ask spread width.
enum SpreadLiquidityLevel {
  tight,
  caution,
  wide,
  unavailable,
}

/// Evaluation result for bid-ask spread width and extended-hours gap risk.
class SpreadLiquidityAssessment {
  final double? bidPrice;
  final double? askPrice;
  final double? midpoint;
  final double? spreadAmount;
  final double? spreadPercent;
  final double? estimatedSpreadCost;
  final double? overnightGapPercent;
  final SpreadLiquidityLevel level;
  final TradingSession session;
  final bool isExtendedHours;
  final bool isClosed;
  final bool isOption;
  final double maxSpreadPercentThreshold;
  final bool exceedsMaxSpread;
  final bool isPaperBypass;
  final bool blocked;
  final bool blockedForUnavailableQuote;
  final String badgeLabel;
  final String title;
  final String? warningMessage;
  final String semanticsLabel;

  const SpreadLiquidityAssessment({
    required this.bidPrice,
    required this.askPrice,
    required this.midpoint,
    required this.spreadAmount,
    required this.spreadPercent,
    this.estimatedSpreadCost,
    this.overnightGapPercent,
    required this.level,
    required this.session,
    required this.isExtendedHours,
    required this.isClosed,
    required this.isOption,
    required this.maxSpreadPercentThreshold,
    required this.exceedsMaxSpread,
    required this.isPaperBypass,
    required this.blocked,
    this.blockedForUnavailableQuote = false,
    required this.badgeLabel,
    required this.title,
    this.warningMessage,
    required this.semanticsLabel,
  });

  /// Whether the full order-ticket banner should be shown to the trader.
  bool get shouldShowBanner =>
      blocked ||
      blockedForUnavailableQuote ||
      exceedsMaxSpread ||
      isExtendedHours ||
      isClosed ||
      level == SpreadLiquidityLevel.caution ||
      level == SpreadLiquidityLevel.wide ||
      (overnightGapPercent != null && overnightGapPercent!.abs() >= 2.0);
}

/// Reusable bid-ask spread width and extended-hours / overnight gap-risk guard.
class ExtendedHoursLiquidityGuard {
  /// Default maximum equity bid-ask spread (% of midpoint).
  static const double defaultEquityMaxSpreadPercent = 2.0;

  /// Default maximum option bid-ask spread (% of midpoint).
  static const double defaultOptionMaxSpreadPercent = 10.0;

  /// Overnight / extended-hours move threshold (%) to highlight gap risk.
  static const double overnightGapWarningPercent = 2.0;

  /// Caution band starts at 60% of the configured max spread threshold.
  static const double cautionRatio = 0.6;

  /// Computes relative bid-ask spread percentage: `(ask - bid) / midpoint * 100`.
  ///
  /// Allows a zero bid with a positive ask (e.g. `$0.00 / $1.00` = `200%` wide).
  /// Returns `null` when either quote side is missing, non-finite, negative,
  /// both sides are zero, or the quote is inverted (`ask < bid`).
  static double? computeSpreadPercent({
    required double? bidPrice,
    required double? askPrice,
  }) {
    if (bidPrice == null || askPrice == null) return null;
    if (!bidPrice.isFinite || !askPrice.isFinite) return null;
    if (bidPrice < 0 || askPrice <= 0 || askPrice < bidPrice) return null;
    final midpoint = (bidPrice + askPrice) / 2.0;
    if (midpoint <= 0) return null;
    return ((askPrice - bidPrice) / midpoint) * 100.0;
  }

  /// Snaps [price] to the nearest valid increment for [tickSize].
  /// Returns [price] unchanged when [tickSize] is null or non-positive.
  static double snapToTick(double price, {double? tickSize}) {
    if (!price.isFinite || price <= 0) return 0.0;
    if (tickSize == null || !tickSize.isFinite || tickSize <= 0) {
      return price;
    }
    final snapped = ((price / tickSize) + 1e-9).round() * tickSize;
    return snapped > 0 ? snapped : tickSize;
  }

  /// Snaps an option midpoint to the applicable [aboveTick]/[belowTick] grid
  /// around [cutoffPrice].
  static double snapOptionPrice({
    required double price,
    double? aboveTick,
    double? belowTick,
    double? cutoffPrice,
  }) {
    if (!price.isFinite || price <= 0) return 0.0;
    final useAbove = cutoffPrice != null && price >= cutoffPrice;
    final tick = useAbove ? aboveTick : (belowTick ?? aboveTick);
    return snapToTick(price, tickSize: tick ?? 0.01);
  }

  /// Formats a snapped price using enough decimal places to preserve [tickSize].
  static String formatPriceForTick(double price, {double? tickSize}) {
    if (tickSize != null && tickSize.isFinite && tickSize > 0) {
      if (tickSize < 0.001) return price.toStringAsFixed(4);
      if (tickSize < 0.01) return price.toStringAsFixed(3);
    } else if (price > 0 && price < 1.0) {
      return price.toStringAsFixed(4);
    }
    return price.toStringAsFixed(2);
  }

  /// Evaluates a raw bid/ask quote against session liquidity and spread rules.
  static SpreadLiquidityAssessment evaluateQuote({
    required double? bidPrice,
    required double? askPrice,
    TradingSession? session,
    double? maxSpreadPercent,
    bool isOption = false,
    bool isPaperTrade = false,
    bool guardrailsEnabled = true,
    bool blockOnExceed = false,
    double? lastExtendedHoursPrice,
    double? previousClose,
    double? regularClosePrice,
    double? quantity,
  }) {
    final activeSession = session ?? MarketHours.getCurrentTradingSession();
    final isExtendedHours = activeSession == TradingSession.preMarket ||
        activeSession == TradingSession.afterHours;
    final isClosed = activeSession == TradingSession.closed;

    final rawThreshold = maxSpreadPercent ??
        (isOption
            ? defaultOptionMaxSpreadPercent
            : defaultEquityMaxSpreadPercent);
    final threshold = rawThreshold > 0
        ? rawThreshold
        : (isOption
            ? defaultOptionMaxSpreadPercent
            : defaultEquityMaxSpreadPercent);

    final spreadPercent = computeSpreadPercent(
      bidPrice: bidPrice,
      askPrice: askPrice,
    );
    final hasValidSpread = spreadPercent != null;
    final midpoint = hasValidSpread ? (bidPrice! + askPrice!) / 2.0 : null;
    final spreadAmount = hasValidSpread ? askPrice! - bidPrice! : null;
    final multiplier = isOption ? 100.0 : 1.0;
    final estimatedSpreadCost = (hasValidSpread &&
            quantity != null &&
            quantity.isFinite &&
            quantity > 0)
        ? (spreadAmount! / 2.0) * quantity * multiplier
        : null;

    double? gapPercent;
    // Compare extended-hours price against an explicit regular-session close
    // when available, or against previousClose only during pre-market (when
    // previousClose is genuinely the prior regular close). Avoid comparing
    // after-hours prints against the prior day's close.
    final gapRefClose = regularClosePrice ??
        (activeSession == TradingSession.preMarket ? previousClose : null);
    if (lastExtendedHoursPrice != null &&
        gapRefClose != null &&
        lastExtendedHoursPrice.isFinite &&
        gapRefClose.isFinite &&
        lastExtendedHoursPrice > 0 &&
        gapRefClose > 0) {
      gapPercent =
          ((lastExtendedHoursPrice - gapRefClose) / gapRefClose) * 100.0;
    }

    final exceedsMaxSpread = hasValidSpread && spreadPercent > threshold;
    final cautionThreshold = threshold * cautionRatio;

    final SpreadLiquidityLevel level;
    if (!hasValidSpread) {
      level = SpreadLiquidityLevel.unavailable;
    } else if (exceedsMaxSpread) {
      level = SpreadLiquidityLevel.wide;
    } else if (spreadPercent >= cautionThreshold) {
      level = SpreadLiquidityLevel.caution;
    } else {
      level = SpreadLiquidityLevel.tight;
    }

    final hardGuardActive = guardrailsEnabled && blockOnExceed && !isPaperTrade;
    final blockedForUnavailableQuote = hardGuardActive && !hasValidSpread;
    final isPaperBypass = isPaperTrade &&
        guardrailsEnabled &&
        (exceedsMaxSpread || (blockOnExceed && !hasValidSpread));
    final blocked =
        hardGuardActive && (exceedsMaxSpread || blockedForUnavailableQuote);

    final sessionLabel = switch (activeSession) {
      TradingSession.preMarket => 'Pre-Market',
      TradingSession.afterHours => 'After-Hours',
      TradingSession.closed => 'Market Closed',
      TradingSession.regular => 'Regular Hours',
    };

    final spreadText =
        hasValidSpread ? '${spreadPercent.toStringAsFixed(1)}%' : 'N/A';

    final String badgeLabel;
    if (!hasValidSpread) {
      badgeLabel = 'Spread N/A';
    } else if (exceedsMaxSpread) {
      badgeLabel =
          isExtendedHours ? 'Wide $spreadText • Ext' : 'Wide $spreadText';
    } else if (level == SpreadLiquidityLevel.caution) {
      badgeLabel =
          isExtendedHours ? 'Spread $spreadText • Ext' : 'Spread $spreadText';
    } else {
      badgeLabel = 'Spread $spreadText';
    }

    final String title;
    if (blockedForUnavailableQuote) {
      title = 'Quote Unavailable — Live Order Blocked';
    } else if (blocked) {
      title = 'Wide Spread Guard Blocked ($spreadText)';
    } else if (isPaperBypass) {
      title = hasValidSpread
          ? 'Wide Spread ($spreadText) — Paper Mode Bypass'
          : 'Spread Unavailable — Paper Mode Bypass';
    } else if (exceedsMaxSpread) {
      title = isExtendedHours
          ? '$sessionLabel • Wide Spread ($spreadText)'
          : 'Wide Bid-Ask Spread ($spreadText)';
    } else if (isExtendedHours) {
      title = '$sessionLabel Liquidity Caution';
    } else if (isClosed) {
      title = 'Market Closed • Overnight Gap Risk';
    } else if (level == SpreadLiquidityLevel.caution) {
      title = 'Elevated Bid-Ask Spread ($spreadText)';
    } else if (!hasValidSpread) {
      title = 'Bid-Ask Spread Unavailable';
    } else {
      title = 'Tight Spread ($spreadText)';
    }

    final messageParts = <String>[];
    if (hasValidSpread) {
      messageParts.add(
        'Bid \$${bidPrice!.toStringAsFixed(2)} / Ask \$${askPrice!.toStringAsFixed(2)} '
        '(\$${spreadAmount!.toStringAsFixed(2)}, $spreadText of mid vs '
        '${threshold.toStringAsFixed(1)}% max).',
      );
    } else {
      messageParts.add(
        'Live bid/ask quote is unavailable, so the '
        '${threshold.toStringAsFixed(1)}% spread guardrail cannot be verified.',
      );
    }
    if (blockedForUnavailableQuote) {
      messageParts.add(
        'Live order blocked by Risk Circuit Breaker until a verifiable '
        'bid/ask quote is available, or disable hard blocking in Risk '
        'Circuit Breakers.',
      );
    } else if (blocked) {
      messageParts.add(
        'Live order blocked by Risk Circuit Breaker spread guardrail. '
        'Wait for tighter liquidity or adjust your max-spread threshold in '
        'Risk Circuit Breakers.',
      );
    } else if (isPaperBypass) {
      messageParts.add(
        'Guardrail bypassed for simulated Paper trade; live orders above '
        '${threshold.toStringAsFixed(1)}% may trigger warnings or blocks.',
      );
    } else if (exceedsMaxSpread) {
      messageParts.add(
        'Wide spread increases slippage risk; consider a limit order near midpoint.',
      );
    }
    if (isExtendedHours) {
      messageParts.add(
        'Extended-hours books are thinner and subject to sudden gaps.',
      );
    } else if (isClosed) {
      messageParts.add(
        'Orders queued while closed face overnight gap risk at the next open.',
      );
    }
    if (gapPercent != null && gapPercent.abs() >= overnightGapWarningPercent) {
      final sign = gapPercent >= 0 ? '+' : '';
      messageParts.add(
        'Extended-hours move: $sign${gapPercent.toStringAsFixed(1)}% vs prior close.',
      );
    }

    final warningMessage = messageParts.isEmpty ? null : messageParts.join(' ');

    final semanticsParts = <String>[
      if (hasValidSpread)
        'Bid ask spread ${spreadPercent.toStringAsFixed(1)} percent, '
            '${level.name}.'
      else
        'Bid ask spread unavailable.',
      if (isExtendedHours || isClosed) '$sessionLabel session.',
      if (blockedForUnavailableQuote)
        'Live order blocked until a verifiable quote is available.'
      else if (blocked)
        'Live order blocked by spread guardrail.',
      if (isPaperBypass) 'Paper trade guardrail bypassed.',
      if (gapPercent != null && gapPercent.abs() >= overnightGapWarningPercent)
        'Overnight gap ${gapPercent.toStringAsFixed(1)} percent.',
    ];

    return SpreadLiquidityAssessment(
      bidPrice: bidPrice,
      askPrice: askPrice,
      midpoint: midpoint,
      spreadAmount: spreadAmount,
      spreadPercent: spreadPercent,
      estimatedSpreadCost: estimatedSpreadCost,
      overnightGapPercent: gapPercent,
      level: level,
      session: activeSession,
      isExtendedHours: isExtendedHours,
      isClosed: isClosed,
      isOption: isOption,
      maxSpreadPercentThreshold: threshold,
      exceedsMaxSpread: exceedsMaxSpread,
      isPaperBypass: isPaperBypass,
      blocked: blocked,
      blockedForUnavailableQuote: blockedForUnavailableQuote,
      badgeLabel: badgeLabel,
      title: title,
      warningMessage: warningMessage,
      semanticsLabel: semanticsParts.join(' '),
    );
  }

  /// Convenience wrapper for an equity [Quote].
  static SpreadLiquidityAssessment evaluateEquityQuote(
    Quote? quote, {
    TradingSession? session,
    double? maxSpreadPercent,
    bool isPaperTrade = false,
    bool guardrailsEnabled = true,
    bool blockOnExceed = false,
    double? regularClosePrice,
    double? quantity,
  }) {
    return evaluateQuote(
      bidPrice: quote?.bidPrice,
      askPrice: quote?.askPrice,
      session: session,
      maxSpreadPercent: maxSpreadPercent,
      isOption: false,
      isPaperTrade: isPaperTrade,
      guardrailsEnabled: guardrailsEnabled,
      blockOnExceed: blockOnExceed,
      lastExtendedHoursPrice: quote?.lastExtendedHoursTradePrice,
      previousClose: quote?.adjustedPreviousClose ?? quote?.previousClose,
      regularClosePrice: regularClosePrice,
      quantity: quantity,
    );
  }

  /// Convenience wrapper for an option contract's [OptionMarketData].
  static SpreadLiquidityAssessment evaluateOptionMarketData(
    OptionMarketData? marketData, {
    TradingSession? session,
    double? maxSpreadPercent,
    bool isPaperTrade = false,
    bool guardrailsEnabled = true,
    bool blockOnExceed = false,
    double? quantity,
  }) {
    return evaluateQuote(
      bidPrice: marketData?.bidPrice,
      askPrice: marketData?.askPrice,
      session: session,
      maxSpreadPercent: maxSpreadPercent,
      isOption: true,
      isPaperTrade: isPaperTrade,
      guardrailsEnabled: guardrailsEnabled,
      blockOnExceed: blockOnExceed,
      quantity: quantity,
    );
  }
}
