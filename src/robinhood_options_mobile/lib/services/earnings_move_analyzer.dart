import 'dart:math';

import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/earnings_iv_crush_model.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_historical.dart';
import 'package:robinhood_options_mobile/model/instrument_historicals_store.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/yahoo_service.dart';

/// Correlates historical earnings dates with daily price bars and front-month
/// ATM straddle pricing (`0.84 × straddle price`) without synthetic fabrication.
class EarningsMoveAnalyzer {
  static const double straddleImpliedMoveFactor = 0.84;

  /// Fetches earnings dates and 5Y daily bars from [service] (falling back to
  /// [YahooService] if the brokerage returns empty bars) and computes analysis.
  static Future<EarningsMoveAnalysis> fetchAndAnalyze({
    required String symbol,
    required double spotPrice,
    IBrokerageService? service,
    BrokerageUser? brokerageUser,
    Instrument? instrument,
    InstrumentHistoricalsStore? historicalsStore,
    List<dynamic>? rawEarnings,
    List<InstrumentHistorical>? historicalBars,
    List<OptionInstrument>? optionInstruments,
    List<Map<String, dynamic>>? optionsChains,
    DateTime? nextEarningsDate,
    double? currentIv,
    DateTime? simulatedNow,
    YahooService? yahooService,
  }) async {
    var earnings = rawEarnings ?? instrument?.earningsObj;
    if ((earnings == null || earnings.isEmpty) &&
        service != null &&
        brokerageUser != null &&
        instrument != null &&
        instrument.id.isNotEmpty) {
      try {
        earnings = await service.getEarnings(brokerageUser, instrument.id);
      } catch (_) {
        // Proceed cleanly with whatever earnings data is available.
      }
    }

    var bars = historicalBars;
    if (bars == null || bars.isEmpty) {
      if (service != null && brokerageUser != null) {
        try {
          final store = historicalsStore ?? InstrumentHistoricalsStore();
          final result = await service.getInstrumentHistoricals(
            brokerageUser,
            store,
            symbol,
            chartDateSpanFilter: ChartDateSpan.year_5,
            chartBoundsFilter: Bounds.regular,
            chartInterval: 'day',
          );
          if (result.historicals.isNotEmpty) {
            bars = result.historicals;
          }
        } catch (_) {
          // Fall back to Yahoo Finance daily bars below.
        }
      }
      if (bars == null || bars.isEmpty) {
        try {
          final yahoo = yahooService ?? YahooService();
          bars = await yahoo.getHistoricals(symbol, '5y', '1d');
        } catch (_) {
          bars = const [];
        }
      }
    }

    return analyze(
      symbol: symbol,
      spotPrice: spotPrice,
      nextEarningsDate: nextEarningsDate,
      currentIv: currentIv,
      rawEarnings: earnings,
      historicalBars: bars,
      optionInstruments: optionInstruments,
      optionsChains: optionsChains,
      simulatedNow: simulatedNow,
    );
  }

