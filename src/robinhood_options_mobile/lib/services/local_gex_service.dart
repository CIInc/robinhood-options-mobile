import 'dart:math' as math;

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/gamma_exposure_model.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_store.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_instrument_store.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';

/// Computes Gamma Exposure (GEX) strictly on-device using the user's connected
/// brokerage option chain (`IBrokerageService`), providing a zero-Yahoo-429
/// fallback when Cloud Function market-data caches miss or rate-limit.
///
/// Brokerage credentials and account identifiers never leave the device.
class LocalGexService {
  const LocalGexService._();

  static const int defaultMaxExpirations = 2;
  static String? lastFailureReason;

  /// Fetches live spot price and near-term option contracts from [service],
  /// returning a computed [GammaExposureData] snapshot or `null` if the symbol
  /// lacks tradable options / usable gamma & open interest.
  static Future<GammaExposureData?> fetchFromBrokerage({
    required IBrokerageService service,
    required BrokerageUser user,
    required String symbol,
    int maxExpirations = defaultMaxExpirations,
  }) async {
    final upper = symbol.trim().toUpperCase();
    lastFailureReason = null;
    if (upper.isEmpty) {
      lastFailureReason = 'empty symbol';
      return null;
    }

    final instrument =
        await service.getInstrumentBySymbol(user, InstrumentStore(), upper);
    if (instrument == null) {
      lastFailureReason = 'instrument null';
      return null;
    }

    final quote = await service.getQuote(user, QuoteStore(), upper);
    final spot = (quote.lastExtendedHoursTradePrice != null &&
            quote.lastExtendedHoursTradePrice! > 0)
        ? quote.lastExtendedHoursTradePrice!
        : ((quote.lastTradePrice != null && quote.lastTradePrice! > 0)
            ? quote.lastTradePrice!
            : (quote.previousClose ?? 0.0));
    if (!spot.isFinite || spot <= 0) {
      lastFailureReason = 'bad spot ($spot)';
      return null;
    }

    final chain = await service.getOptionChains(user, instrument.id);
    if (chain.id.isEmpty) {
      lastFailureReason = 'empty chain.id';
      return null;
    }
    final effectiveInstrument = (instrument.tradeableChainId != null &&
            instrument.tradeableChainId!.isNotEmpty)
        ? instrument
        : Instrument.fromJson({
            ...instrument.toJson(),
            'tradable_chain_id': chain.id,
          });
    final now = DateTime.now().toUtc();
    final today = DateTime.utc(now.year, now.month, now.day);
    final upcomingDates =
        chain.expirationDates.where((d) => !d.isBefore(today)).toList()..sort();
    if (upcomingDates.isEmpty) return null;

    final dateFmt = DateFormat('yyyy-MM-dd');
    final candidateDates = upcomingDates.take(6).toList();

    final contracts = <OptionInstrument>[];
    final optionStore = OptionInstrumentStore();
    var targetDates = <DateTime>[];
    var usableDateCount = 0;
    for (final date in candidateDates) {
      final dateStr = dateFmt.format(date);
      List<OptionInstrument> latestBatch = const [];
      try {
        final stream = service
            .streamOptionInstruments(
              user,
              optionStore,
              effectiveInstrument,
              dateStr,
              null,
              includeMarketData: true,
            )
            .timeout(const Duration(seconds: 12));
        await for (final batch in stream) {
          latestBatch = batch;
          if (batch.length >= 200) break;
        }
      } catch (e) {
        debugPrint('LocalGexService $upper $dateStr partial/error: $e');
      }
      targetDates.add(date);
      contracts.addAll(latestBatch);
      // Check if this expiration contributed usable gamma/OI; keep scanning
      // up to 6 upcoming expirations until we have at least maxExpirations
      // usable dates (handles newly-listed / holiday-empty front expirations).
      if (computeFromContracts(
            symbol: upper,
            spotPrice: spot,
            contracts: latestBatch,
          ) !=
          null) {
        usableDateCount++;
        if (usableDateCount >= maxExpirations) break;
      }
    }

    final result = computeFromContracts(
      symbol: upper,
      spotPrice: spot,
      contracts: contracts,
    );
    if (result == null) {
      final withMd = contracts.where((c) => c.optionMarketData != null).length;
      lastFailureReason =
          'no usable OI/gamma (contracts=${contracts.length}, withMd=$withMd, dates=${targetDates.length})';
    }
    debugPrint(
      'LocalGexService $upper: spot=$spot, dates=$targetDates, '
      'contracts=${contracts.length}, computed=${result != null}',
    );
    return result;
  }

