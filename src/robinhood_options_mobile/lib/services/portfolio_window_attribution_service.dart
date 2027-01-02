import 'dart:math' as math;

import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/forex_holding.dart';
import 'package:robinhood_options_mobile/model/instrument_historical.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals_store.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_historicals_store.dart';
import 'package:robinhood_options_mobile/model/option_order.dart';
import 'package:robinhood_options_mobile/model/portfolio_window_attribution.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/utils/json.dart';

/// Pure, side-effect-free on-device attribution engine for a user-selected
/// portfolio chart window `[startTime, endTime]`.
///
/// Estimates why the portfolio moved during the window using hydrated local
/// holdings, historical bar prices, recorded dividends, filled orders, and
/// a benchmark comparison (default `SPY`).
class PortfolioWindowAttributionService {
  const PortfolioWindowAttributionService._();

  static const String defaultBenchmarkSymbol = 'SPY';
  static const int maxConcurrentSymbols = 20;

  /// Pure attribution calculation suitable for direct unit testing.
  static PortfolioWindowAttribution computeAttribution({
    required DateTime startTime,
    required DateTime endTime,
    required double startEquity,
    required double endEquity,
    required List<InstrumentPosition> equityPositions,
    required List<OptionAggregatePosition> optionPositions,
    List<dynamic> futuresPositions = const [],
    List<ForexHolding> forexHoldings = const [],
    required Map<String, List<InstrumentHistorical>> symbolHistoricals,
    Map<String, List<InstrumentHistorical>> optionHistoricals = const {},
    Map<String, List<InstrumentHistorical>> futuresHistoricals = const {},
    Map<String, List<InstrumentHistorical>> forexHistoricals = const {},
    String benchmarkSymbol = defaultBenchmarkSymbol,
    List<InstrumentHistorical> benchmarkBars = const [],
    List<dynamic> dividends = const [],
    List<dynamic> interests = const [],
    List<InstrumentOrder> instrumentOrders = const [],
    List<OptionOrder> optionOrders = const [],
    String dataSource = 'On-device hydrated stores & historical bars',
    DateTime? calculatedAt,
    int missingSymbolsCount = 0,
  }) {
    final normalizedStart = startTime.isBefore(endTime) ? startTime : endTime;
    final normalizedEnd = startTime.isBefore(endTime) ? endTime : startTime;
    final effectiveStartEquity =
        startTime.isBefore(endTime) ? startEquity : endEquity;
    final effectiveEndEquity =
        startTime.isBefore(endTime) ? endEquity : startEquity;

    final portfolioDollarChange = effectiveEndEquity - effectiveStartEquity;
    final safeStartBasis = effectiveStartEquity.abs();
    final portfolioPercentChange =
        safeStartBasis > 0 ? (portfolioDollarChange / safeStartBasis) : 0.0;

    final contributors = <PortfolioWindowContributor>[];
    int missing = missingSymbolsCount;

    // Pre-index filled equity orders inside [startTime, endTime] by symbol
    final windowOrdersBySymbol = <String, List<InstrumentOrder>>{};
    for (final order in instrumentOrders) {
      if (order.state.toLowerCase() != 'filled') continue;
      final ts = order.updatedAt ?? order.createdAt;
      if (ts == null || !_isWithinWindow(ts, normalizedStart, normalizedEnd)) {
        continue;
      }
      final sym = (order.instrumentObj?.symbol ?? '').trim().toUpperCase();
      if (sym.isEmpty) continue;
      windowOrdersBySymbol.putIfAbsent(sym, () => []).add(order);
    }

    // 1. Equity positions contribution (adjusted for intra-window fills)
    final handledEquitySymbols = <String>{};
    for (final pos in equityPositions) {
      final currentQty = pos.quantity ?? 0.0;
      final symbol = (pos.instrumentObj?.symbol ?? '').trim().toUpperCase();
      if (symbol.isEmpty) continue;
      final symOrders = windowOrdersBySymbol[symbol] ?? const [];
      if (currentQty.abs() < 1e-9 && symOrders.isEmpty) continue;
      handledEquitySymbols.add(symbol);

      final bars = symbolHistoricals[symbol];
      final pricePair = _resolveStartEndPrices(
        bars ?? const [],
        normalizedStart,
        normalizedEnd,
      );
      if (pricePair == null) {
        missing++;
        continue;
      }

      final startPrice = pricePair.$1;
      final endPrice = pricePair.$2;
      double netSignedOrderQty = 0.0;
      double intraWindowFillPnl = 0.0;
      for (final ord in symOrders) {
        final q = ord.cumulativeQuantity ?? ord.quantity ?? 0.0;
        final fillPrice = ord.averagePrice ?? ord.price ?? 0.0;
        final fees = ord.fees ?? 0.0;
        final isSell = ord.side.toLowerCase() == 'sell';
        final signedQ = isSell ? -q : q;
        netSignedOrderQty += signedQ;
        if (fillPrice > 0) {
          intraWindowFillPnl += signedQ * (endPrice - fillPrice) - fees;
        }
      }

      final startQty = currentQty - netSignedOrderQty;
      final delta = endPrice - startPrice;
      final isShort = currentQty < 0 || (currentQty == 0 && startQty < 0);
      final contributionDollar = startQty * delta + intraWindowFillPnl;
      final priceChangePct = startPrice > 0 ? delta / startPrice : 0.0;
      final shareOfPortfolio =
          safeStartBasis > 0 ? contributionDollar / safeStartBasis : 0.0;

      final name =
          pos.instrumentObj?.simpleName ?? pos.instrumentObj?.name ?? symbol;

      contributors.add(
        PortfolioWindowContributor(
          symbol: symbol,
          displayName: name,
          assetType: WindowContributorAssetType.stock,
          quantity: currentQty != 0 ? currentQty : startQty,
          startPrice: startPrice,
          endPrice: endPrice,
          priceChangePercent: priceChangePct,
          contributionDollar: contributionDollar,
          contributionShareOfPortfolio: shareOfPortfolio,
          isShort: isShort,
          instrumentPosition: pos,
        ),
      );
    }

    // 1b. Equity positions completely closed inside [startTime, endTime]
    for (final entry in windowOrdersBySymbol.entries) {
      if (handledEquitySymbols.contains(entry.key)) continue;
      final symbol = entry.key;
      final symOrders = entry.value;
      final bars = symbolHistoricals[symbol];
      final pricePair = _resolveStartEndPrices(
        bars ?? const [],
        normalizedStart,
        normalizedEnd,
      );
      if (pricePair == null) {
        missing++;
        continue;
      }

      final startPrice = pricePair.$1;
      final endPrice = pricePair.$2;
      double netSignedOrderQty = 0.0;
      double intraWindowFillPnl = 0.0;
      for (final ord in symOrders) {
        final q = ord.cumulativeQuantity ?? ord.quantity ?? 0.0;
        final fillPrice = ord.averagePrice ?? ord.price ?? 0.0;
        final fees = ord.fees ?? 0.0;
        final isSell = ord.side.toLowerCase() == 'sell';
        final signedQ = isSell ? -q : q;
        netSignedOrderQty += signedQ;
        if (fillPrice > 0) {
          intraWindowFillPnl += signedQ * (endPrice - fillPrice) - fees;
        }
      }

      final startQty = -netSignedOrderQty;
      final delta = endPrice - startPrice;
      final contributionDollar = startQty * delta + intraWindowFillPnl;
      if (contributionDollar.abs() < 0.004) continue;
      final priceChangePct = startPrice > 0 ? delta / startPrice : 0.0;
      final shareOfPortfolio =
          safeStartBasis > 0 ? contributionDollar / safeStartBasis : 0.0;
      final name = symOrders.first.instrumentObj?.simpleName ??
          symOrders.first.instrumentObj?.name ??
          symbol;

      contributors.add(
        PortfolioWindowContributor(
          symbol: symbol,
          displayName: name,
          assetType: WindowContributorAssetType.stock,
          quantity: startQty,
          startPrice: startPrice,
          endPrice: endPrice,
          priceChangePercent: priceChangePct,
          contributionDollar: contributionDollar,
          contributionShareOfPortfolio: shareOfPortfolio,
          isShort: startQty < 0,
        ),
      );
    }

    // 2. Option positions contribution
    for (final pos in optionPositions) {
      final rawQty = pos.quantity ?? 0.0;
      if (rawQty.abs() < 1e-9) continue;

      final optId = pos.optionInstrument?.id ??
          (pos.legs.isNotEmpty
              ? _extractOptionId(pos.legs.first.option)
              : null);
      if (optId == null || optId.isEmpty) continue;

      final bars = optionHistoricals[optId];
      final pricePair = _resolveStartEndPrices(
        bars ?? const [],
        normalizedStart,
        normalizedEnd,
      );
      if (pricePair == null) {
        missing++;
        continue;
      }

      final multiplier =
          (pos.tradeValueMultiplier != null && pos.tradeValueMultiplier! > 0)
              ? pos.tradeValueMultiplier!
              : 100.0;
      final isShort = pos.direction.toLowerCase() == 'credit';
      final signedContracts = isShort ? -rawQty.abs() : rawQty.abs();
      final startPrice = pricePair.$1;
      final endPrice = pricePair.$2;
      final delta = endPrice - startPrice;
      final contributionDollar = delta * signedContracts * multiplier;
      final priceChangePct = startPrice > 0 ? delta / startPrice : 0.0;
      final shareOfPortfolio =
          safeStartBasis > 0 ? contributionDollar / safeStartBasis : 0.0;

      final symbol = pos.symbol.trim().toUpperCase();
      final label = _formatOptionDisplayName(pos);

      contributors.add(
        PortfolioWindowContributor(
          symbol: symbol,
          displayName: label,
          assetType: WindowContributorAssetType.option,
          quantity: signedContracts,
          startPrice: startPrice,
          endPrice: endPrice,
          priceChangePercent: priceChangePct,
          contributionDollar: contributionDollar,
          contributionShareOfPortfolio: shareOfPortfolio,
          isShort: isShort,
          optionPosition: pos,
        ),
      );
    }

    // 2.5. Futures positions contribution
    for (final raw in futuresPositions) {
      if (raw is! Map) continue;
      final contractId = raw['contractId']?.toString().trim() ?? '';
      if (contractId.isEmpty) continue;

      final qty = parseDouble(raw['quantity']) ?? 0.0;
      if (qty.abs() < 1e-9) continue;

      final bars = futuresHistoricals[contractId];
      final pricePair = _resolveStartEndPrices(
        bars ?? const [],
        normalizedStart,
        normalizedEnd,
      );
      if (pricePair == null) {
        missing++;
        continue;
      }

      final contract = raw['contract'];
      final product = raw['product'];
      final parsedMultiplier = contract is Map
          ? (parseDouble(contract['multiplier']) ?? 0.0)
          : (parseDouble(raw['multiplier']) ?? 0.0);
      final multiplier = parsedMultiplier > 0 ? parsedMultiplier : 1.0;

      final startPrice = pricePair.$1;
      final endPrice = pricePair.$2;
      final delta = endPrice - startPrice;
      final isShort = qty < 0;
      final contributionDollar = delta * qty * multiplier;
      final priceChangePct = startPrice > 0 ? delta / startPrice : 0.0;
      final shareOfPortfolio =
          safeStartBasis > 0 ? contributionDollar / safeStartBasis : 0.0;

      final displaySymbol = (contract is Map
              ? (contract['rootSymbol'] ?? contract['symbol'])
              : (product is Map ? product['symbol'] : null))
          ?.toString()
          .trim()
          .toUpperCase();
      final symbol = (displaySymbol != null && displaySymbol.isNotEmpty)
          ? displaySymbol
          : contractId;
      final displayName = (contract is Map
              ? (contract['displayName'] ?? contract['symbol'] ?? symbol)
              : symbol)
          .toString();

      contributors.add(
        PortfolioWindowContributor(
          symbol: symbol,
          displayName: displayName,
          assetType: WindowContributorAssetType.future,
          quantity: qty,
          startPrice: startPrice,
          endPrice: endPrice,
          priceChangePercent: priceChangePct,
          contributionDollar: contributionDollar,
          contributionShareOfPortfolio: shareOfPortfolio,
          isShort: isShort,
          futurePosition: Map<String, dynamic>.from(raw),
        ),
      );
    }

    // 2.6. Crypto / Forex holdings contribution
    for (final holding in forexHoldings) {
      final qty = holding.quantity ?? 0.0;
      if (qty.abs() < 1e-9) continue;

      final code = holding.currencyCode.trim().toUpperCase();
      final historicalId =
          holding.quoteObj?.id.isNotEmpty == true ? holding.quoteObj!.id : code;
      if (historicalId.isEmpty) continue;

      final bars = forexHistoricals[historicalId] ?? forexHistoricals[code];
      final pricePair = _resolveStartEndPrices(
        bars ?? const [],
        normalizedStart,
        normalizedEnd,
      );
      if (pricePair == null) {
        missing++;
        continue;
      }

      final startPrice = pricePair.$1;
      final endPrice = pricePair.$2;
      final delta = endPrice - startPrice;
      final contributionDollar = delta * qty;
      final priceChangePct = startPrice > 0 ? delta / startPrice : 0.0;
      final shareOfPortfolio =
          safeStartBasis > 0 ? contributionDollar / safeStartBasis : 0.0;

      contributors.add(
        PortfolioWindowContributor(
          symbol: code.isNotEmpty ? code : historicalId,
          displayName:
              holding.currencyName.isNotEmpty ? holding.currencyName : code,
          assetType: WindowContributorAssetType.crypto,
          quantity: qty,
          startPrice: startPrice,
          endPrice: endPrice,
          priceChangePercent: priceChangePct,
          contributionDollar: contributionDollar,
          contributionShareOfPortfolio: shareOfPortfolio,
          isShort: qty < 0,
          forexHolding: holding,
        ),
      );
    }

    // Sort descending by absolute dollar impact
    contributors.sort(
      (a, b) =>
          b.contributionDollar.abs().compareTo(a.contributionDollar.abs()),
    );

    final gainers = contributors
        .where((c) => c.contributionDollar > 0.004)
        .toList()
      ..sort((a, b) => b.contributionDollar.compareTo(a.contributionDollar));

    final detractors = contributors
        .where((c) => c.contributionDollar < -0.004)
        .toList()
      ..sort((a, b) => a.contributionDollar.compareTo(b.contributionDollar));

    final totalAttributedPriceDollar = contributors.fold<double>(
      0.0,
      (sum, c) => sum + c.contributionDollar,
    );

    // 3. Dividends & filled orders inside [startTime, endTime]
    final cashFlows = <PortfolioWindowCashFlowItem>[];
    double dividendsTotal = 0.0;
    for (final div in dividends) {
      if (div is! Map) continue;
      final dateStr =
          div['paid_at'] ?? div['payable_date'] ?? div['record_date'];
      final ts = dateStr is String ? DateTime.tryParse(dateStr) : null;
      if (ts == null) continue;
      if (!_isWithinWindow(ts, normalizedStart, normalizedEnd)) continue;

      final amount = parseDouble(div['amount']) ?? 0.0;
      if (amount.abs() < 0.001) continue;
      dividendsTotal += amount;
      final state = (div['state'] ?? 'dividend').toString();
      cashFlows.add(
        PortfolioWindowCashFlowItem(
          label: 'Dividend ($state)',
          type: 'dividend',
          timestamp: ts,
          amount: amount,
          symbol: div['symbol']?.toString().toUpperCase(),
        ),
      );
    }

    // 3b. Cash interest payments inside [startTime, endTime]
    double interestTotal = 0.0;
    for (final item in interests) {
      if (item is! Map) continue;
      if (item['state']?.toString().toLowerCase() == 'voided') continue;
      final dateStr =
          item['pay_date'] ?? item['paid_at'] ?? item['payment_date'];
      final ts = dateStr is String ? DateTime.tryParse(dateStr) : null;
      if (ts == null) continue;
      if (!_isWithinWindow(ts, normalizedStart, normalizedEnd)) continue;

      final rawAmount = item['amount'];
      final amount = rawAmount is Map
          ? (parseDouble(rawAmount['amount']) ?? 0.0)
          : (parseDouble(rawAmount) ?? 0.0);
      if (amount.abs() < 0.001) continue;
      interestTotal += amount;
      cashFlows.add(
        PortfolioWindowCashFlowItem(
          label: 'Interest payment',
          type: 'interest',
          timestamp: ts,
          amount: amount,
        ),
      );
    }

    int tradesCount = 0;
    for (final order in instrumentOrders) {
      if (order.state.toLowerCase() != 'filled') continue;
      final ts = order.updatedAt ?? order.createdAt;
      if (ts == null || !_isWithinWindow(ts, normalizedStart, normalizedEnd)) {
        continue;
      }
      tradesCount++;
      final qty = order.cumulativeQuantity ?? order.quantity ?? 0.0;
      final avg = order.averagePrice ?? order.price ?? 0.0;
      final notional = qty * avg;
      final side = order.side.toLowerCase() == 'sell' ? 'Sold' : 'Bought';
      final sym = order.instrumentObj?.symbol ?? '';
      cashFlows.add(
        PortfolioWindowCashFlowItem(
          label: sym.isNotEmpty
              ? '$side ${qty.toStringAsFixed(qty == qty.roundToDouble() ? 0 : 2)} $sym'
              : '$side equity',
          type: 'equity_order',
          timestamp: ts,
          amount: notional * (order.side.toLowerCase() == 'sell' ? 1 : -1),
          symbol: sym.isNotEmpty ? sym.toUpperCase() : null,
        ),
      );
    }

    for (final order in optionOrders) {
      if (order.state.toLowerCase() != 'filled') continue;
      final ts = order.updatedAt ?? order.createdAt;
      if (ts == null || !_isWithinWindow(ts, normalizedStart, normalizedEnd)) {
        continue;
      }
      tradesCount++;
      final qty = order.processedQuantity ?? order.quantity ?? 0.0;
      final premium = order.processedPremium ?? order.premium ?? 0.0;
      final isCredit = order.direction.toLowerCase() == 'credit';
      cashFlows.add(
        PortfolioWindowCashFlowItem(
          label:
              '${isCredit ? 'Sold' : 'Bought'} ${qty.toStringAsFixed(0)} ${order.chainSymbol} opt',
          type: 'option_order',
          timestamp: ts,
          amount: isCredit ? premium.abs() : -premium.abs(),
          symbol: order.chainSymbol.toUpperCase(),
        ),
      );
    }

    cashFlows.sort((a, b) => b.timestamp.compareTo(a.timestamp));

    // 4. Residual reconciliation
    final residualDollar = portfolioDollarChange -
        totalAttributedPriceDollar -
        dividendsTotal -
        interestTotal;

    // 5. Benchmark comparison
    double? benchmarkPercentChange;
    double? excessReturnPercent;
    final benchPair = _resolveStartEndPrices(
      benchmarkBars,
      normalizedStart,
      normalizedEnd,
    );
    if (benchPair != null && benchPair.$1 > 0) {
      benchmarkPercentChange = (benchPair.$2 - benchPair.$1) / benchPair.$1;
      excessReturnPercent = portfolioPercentChange - benchmarkPercentChange;
    }

    // 6. Descriptive, non-advisory provenance notes
    final notes = <String>[
      'Attribution is estimated on-device from current holdings (stocks, options, futures, crypto), historical bar closes, and recorded dividends, interest, and orders.',
      if (residualDollar.abs() >= 1.0)
        'Unexplained / Residual can reflect: (1) 5-minute historical bar closes lagging live portfolio mark/midpoint snapshots (especially on thinly traded options), (2) balances included in the broker performance chart outside hydrated stores (e.g., event contracts, futures cash/margin balances, pending cash sweep, or unsettled transfers), and (3) closed intra-window positions, bid/ask spreads, fees, or margin/borrow interest.',
      if (missing > 0)
        '$missing position${missing == 1 ? '' : 's'} lacked historical bars for this exact timeframe.',
      if (tradesCount > 0)
        '$tradesCount filled order${tradesCount == 1 ? '' : 's'} occurred inside this window and may shift current vs. historical share counts.',
    ];

    return PortfolioWindowAttribution(
      startTime: normalizedStart,
      endTime: normalizedEnd,
      startEquity: effectiveStartEquity,
      endEquity: effectiveEndEquity,
      portfolioDollarChange: portfolioDollarChange,
      portfolioPercentChange: portfolioPercentChange,
      benchmarkSymbol: benchmarkSymbol,
      benchmarkPercentChange: benchmarkPercentChange,
      excessReturnPercent: excessReturnPercent,
      contributors: contributors,
      gainers: gainers,
      detractors: detractors,
      totalAttributedPriceDollar: totalAttributedPriceDollar,
      dividendsTotal: dividendsTotal,
      interestTotal: interestTotal,
      residualDollar: residualDollar,
      tradesCount: tradesCount,
      cashFlows: cashFlows,
      missingSymbolsCount: missing,
      dataSource: dataSource,
      calculatedAt: calculatedAt ?? DateTime.now(),
      isApproximate: true,
      notes: notes,
    );
  }