  /// Pure synchronous analyzer combining real historical daily bars, earnings
  /// dates/timings, and live or IV-estimated ATM straddle pricing.
  static EarningsMoveAnalysis analyze({
    required String symbol,
    required double spotPrice,
    DateTime? nextEarningsDate,
    double? currentIv,
    List<dynamic>? rawEarnings,
    List<InstrumentHistorical>? historicalBars,
    List<OptionInstrument>? optionInstruments,
    List<Map<String, dynamic>>? optionsChains,
    DateTime? simulatedNow,
  }) {
    final now = simulatedNow ?? DateTime.now();
    final safeSpot = spotPrice > 0 ? spotPrice : 0.0;

    final resolvedNextDate =
        nextEarningsDate ?? _findNextEarningsDate(rawEarnings, now);
    final int? daysToEarnings = resolvedNextDate != null
        ? max(0, _dateOnly(resolvedNextDate).difference(_dateOnly(now)).inDays)
        : null;

    final double effectiveCurrentIv = (currentIv != null && currentIv > 0)
        ? currentIv
        : _estimateCurrentIv(optionInstruments, optionsChains);

    final straddlePre = _extractStraddleQuotes(
      spotPrice: safeSpot,
      currentIv: effectiveCurrentIv,
      optionInstruments: optionInstruments,
      optionsChains: optionsChains,
      nextEarningsDate: resolvedNextDate,
      daysToEarnings: daysToEarnings,
    );

    final double? currentImpliedMovePct =
        straddlePre.impliedMovePct > 0 ? straddlePre.impliedMovePct : null;

    final quarters = _correlateHistoricalQuarters(
      rawEarnings: rawEarnings,
      historicalBars: historicalBars,
      referenceImpliedMovePct: currentImpliedMovePct,
      now: now,
    );

    final summary = _computeSummary(quarters, effectiveCurrentIv);

    final double? expectedPostIv = summary.hasIvCrushData
        ? max(
            0.10,
            effectiveCurrentIv * (1.0 - (summary.averageIvCrushPct / 100.0)),
          )
        : null;

    final straddleEstimate = _finalizeStraddleEstimate(
      quote: straddlePre,
      spotPrice: safeSpot,
      expectedPostIv: expectedPostIv,
      summary: summary,
      quarters: quarters,
    );

    return EarningsMoveAnalysis(
      symbol: symbol,
      spotPrice: safeSpot,
      nextEarningsDate: resolvedNextDate,
      daysToEarnings: daysToEarnings,
      currentIv: effectiveCurrentIv,
      postEarningsEstimatedIv: expectedPostIv,
      summary: summary,
      quarters: quarters,
      straddleEstimate: straddleEstimate,
      updatedAt: now,
    );
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  static DateTime? _findNextEarningsDate(
    List<dynamic>? rawEarnings,
    DateTime now,
  ) {
    if (rawEarnings == null || rawEarnings.isEmpty) return null;
    final today = _dateOnly(now);
    DateTime? earliestUpcoming;
    for (final e in rawEarnings) {
      if (e is! Map) continue;
      final report = e['report'];
      if (report is! Map) continue;
      final dateStr = report['date']?.toString();
      if (dateStr == null) continue;
      final parsed = DateTime.tryParse(dateStr);
      if (parsed == null) continue;
      final d = _dateOnly(parsed);
      if (!d.isBefore(today)) {
        if (earliestUpcoming == null || d.isBefore(earliestUpcoming)) {
          earliestUpcoming = parsed;
        }
      }
    }
    return earliestUpcoming;
  }

  static List<_DailyBar> _normalizeDailyBars(
    List<InstrumentHistorical>? historicalBars,
  ) {
    if (historicalBars == null || historicalBars.isEmpty) return const [];
    final byDate = <DateTime, _DailyBar>{};
    for (final h in historicalBars) {
      if (h.beginsAt == null || h.closePrice == null || h.closePrice! <= 0) {
        continue;
      }
      final day = _dateOnly(h.beginsAt!.toLocal());
      byDate[day] = _DailyBar(
        date: day,
        open: (h.openPrice != null && h.openPrice! > 0) ? h.openPrice! : null,
        close: h.closePrice!,
      );
    }
    final list = byDate.values.toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    return list;
  }

  static List<EarningsQuarterRecord> _correlateHistoricalQuarters({
    List<dynamic>? rawEarnings,
    List<InstrumentHistorical>? historicalBars,
    double? referenceImpliedMovePct,
    required DateTime now,
  }) {
    if (rawEarnings == null || rawEarnings.isEmpty) return const [];
    final bars = _normalizeDailyBars(historicalBars);
    final today = _dateOnly(now);

    final parsedEvents = <_ParsedEarningsEvent>[];
    for (final item in rawEarnings) {
      if (item is! Map) continue;
      final report = item['report'];
      if (report is! Map) continue;
      final dateStr = report['date']?.toString();
      if (dateStr == null) continue;
      final reportDate = DateTime.tryParse(dateStr);
      if (reportDate == null) continue;
      final reportDay = _dateOnly(reportDate);
      if (!reportDay.isBefore(today)) continue;

      final epsMap = item['eps'] is Map ? item['eps'] as Map : null;
      final epsActual = _toDouble(item['actual_eps']) ??
          _toDouble(report['actual_eps']) ??
          _toDouble(epsMap?['actual']);
      final epsEstimate = _toDouble(item['consensus_eps']) ??
          _toDouble(report['consensus_eps']) ??
          _toDouble(epsMap?['estimate']);

      final timing = report['timing']?.toString().toLowerCase().trim();
      parsedEvents.add(_ParsedEarningsEvent(
        reportDate: reportDate,
        reportDay: reportDay,
        timing: timing,
        epsActual: epsActual,
        epsEstimate: epsEstimate,
        preIv: _toDouble(item['pre_earnings_iv']) ??
            _toDouble(item['preEarningsIv']),
        postIv: _toDouble(item['post_earnings_iv']) ??
            _toDouble(item['postEarningsIv']),
        impliedMovePct: _toDouble(item['implied_move_pct']) ??
            _toDouble(item['impliedMovePct']),
      ));
    }

    parsedEvents.sort((a, b) => b.reportDay.compareTo(a.reportDay));

    final records = <EarningsQuarterRecord>[];
    for (final ev in parsedEvents) {
      if (records.length >= 12) break;

      double? surprisePct;
      var beatMiss = EarningsBeatMiss.inline;
      if (ev.epsActual != null && ev.epsEstimate != null) {
        if (ev.epsEstimate!.abs() > 0.001) {
          surprisePct =
              ((ev.epsActual! - ev.epsEstimate!) / ev.epsEstimate!.abs()) *
                  100.0;
        }
        if (ev.epsActual! > ev.epsEstimate! + 0.005) {
          beatMiss = EarningsBeatMiss.beat;
        } else if (ev.epsActual! < ev.epsEstimate! - 0.005) {
          beatMiss = EarningsBeatMiss.miss;
        }
      }

      final move = _matchReactionMove(
        bars: bars,
        reportDay: ev.reportDay,
        timing: ev.timing,
      );

      double? ivCrushPct;
      if (ev.preIv != null &&
          ev.postIv != null &&
          ev.preIv! > 0 &&
          ev.postIv! >= 0) {
        ivCrushPct = ((ev.preIv! - ev.postIv!) / ev.preIv!) * 100.0;
      }

      final effectiveImplied = ev.impliedMovePct ?? referenceImpliedMovePct;
      final actualAbs = move?.closeToClosePct.abs() ?? 0.0;
      final isOverpriced = move != null &&
          effectiveImplied != null &&
          effectiveImplied > actualAbs;

      records.add(EarningsQuarterRecord(
        quarterLabel: _formatQuarterLabel(ev.reportDate),
        reportDate: ev.reportDate,
        timing: ev.timing,
        epsEstimate: ev.epsEstimate,
        epsActual: ev.epsActual,
        epsSurprisePct: surprisePct != null
            ? double.parse(surprisePct.toStringAsFixed(1))
            : null,
        preEarningsIv: ev.preIv,
        postEarningsIv: ev.postIv,
        ivCrushPct: ivCrushPct != null
            ? double.parse(ivCrushPct.toStringAsFixed(1))
            : null,
        impliedMovePct: effectiveImplied != null
            ? double.parse(effectiveImplied.toStringAsFixed(2))
            : null,
        actualMovePct:
            move != null ? double.parse(actualAbs.toStringAsFixed(2)) : 0.0,
        moveDirection: move != null
            ? double.parse(move.closeToClosePct.toStringAsFixed(2))
            : 0.0,
        closeToCloseMovePct: move != null
            ? double.parse(move.closeToClosePct.toStringAsFixed(2))
            : null,
        openToCloseMovePct: move?.openToClosePct != null
            ? double.parse(move!.openToClosePct!.toStringAsFixed(2))
            : null,
        impliedOverpriced: isOverpriced,
        hasRealizedBarData: move != null,
        beatMiss: beatMiss,
      ));
    }

    return records;
  }

  static _MatchedReactionMove? _matchReactionMove({
    required List<_DailyBar> bars,
    required DateTime reportDay,
    required String? timing,
  }) {
    if (bars.length < 2) return null;

    final isBeforeOpen = timing == 'am' || timing == 'bmo';
    int? preIdx;
    int? reactIdx;

    if (isBeforeOpen) {
      // BMO report: reaction occurs on the first trading day >= reportDay.
      for (int i = 0; i < bars.length; i++) {
        if (!bars[i].date.isBefore(reportDay)) {
          reactIdx = i;
          preIdx = i - 1;
          break;
        }
      }
    } else {
      // AMC (or unspecified) report: pre-earnings close is last bar <= reportDay,
      // reaction occurs on the next trading day.
      for (int i = bars.length - 1; i >= 0; i--) {
        if (!bars[i].date.isAfter(reportDay)) {
          preIdx = i;
          reactIdx = i + 1;
          break;
        }
      }
    }

    if (preIdx == null ||
        reactIdx == null ||
        preIdx < 0 ||
        reactIdx >= bars.length) {
      return null;
    }

    final preBar = bars[preIdx];
    final reactBar = bars[reactIdx];

    // Guard against sparse/stale bar series (>10 calendar days gap).
    if (reactBar.date.difference(preBar.date).inDays > 10 ||
        (reactBar.date.difference(reportDay).inDays).abs() > 7) {
      return null;
    }

    final closeToClose =
        ((reactBar.close - preBar.close) / preBar.close) * 100.0;
    final openToClose = reactBar.open != null
        ? ((reactBar.close - reactBar.open!) / reactBar.open!) * 100.0
        : null;

    return _MatchedReactionMove(
      closeToClosePct: closeToClose,
      openToClosePct: openToClose,
    );
  }

  static EarningsIvCrushSummary _computeSummary(
    List<EarningsQuarterRecord> quarters,
    double currentIv,
  ) {
    final realizedQuarters =
        quarters.where((q) => q.hasRealizedBarData).toList();
    final ivQuarters = quarters.where((q) => q.ivCrushPct != null).toList();

    if (realizedQuarters.isEmpty) {
      return EarningsIvCrushSummary(
        quartersAnalyzed: quarters.length,
        quartersWithRealizedMoves: 0,
        averageImpliedMovePct: 0.0,
        averageActualMovePct: 0.0,
        impliedVsActualSpread: 0.0,
        overpricingRatePct: 0.0,
        averageIvCrushPct: 0.0,
        hasIvCrushData: false,
        crushProbabilityScore: 0.0,
        riskTier: EarningsIvCrushRiskTier.low,
        maxHistoricalMovePct: 0.0,
        minHistoricalMovePct: 0.0,
        upMovesCount: 0,
        downMovesCount: 0,
      );
    }

    double totalImplied = 0.0;
    int impliedCount = 0;
    double totalActual = 0.0;
    int overpricedCount = 0;
    int upCount = 0;
    int downCount = 0;
    double maxMove = 0.0;
    double minMove = double.infinity;

    for (final q in realizedQuarters) {
      if (q.impliedMovePct != null) {
        totalImplied += q.impliedMovePct!;
        impliedCount++;
      }
      totalActual += q.actualMovePct;
      if (q.impliedOverpriced) overpricedCount++;
      if (q.moveDirection >= 0) {
        upCount++;
      } else {
        downCount++;
      }
      if (q.actualMovePct > maxMove) maxMove = q.actualMovePct;
      if (q.actualMovePct < minMove) minMove = q.actualMovePct;
    }

    final n = realizedQuarters.length;
    final avgActual = totalActual / n;
    final avgImplied = impliedCount > 0 ? totalImplied / impliedCount : 0.0;
    final spread = impliedCount > 0 ? avgImplied - avgActual : 0.0;
    final overpricingRate =
        impliedCount > 0 ? (overpricedCount / impliedCount) * 100.0 : 0.0;

    final hasIv = ivQuarters.isNotEmpty;
    final avgCrush = hasIv
        ? ivQuarters.map((q) => q.ivCrushPct!).reduce((a, b) => a + b) /
            ivQuarters.length
        : 0.0;

    // Score uses verified crush rate and current IV when historical IV is absent.
    final crushPoints = hasIv ? (avgCrush / 55.0 * 40.0).clamp(0.0, 40.0) : 0.0;
    final overpricingPoints =
        (overpricingRate / 100.0 * (hasIv ? 35.0 : 65.0)).clamp(0.0, 65.0);
    final ivPoints =
        (currentIv / 0.80 * (hasIv ? 25.0 : 35.0)).clamp(0.0, 35.0);
    final score = double.parse((crushPoints + overpricingPoints + ivPoints)
        .clamp(0.0, 98.0)
        .toStringAsFixed(1));

    final riskTier = score >= 75.0
        ? EarningsIvCrushRiskTier.extreme
        : score >= 55.0
            ? EarningsIvCrushRiskTier.high
            : score >= 35.0
                ? EarningsIvCrushRiskTier.moderate
                : EarningsIvCrushRiskTier.low;

    return EarningsIvCrushSummary(
      quartersAnalyzed: quarters.length,
      quartersWithRealizedMoves: n,
      averageImpliedMovePct: double.parse(avgImplied.toStringAsFixed(2)),
      averageActualMovePct: double.parse(avgActual.toStringAsFixed(2)),
      impliedVsActualSpread: double.parse(spread.toStringAsFixed(2)),
      overpricingRatePct: double.parse(overpricingRate.toStringAsFixed(1)),
      averageIvCrushPct: double.parse(avgCrush.toStringAsFixed(1)),
      hasIvCrushData: hasIv,
      crushProbabilityScore: score,
      riskTier: riskTier,
      maxHistoricalMovePct: double.parse(maxMove.toStringAsFixed(2)),
      minHistoricalMovePct:
          minMove.isFinite ? double.parse(minMove.toStringAsFixed(2)) : 0.0,
      upMovesCount: upCount,
      downMovesCount: downCount,
    );
  }

  static _StraddleQuoteResult _extractStraddleQuotes({
    required double spotPrice,
    required double currentIv,
    List<OptionInstrument>? optionInstruments,
    List<Map<String, dynamic>>? optionsChains,
    DateTime? nextEarningsDate,
    int? daysToEarnings,
  }) {
    if (spotPrice <= 0) {
      return const _StraddleQuoteResult(
        atmStrike: 0.0,
        callPrice: 0.0,
        putPrice: 0.0,
        straddleCost: 0.0,
        straddleCostPct: 0.0,
        impliedMoveDollars: 0.0,
        impliedMovePct: 0.0,
        isEstimatedFromIv: true,
      );
    }

    double atmStrike = spotPrice;
    double callPrice = 0.0;
    double putPrice = 0.0;
    bool foundChain = false;

    // 1. Prefer live OptionInstrument list when provided (e.g., OptionChainWidget).
    if (optionInstruments != null && optionInstruments.isNotEmpty) {
      final result = _matchOptionInstrumentsStraddle(
        spotPrice: spotPrice,
        instruments: optionInstruments,
        nextEarningsDate: nextEarningsDate,
      );
      if (result != null) {
        atmStrike = result.$1;
        callPrice = result.$2;
        putPrice = result.$3;
        foundChain = true;
      }
    }

    // 2. Otherwise inspect JSON option chain payloads if provided.
    if (!foundChain && optionsChains != null && optionsChains.isNotEmpty) {
      for (final chain in optionsChains) {
        final optionsList = chain['options'] as List?;
        if (optionsList == null || optionsList.isEmpty) continue;
        for (final optGroup in optionsList) {
          if (optGroup is! Map<String, dynamic>) continue;
          final calls = optGroup['calls'] as List? ?? [];
          final puts = optGroup['puts'] as List? ?? [];

          double minDistance = double.infinity;
          double bestStrike = spotPrice;
          Map<String, dynamic>? bestCall;
          Map<String, dynamic>? bestPut;

          for (final c in calls) {
            if (c is! Map<String, dynamic>) continue;
            final strike = (c['strike'] as num?)?.toDouble();
            if (strike == null) continue;
            final dist = (strike - spotPrice).abs();
            if (dist < minDistance) {
              minDistance = dist;
              bestStrike = strike;
              bestCall = c;
            }
          }

          for (final p in puts) {
            if (p is! Map<String, dynamic>) continue;
            final strike = (p['strike'] as num?)?.toDouble();
            if (strike == bestStrike) {
              bestPut = p;
              break;
            }
          }

          if (bestCall != null && bestPut != null) {
            final cPx = _extractPriceFromJson(bestCall);
            final pPx = _extractPriceFromJson(bestPut);
            if (cPx > 0 && pPx > 0) {
              atmStrike = bestStrike;
              callPrice = cPx;
              putPrice = pPx;
              foundChain = true;
              break;
            }
          }
        }
        if (foundChain) break;
      }
    }

    // 3. Fallback to Brenner-Subrahmanyam estimate only when no live chain exists.
    final bool isEstimated = !foundChain;
    if (isEstimated) {
      final interval = spotPrice > 200
          ? 5.0
          : spotPrice > 50
              ? 2.5
              : 1.0;
      atmStrike = (spotPrice / interval).round() * interval;
      final t = max(
          0.015, (daysToEarnings != null ? (daysToEarnings + 2) : 7) / 365.0);
      final estimatedStraddle = 0.8 * spotPrice * currentIv * sqrt(t);
      callPrice = double.parse((estimatedStraddle / 2.0).toStringAsFixed(2));
      putPrice = double.parse((estimatedStraddle / 2.0).toStringAsFixed(2));
    }

    final straddleCost =
        double.parse((callPrice + putPrice).toStringAsFixed(2));
    final straddleCostPct =
        double.parse(((straddleCost / spotPrice) * 100.0).toStringAsFixed(2));
    final impliedMoveDollars = double.parse(
        (straddleImpliedMoveFactor * straddleCost).toStringAsFixed(2));
    final impliedMovePct = double.parse(
        ((impliedMoveDollars / spotPrice) * 100.0).toStringAsFixed(2));

    return _StraddleQuoteResult(
      atmStrike: atmStrike,
      callPrice: callPrice,
      putPrice: putPrice,
      straddleCost: straddleCost,
      straddleCostPct: straddleCostPct,
      impliedMoveDollars: impliedMoveDollars,
      impliedMovePct: impliedMovePct,
      isEstimatedFromIv: isEstimated,
    );
  }

  static (double, double, double)? _matchOptionInstrumentsStraddle({
    required double spotPrice,
    required List<OptionInstrument> instruments,
    DateTime? nextEarningsDate,
  }) {
    final targetDate = nextEarningsDate != null
        ? _dateOnly(nextEarningsDate)
        : _dateOnly(DateTime.now());

    // Group instruments by expiration date, preferring earliest expiration >= targetDate.
    final byExp = <DateTime, List<OptionInstrument>>{};
    for (final opt in instruments) {
      if (opt.expirationDate == null || opt.strikePrice == null) continue;
      final exp = _dateOnly(opt.expirationDate!);
      byExp.putIfAbsent(exp, () => []).add(opt);
    }
    if (byExp.isEmpty) return null;

    final sortedExps = byExp.keys.toList()..sort();
    final chosenExp = sortedExps.firstWhere(
      (d) => !d.isBefore(targetDate),
      orElse: () => sortedExps.first,
    );
    final expOptions = byExp[chosenExp]!;

    final callsByStrike = <double, OptionInstrument>{};
    final putsByStrike = <double, OptionInstrument>{};
    for (final opt in expOptions) {
      final strike = opt.strikePrice!;
      final type = opt.type.toLowerCase();
      if (type == 'call') {
        callsByStrike[strike] = opt;
      } else if (type == 'put') {
        putsByStrike[strike] = opt;
      }
    }

    double? bestStrike;
    double bestDist = double.infinity;
    for (final strike in callsByStrike.keys) {
      if (!putsByStrike.containsKey(strike)) continue;
      final dist = (strike - spotPrice).abs();
      if (dist < bestDist) {
        bestDist = dist;
        bestStrike = strike;
      }
    }
    if (bestStrike == null) return null;

    final callPx = _extractOptionInstrumentPrice(callsByStrike[bestStrike]!);
    final putPx = _extractOptionInstrumentPrice(putsByStrike[bestStrike]!);
    if (callPx <= 0 || putPx <= 0) return null;
    return (bestStrike, callPx, putPx);
  }

  static double _extractOptionInstrumentPrice(OptionInstrument opt) {
    final m = opt.optionMarketData;
    if (m == null) return 0.0;
    if (m.adjustedMarkPrice != null && m.adjustedMarkPrice! > 0) {
      return m.adjustedMarkPrice!;
    }
    if (m.markPrice != null && m.markPrice! > 0) {
      return m.markPrice!;
    }
    if (m.askPrice != null &&
        m.bidPrice != null &&
        m.askPrice! > 0 &&
        m.bidPrice! > 0) {
      return (m.askPrice! + m.bidPrice!) / 2.0;
    }
    return m.lastTradePrice ?? m.askPrice ?? m.bidPrice ?? 0.0;
  }

  static StraddlePricingEstimate _finalizeStraddleEstimate({
    required _StraddleQuoteResult quote,
    required double spotPrice,
    required double? expectedPostIv,
    required EarningsIvCrushSummary summary,
    required List<EarningsQuarterRecord> quarters,
  }) {
    final realized = quarters.where((q) => q.hasRealizedBarData).toList();
    final upperBreakeven =
        double.parse((quote.atmStrike + quote.straddleCost).toStringAsFixed(2));
    final lowerBreakeven =
        double.parse((quote.atmStrike - quote.straddleCost).toStringAsFixed(2));
    final expectedUpper =
        double.parse((spotPrice + quote.impliedMoveDollars).toStringAsFixed(2));
    final expectedLower = double.parse(
        max(0.0, spotPrice - quote.impliedMoveDollars).toStringAsFixed(2));

    if (realized.isEmpty) {
      return StraddlePricingEstimate(
        spotPrice: spotPrice,
        atmStrike: quote.atmStrike,
        callPrice: quote.callPrice,
        putPrice: quote.putPrice,
        straddleCost: quote.straddleCost,
        straddleCostPct: quote.straddleCostPct,
        impliedMoveDollars: quote.impliedMoveDollars,
        impliedMovePct: quote.impliedMovePct,
        expectedLowerPrice: expectedLower,
        expectedUpperPrice: expectedUpper,
        upperBreakeven: upperBreakeven,
        lowerBreakeven: lowerBreakeven,
        expectedPostEarningsIv: expectedPostIv != null
            ? double.parse(expectedPostIv.toStringAsFixed(3))
            : null,
        longStraddleEv: 0.0,
        shortStraddleEv: 0.0,
        sellerWinProbability: 0.0,
        buyerWinProbability: 0.0,
        sampleSize: 0,
        isEstimatedFromIv: quote.isEstimatedFromIv,
        recommendedStrategy: StraddleStrategyRecommendation.neutralWait,
        recommendationReason:
            'Historical daily price bars are unavailable to compute realized move EV. '
            'Implied move is ±${quote.impliedMovePct}% (0.84 × ATM straddle). Past behavior does not guarantee future results.',
      );
    }

    double totalLongReturn = 0.0;
    int buyerWins = 0;
    for (final q in realized) {
      final dollarMove = spotPrice * (q.actualMovePct / 100.0);
      totalLongReturn += dollarMove - quote.straddleCost;
      if (dollarMove > quote.straddleCost) {
        buyerWins++;
      }
    }

    final n = realized.length;
    final longEv = double.parse((totalLongReturn / n).toStringAsFixed(2));
    final shortEv = double.parse((-longEv).toStringAsFixed(2));
    final buyerWinProb =
        double.parse(((buyerWins / n) * 100.0).toStringAsFixed(1));
    final sellerWinProb =
        double.parse((100.0 - buyerWinProb).toStringAsFixed(1));

    StraddleStrategyRecommendation recommendation;
    String reason;
    if (sellerWinProb >= 60.0 || shortEv > 0.5) {
      recommendation = StraddleStrategyRecommendation.sellStraddleOrSpread;
      reason =
          'Implied move (±${quote.impliedMovePct}%) exceeds historical avg 1-day move (±${summary.averageActualMovePct}% across $n quarters). '
          'Actual move stayed inside implied in ${summary.overpricingRatePct}% of quarters (short straddle EV: +\$$shortEv/sh).';
    } else if (buyerWinProb >= 55.0 || longEv > 0.5) {
      recommendation = StraddleStrategyRecommendation.buyStraddleOrStrangle;
      reason =
          'Historical avg 1-day move (±${summary.averageActualMovePct}% across $n quarters) outstrips current implied move (±${quote.impliedMovePct}%). '
          'Long straddle EV: +\$$longEv/sh.';
    } else {
      recommendation = StraddleStrategyRecommendation.neutralWait;
      reason =
          'Current implied move (±${quote.impliedMovePct}%) aligns closely with historical avg 1-day move (±${summary.averageActualMovePct}% across $n quarters).';
    }

    return StraddlePricingEstimate(
      spotPrice: spotPrice,
      atmStrike: quote.atmStrike,
      callPrice: quote.callPrice,
      putPrice: quote.putPrice,
      straddleCost: quote.straddleCost,
      straddleCostPct: quote.straddleCostPct,
      impliedMoveDollars: quote.impliedMoveDollars,
      impliedMovePct: quote.impliedMovePct,
      expectedLowerPrice: expectedLower,
      expectedUpperPrice: expectedUpper,
      upperBreakeven: upperBreakeven,
      lowerBreakeven: lowerBreakeven,
      expectedPostEarningsIv: expectedPostIv != null
          ? double.parse(expectedPostIv.toStringAsFixed(3))
          : null,
      longStraddleEv: longEv,
      shortStraddleEv: shortEv,
      sellerWinProbability: sellerWinProb,
      buyerWinProbability: buyerWinProb,
      sampleSize: n,
      isEstimatedFromIv: quote.isEstimatedFromIv,
      recommendedStrategy: recommendation,
      recommendationReason: reason,
    );
  }

  static double _extractPriceFromJson(Map<String, dynamic> opt) {
    final mark = (opt['adjusted_mark_price'] as num?)?.toDouble() ??
        (opt['mark_price'] as num?)?.toDouble();
    if (mark != null && mark > 0) return mark;
    final ask = (opt['ask_price'] as num?)?.toDouble();
    final bid = (opt['bid_price'] as num?)?.toDouble();
    if (ask != null && bid != null && ask > 0 && bid > 0) {
      return (ask + bid) / 2.0;
    }
    return ask ?? bid ?? 0.0;
  }

  static double _estimateCurrentIv(
    List<OptionInstrument>? optionInstruments,
    List<Map<String, dynamic>>? optionsChains,
  ) {
    if (optionInstruments != null) {
      for (final opt in optionInstruments) {
        final iv = opt.optionMarketData?.impliedVolatility;
        if (iv != null && iv > 0.05 && iv < 4.0) return iv;
      }
    }
    if (optionsChains != null) {
      for (final chain in optionsChains) {
        final optionsList = chain['options'] as List?;
        if (optionsList == null) continue;
        for (final optGroup in optionsList) {
          if (optGroup is! Map<String, dynamic>) continue;
          for (final c in (optGroup['calls'] as List? ?? const [])) {
            if (c is! Map<String, dynamic>) continue;
            final iv = (c['implied_volatility'] as num?)?.toDouble() ??
                (c['impliedVolatility'] as num?)?.toDouble();
            if (iv != null && iv > 0.05 && iv < 4.0) return iv;
          }
        }
      }
    }
    return 0.58;
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  static String _formatQuarterLabel(DateTime date) {
    final q = date.month <= 3
        ? 'Q1'
        : date.month <= 6
            ? 'Q2'
            : date.month <= 9
                ? 'Q3'
                : 'Q4';
    return '$q ${date.year}';
  }
}

class _DailyBar {
  final DateTime date;
  final double? open;
  final double close;

  const _DailyBar({required this.date, this.open, required this.close});
}

class _ParsedEarningsEvent {
  final DateTime reportDate;
  final DateTime reportDay;
  final String? timing;
  final double? epsActual;
  final double? epsEstimate;
  final double? preIv;
  final double? postIv;
  final double? impliedMovePct;

  const _ParsedEarningsEvent({
    required this.reportDate,
    required this.reportDay,
    this.timing,
    this.epsActual,
    this.epsEstimate,
    this.preIv,
    this.postIv,
    this.impliedMovePct,
  });
}

class _MatchedReactionMove {
  final double closeToClosePct;
  final double? openToClosePct;

  const _MatchedReactionMove({
    required this.closeToClosePct,
    this.openToClosePct,
  });
}

class _StraddleQuoteResult {
  final double atmStrike;
  final double callPrice;
  final double putPrice;
  final double straddleCost;
  final double straddleCostPct;
  final double impliedMoveDollars;
  final double impliedMovePct;
  final bool isEstimatedFromIv;

  const _StraddleQuoteResult({
    required this.atmStrike,
    required this.callPrice,
    required this.putPrice,
    required this.straddleCost,
    required this.straddleCostPct,
    required this.impliedMoveDollars,
    required this.impliedMovePct,
    required this.isEstimatedFromIv,
  });
}