  /// Sends sanitized strike-level GEX numbers (zero user/account fields) to
  /// `contributeGammaExposureCache` so other users benefit from fresh data.
  static Future<void> contributeToCache(GammaExposureData data) async {
    if (FirebaseAuth.instance.currentUser == null || data.gexByStrike.isEmpty) {
      return;
    }
    try {
      final callable = FirebaseFunctions.instance
          .httpsCallable('contributeGammaExposureCache');
      await callable.call<Map<String, dynamic>>({
        'symbol': data.symbol,
        'spotPrice': data.spotPrice,
        'gexByStrike': data.gexByStrike
            .take(500)
            .map((s) => {
                  'strike': s.strike,
                  'callGamma': s.callGamma,
                  'putGamma': s.putGamma,
                  'callOI': s.callOI,
                  'putOI': s.putOI,
                })
            .toList(),
      });
    } catch (e) {
      debugPrint('contributeGammaExposureCache skipped for ${data.symbol}: $e');
    }
  }

  /// Pure deterministic strike-by-strike GEX calculation from option contracts
  /// carrying live [OptionInstrument.optionMarketData].
  static GammaExposureData? computeFromContracts({
    required String symbol,
    required double spotPrice,
    required List<OptionInstrument> contracts,
    int? updatedAtMs,
  }) {
    if (!spotPrice.isFinite || spotPrice <= 0 || contracts.isEmpty) {
      return null;
    }

    final dollarGammaScale = 100.0 * spotPrice * spotPrice * 0.01;
    final buckets = <double, _StrikeAccumulator>{};
    var usableContracts = 0;

    for (final contract in contracts) {
      final strike = contract.strikePrice;
      final md = contract.optionMarketData;
      if (strike == null || !strike.isFinite || strike <= 0 || md == null) {
        continue;
      }

      var gamma = md.gamma ?? 0.0;
      final oi = md.openInterest.toDouble();
      if (!oi.isFinite || oi <= 0) {
        continue;
      }
      // Fallback to Black-Scholes gamma when brokerage omits/zeroes gamma
      // (common on deep ITM/OTM strikes or weekend snapshots).
      if (!gamma.isFinite || gamma <= 0) {
        final iv = (md.impliedVolatility != null &&
                md.impliedVolatility!.isFinite &&
                md.impliedVolatility! > 0)
            ? md.impliedVolatility!
            : 0.30;
        final exp = contract.expirationDate;
        final days = exp != null
            ? math.max(
                1.0,
                exp.difference(DateTime.now().toUtc()).inHours / 24.0,
              )
            : 7.0;
        gamma = _blackScholesGamma(
          spot: spotPrice,
          strike: strike,
          yearsToExp: days / 365.0,
          riskFreeRate: 0.05,
          sigma: iv,
        );
      }
      if (!gamma.isFinite || gamma <= 0) {
        continue;
      }

      usableContracts++;
      final acc = buckets.putIfAbsent(strike, _StrikeAccumulator.new);
      final gex = gamma * oi * dollarGammaScale;
      if (contract.type.toLowerCase() == 'call') {
        acc.callGamma += gamma;
        acc.callOI += oi;
        acc.callGEX += gex;
      } else if (contract.type.toLowerCase() == 'put') {
        acc.putGamma += gamma;
        acc.putOI += oi;
        acc.putGEX -= gex;
      }
    }

    if (usableContracts == 0 || buckets.isEmpty) {
      return null;
    }

    final sortedStrikes = buckets.keys.toList()..sort();
    final levels = <GexStrikeLevel>[];

    var totalCallGex = 0.0;
    var totalPutGex = 0.0;
    double? callWall;
    var maxCallGex = 0.0;
    double? putWall;
    var maxPutMag = 0.0;
    double? maxGammaStrike;
    var maxAbsGex = 0.0;

    for (final strike in sortedStrikes) {
      final acc = buckets[strike]!;
      final netGex = acc.callGEX + acc.putGEX;
      totalCallGex += acc.callGEX;
      totalPutGex += acc.putGEX;

      if (acc.callGEX > maxCallGex) {
        maxCallGex = acc.callGEX;
        callWall = strike;
      }
      if (acc.putGEX.abs() > maxPutMag) {
        maxPutMag = acc.putGEX.abs();
        putWall = strike;
      }
      if (netGex.abs() > maxAbsGex) {
        maxAbsGex = netGex.abs();
        maxGammaStrike = strike;
      }

      levels.add(
        GexStrikeLevel(
          strike: strike,
          callGamma: acc.callGamma,
          putGamma: acc.putGamma,
          callOI: acc.callOI,
          putOI: acc.putOI,
          callGEX: acc.callGEX,
          putGEX: acc.putGEX,
          netGEX: netGex,
        ),
      );
    }

    final totalNetGex = totalCallGex + totalPutGex;
    final grossGex = totalCallGex.abs() + totalPutGex.abs();
    final gexRatio =
        grossGex > 0 ? (totalCallGex.abs() / grossGex).clamp(0.0, 1.0) : 0.5;

    final gammaFlip = _findGammaFlip(levels);
    final positioning = grossGex == 0
        ? DealerPositioning.neutral
        : (totalNetGex > grossGex * 0.05
            ? DealerPositioning.longGamma
            : (totalNetGex < -grossGex * 0.05
                ? DealerPositioning.shortGamma
                : DealerPositioning.neutral));

    final signalStrength = grossGex > 0
        ? ((totalNetGex.abs() / grossGex) * 100.0).round().clamp(0, 100)
        : 0;

    return GammaExposureData(
      symbol: symbol.trim().toUpperCase(),
      spotPrice: spotPrice,
      totalCallGEX: totalCallGex,
      totalPutGEX: totalPutGex,
      totalNetGEX: totalNetGex,
      gammaFlip: gammaFlip,
      maxGammaStrike: maxGammaStrike,
      gexByStrike: levels,
      dealerPositioning: positioning,
      signalStrength: signalStrength,
      updatedAt: updatedAtMs ?? DateTime.now().millisecondsSinceEpoch,
      expirationFilter: 'brokerage_local',
      callWall: callWall,
      putWall: putWall,
      gexRatio: gexRatio,
    );
  }