  /// Fetches historical bars for the top equity holdings, option legs, and
  /// benchmark (`SPY`), then executes [computeAttribution] on-device.
  static Future<PortfolioWindowAttribution> fetchAndCompute({
    required IBrokerageService service,
    required BrokerageUser user,
    required InstrumentHistoricalsStore instrumentHistoricalsStore,
    required OptionHistoricalsStore optionHistoricalsStore,
    required DateTime startTime,
    required DateTime endTime,
    required double startEquity,
    required double endEquity,
    required ChartDateSpan chartDateSpan,
    required Bounds bounds,
    required List<InstrumentPosition> equityPositions,
    required List<OptionAggregatePosition> optionPositions,
    List<dynamic> futuresPositions = const [],
    List<ForexHolding> forexHoldings = const [],
    List<dynamic> dividends = const [],
    List<dynamic> interests = const [],
    List<InstrumentOrder> instrumentOrders = const [],
    List<OptionOrder> optionOrders = const [],
    String benchmarkSymbol = defaultBenchmarkSymbol,
  }) async {
    final symbolHistoricals = <String, List<InstrumentHistorical>>{};
    final optionHistoricals = <String, List<InstrumentHistorical>>{};
    final futuresHistoricals = <String, List<InstrumentHistorical>>{};
    final forexHistoricals = <String, List<InstrumentHistorical>>{};
    int missingCount = 0;

    // Prioritize top equity positions by current market value
    final sortedEquities = List<InstrumentPosition>.from(equityPositions)
      ..sort((a, b) => b.marketValue.abs().compareTo(a.marketValue.abs()));
    final equityTargets = sortedEquities.take(maxConcurrentSymbols).toList();
    if (sortedEquities.length > equityTargets.length) {
      missingCount += sortedEquities.length - equityTargets.length;
    }

    final symbolsToFetch = <String>{
      benchmarkSymbol.toUpperCase(),
      for (final pos in equityTargets)
        if ((pos.instrumentObj?.symbol ?? '').trim().isNotEmpty)
          pos.instrumentObj!.symbol.trim().toUpperCase(),
      for (final ord in instrumentOrders)
        if (ord.state.toLowerCase() == 'filled' &&
            (ord.instrumentObj?.symbol ?? '').trim().isNotEmpty &&
            (ord.updatedAt ?? ord.createdAt) != null &&
            _isWithinWindow(
                ord.updatedAt ?? ord.createdAt!, startTime, endTime))
          ord.instrumentObj!.symbol.trim().toUpperCase(),
    };

    final equityBounds =
        (chartDateSpan == ChartDateSpan.day && bounds == Bounds.regular)
            ? Bounds.trading
            : bounds;

    await Future.wait(
      symbolsToFetch.map((symbol) async {
        try {
          var result = await service
              .getInstrumentHistoricals(
                user,
                instrumentHistoricalsStore,
                symbol,
                includeInactive: true,
                chartDateSpanFilter: chartDateSpan,
                chartBoundsFilter: equityBounds,
              )
              .timeout(const Duration(seconds: 8));
          if (result.historicals.isEmpty && equityBounds != bounds) {
            result = await service
                .getInstrumentHistoricals(
                  user,
                  instrumentHistoricalsStore,
                  symbol,
                  includeInactive: true,
                  chartDateSpanFilter: chartDateSpan,
                  chartBoundsFilter: bounds,
                )
                .timeout(const Duration(seconds: 8));
          }
          symbolHistoricals[symbol] = _withPreviousCloseAnchor(
            result.historicals,
            result.previousClosePrice,
            result.previousCloseTime,
          );
        } catch (_) {
          // Leave missing; accounted for cleanly in attribution notes.
        }
      }),
    );

    // Fetch option historicals per leg ID (capped for responsiveness)
    final optionIds = <String>{};
    for (final pos in optionPositions) {
      final id = pos.optionInstrument?.id ??
          (pos.legs.isNotEmpty
              ? _extractOptionId(pos.legs.first.option)
              : null);
      if (id != null && id.isNotEmpty) {
        optionIds.add(id);
      }
    }

    await Future.wait(
      optionIds.take(maxConcurrentSymbols).map((id) async {
        try {
          final optHist = await service
              .getOptionHistoricals(
                user,
                optionHistoricalsStore,
                [id],
                chartDateSpanFilter: chartDateSpan,
                chartBoundsFilter: bounds,
              )
              .timeout(const Duration(seconds: 8));
          if (optHist.historicals.isNotEmpty) {
            optionHistoricals[id] = _withPreviousCloseAnchor(
              optHist.historicals,
              optHist.previousClosePrice,
              optHist.previousCloseTime,
            );
          }
        } catch (_) {
          // Leave missing; options without bars count in missingSymbolsCount.
        }
      }),
    );

    // Fetch futures historicals per contract ID (capped for responsiveness)
    final futureContractIds = <String>{};
    for (final raw in futuresPositions) {
      if (raw is! Map) continue;
      final id = raw['contractId']?.toString().trim() ?? '';
      if (id.isNotEmpty) {
        futureContractIds.add(id);
      }
    }

    await Future.wait(
      futureContractIds.take(maxConcurrentSymbols).map((contractId) async {
        try {
          var futHist = await service
              .getFuturesHistoricals(
                user,
                contractId,
                chartDateSpanFilter: chartDateSpan,
                chartBoundsFilter: Bounds.t24_7,
              )
              .timeout(const Duration(seconds: 8));
          if ((futHist == null || futHist.historicals.isEmpty) &&
              bounds != Bounds.t24_7) {
            futHist = await service
                .getFuturesHistoricals(
                  user,
                  contractId,
                  chartDateSpanFilter: chartDateSpan,
                  chartBoundsFilter: bounds,
                )
                .timeout(const Duration(seconds: 8));
          }
          if (futHist != null && futHist.historicals.isNotEmpty) {
            futuresHistoricals[contractId] = futHist.historicals;
          }
        } catch (_) {
          // Leave missing; futures without bars count in missingSymbolsCount.
        }
      }),
    );

    // Fetch crypto/forex historicals (24/7 bounds)
    final forexTargets = <String>{
      for (final holding in forexHoldings)
        if ((holding.quantity ?? 0).abs() >= 1e-9)
          (holding.quoteObj?.id.isNotEmpty == true
              ? holding.quoteObj!.id
              : holding.currencyCode.trim().toUpperCase()),
    }..removeWhere((id) => id.isEmpty);

    await Future.wait(
      forexTargets.take(maxConcurrentSymbols).map((id) async {
        try {
          final fxHist = await service
              .getForexHistoricals(
                user,
                id,
                chartBoundsFilter: Bounds.t24_7,
                chartDateSpanFilter: chartDateSpan,
              )
              .timeout(const Duration(seconds: 8));
          if (fxHist.historicals.isNotEmpty) {
            forexHistoricals[id] = _withPreviousCloseAnchor(
              fxHist.historicals,
              fxHist.previousClosePrice,
              fxHist.previousCloseTime,
            );
          }
        } catch (_) {
          // Leave missing; accounted for in missingSymbolsCount.
        }
      }),
    );

    final benchmarkBars =
        symbolHistoricals[benchmarkSymbol.toUpperCase()] ?? const [];

    return computeAttribution(
      startTime: startTime,
      endTime: endTime,
      startEquity: startEquity,
      endEquity: endEquity,
      equityPositions: equityPositions,
      optionPositions: optionPositions,
      futuresPositions: futuresPositions,
      forexHoldings: forexHoldings,
      symbolHistoricals: symbolHistoricals,
      optionHistoricals: optionHistoricals,
      futuresHistoricals: futuresHistoricals,
      forexHistoricals: forexHistoricals,
      benchmarkSymbol: benchmarkSymbol.toUpperCase(),
      benchmarkBars: benchmarkBars,
      dividends: dividends,
      interests: interests,
      instrumentOrders: instrumentOrders,
      optionOrders: optionOrders,
      missingSymbolsCount: missingCount,
      calculatedAt: DateTime.now(),
    );
  }

  static List<InstrumentHistorical> _withPreviousCloseAnchor(
    List<InstrumentHistorical> bars,
    double? previousClosePrice,
    DateTime? previousCloseTime,
  ) {
    if (previousClosePrice == null ||
        previousClosePrice <= 0 ||
        previousClosePrice.isNaN) {
      return bars;
    }
    if (bars.isEmpty) return bars;
    final firstTs = bars.first.beginsAt;
    final anchorTs =
        previousCloseTime ?? firstTs?.subtract(const Duration(seconds: 1));
    if (anchorTs == null) return bars;
    if (firstTs != null && !anchorTs.isBefore(firstTs)) return bars;
    return [
      InstrumentHistorical(
        anchorTs,
        previousClosePrice,
        previousClosePrice,
        previousClosePrice,
        previousClosePrice,
        0,
        '',
        false,
      ),
      ...bars,
    ];
  }

  static (double, double)? _resolveStartEndPrices(
    List<InstrumentHistorical> bars,
    DateTime startTime,
    DateTime endTime,
  ) {
    final valid = bars
        .where(
          (b) =>
              b.beginsAt != null &&
              ((b.closePrice != null && b.closePrice! > 0) ||
                  (b.openPrice != null && b.openPrice! > 0)),
        )
        .toList()
      ..sort((a, b) => a.beginsAt!.compareTo(b.beginsAt!));

    if (valid.isEmpty) return null;

    // Start price: last bar at or before startTime, else first bar in window
    InstrumentHistorical? startBar;
    for (final b in valid) {
      if (!b.beginsAt!.isAfter(startTime)) {
        startBar = b;
      } else {
        break;
      }
    }
    bool usedFirstInWindow = false;
    if (startBar == null) {
      for (final b in valid) {
        if (!b.beginsAt!.isAfter(endTime)) {
          startBar = b;
          usedFirstInWindow = true;
          break;
        }
      }
    }
    startBar ??= valid.first;

    // End price: last bar at or before endTime
    InstrumentHistorical? endBar;
    for (final b in valid) {
      if (!b.beginsAt!.isAfter(endTime)) {
        endBar = b;
      } else {
        break;
      }
    }
    endBar ??= valid.last;

    final startPrice = usedFirstInWindow
        ? (startBar.openPrice ?? startBar.closePrice)
        : (startBar.closePrice ?? startBar.openPrice);
    final endPrice = endBar.closePrice ?? endBar.openPrice;

    if (startPrice == null ||
        endPrice == null ||
        startPrice <= 0 ||
        endPrice <= 0 ||
        startPrice.isNaN ||
        endPrice.isNaN) {
      return null;
    }

    return (startPrice, endPrice);
  }