  static double _blackScholesGamma({
    required double spot,
    required double strike,
    required double yearsToExp,
    required double riskFreeRate,
    required double sigma,
  }) {
    if (spot <= 0 || strike <= 0 || yearsToExp <= 0 || sigma <= 0) return 0.0;
    final sqrtT = math.sqrt(yearsToExp);
    final denom = sigma * sqrtT;
    if (denom <= 0) return 0.0;
    final d1 = (math.log(spot / strike) +
            (riskFreeRate + 0.5 * sigma * sigma) * yearsToExp) /
        denom;
    final pdf = math.exp(-0.5 * d1 * d1) / math.sqrt(2.0 * math.pi);
    final gamma = pdf / (spot * denom);
    return gamma.isFinite ? gamma : 0.0;
  }

  static double? _findGammaFlip(List<GexStrikeLevel> levels) {
    if (levels.isEmpty) return null;
    double cumulative = 0.0;
    double? prevCum;
    double? prevStrike;
    for (final level in levels) {
      cumulative += level.netGEX;
      if (prevCum != null && prevStrike != null) {
        if ((prevCum < 0 && cumulative >= 0) ||
            (prevCum > 0 && cumulative <= 0)) {
          final span = (cumulative - prevCum).abs();
          if (span > 0) {
            final t = prevCum.abs() / span;
            return prevStrike + t * (level.strike - prevStrike);
          }
          return level.strike;
        }
      }
      prevCum = cumulative;
      prevStrike = level.strike;
    }
    return levels
        .reduce((a, b) => (a.netGEX.abs() < b.netGEX.abs()) ? a : b)
        .strike;
  }
}

class _StrikeAccumulator {
  double callGamma = 0.0;
  double putGamma = 0.0;
  double callOI = 0.0;
  double putOI = 0.0;
  double callGEX = 0.0;
  double putGEX = 0.0;
}