  static bool _isWithinWindow(DateTime ts, DateTime start, DateTime end) {
    final t = ts.toUtc();
    return !t.isBefore(start.toUtc()) && !t.isAfter(end.toUtc());
  }

  static String? _extractOptionId(String urlOrId) {
    final trimmed = urlOrId.trim();
    if (trimmed.isEmpty) return null;
    if (!trimmed.contains('/')) return trimmed;
    final parts = trimmed.split('/').where((p) => p.isNotEmpty).toList();
    return parts.isEmpty ? null : parts.last;
  }

  static String _formatOptionDisplayName(OptionAggregatePosition pos) {
    final opt = pos.optionInstrument;
    if (opt != null) {
      final type = opt.type.toUpperCase();
      final strike = opt.strikePrice != null
          ? '\$${opt.strikePrice!.toStringAsFixed(opt.strikePrice! == opt.strikePrice!.roundToDouble() ? 0 : 2)}'
          : '';
      return '${pos.symbol} $strike $type'.trim();
    }
    return '${pos.symbol} ${pos.strategy}'.trim();
  }

  /// Converts a naive local [DateTime] holding Eastern Time wall-clock fields
  /// (as produced by `EquityHistorical.fromPerformanceJson` when `useNewHp` is
  /// true) into its true UTC instant so it aligns with UTC bar timestamps.
  static DateTime easternWallClockToUtc(DateTime dt) {
    final offsetHours = _easternOffsetHours(dt.month, dt.day);
    return DateTime.utc(
      dt.year,
      dt.month,
      dt.day,
      dt.hour - offsetHours,
      dt.minute,
      dt.second,
    );
  }

  static int _easternOffsetHours(int month, int day) {
    if (month > 3 && month < 11) {
      return -4; // EDT (UTC-4)
    } else if (month == 3 && day >= 8) {
      return -4;
    } else if (month == 11 && day <= 7) {
      return -4;
    }
    return -5; // EST (UTC-5)
  }

  /// Helper to clamp bar proportion for responsive horizontal contribution bars.
  static double normalizedImpactRatio(double value, double maxAbsValue) {
    if (maxAbsValue <= 0 || value.isNaN || value.isInfinite) return 0.0;
    return math.min(1.0, math.max(0.0, value.abs() / maxAbsValue));
  }
}
