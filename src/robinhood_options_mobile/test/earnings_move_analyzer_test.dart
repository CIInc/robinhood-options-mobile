import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/instrument_historical.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_marketdata.dart';
import 'package:robinhood_options_mobile/services/earnings_move_analyzer.dart';

OptionInstrument _makeOption({
  required String id,
  required String type,
  required double strike,
  required DateTime expiration,
  required double mark,
  double iv = 0.45,
}) {
  final opt = OptionInstrument.fromJson({
    'chain_id': 'c1',
    'chain_symbol': 'AAPL',
    'expiration_date': expiration.toIso8601String().split('T').first,
    'id': id,
    'min_ticks': {'above_tick': 0.05, 'below_tick': 0.01, 'cutoff_price': 3.0},
    'rhs_tradability': 'tradable',
    'state': 'active',
    'strike_price': strike.toString(),
    'tradability': 'tradable',
    'type': type,
    'url': 'https://api.robinhood.com/options/instruments/$id/',
    'long_strategy_code': '${id}_L1',
    'short_strategy_code': '${id}_S1',
  });
  opt.optionMarketData = OptionMarketData.fromJson({
    'instrument': 'https://api.robinhood.com/options/instruments/$id/',
    'instrument_id': id,
    'symbol': 'AAPL',
    'occ_symbol': 'AAPL_TEST_$id',
    'adjusted_mark_price': mark.toString(),
    'ask_price': (mark + 0.05).toString(),
    'ask_size': 1,
    'bid_price': (mark - 0.05).toString(),
    'bid_size': 1,
    'mark_price': mark.toString(),
    'open_interest': 100,
    'volume': 10,
    'implied_volatility': iv.toString(),
  });
  return opt;
}

void main() {
  group('EarningsMoveAnalyzer', () {
    test('computes 0.84x ATM straddle implied move and expected range', () {
      final now = DateTime(2026, 10, 1);
      final nextEarnings = DateTime(2026, 10, 20);
      final exp = DateTime(2026, 10, 23);

      final options = [
        _makeOption(
            id: 'c195', type: 'call', strike: 195, expiration: exp, mark: 9.0),
        _makeOption(
            id: 'p195', type: 'put', strike: 195, expiration: exp, mark: 3.5),
        _makeOption(
            id: 'c200', type: 'call', strike: 200, expiration: exp, mark: 5.5),
        _makeOption(
            id: 'p200', type: 'put', strike: 200, expiration: exp, mark: 4.5),
      ];

      final analysis = EarningsMoveAnalyzer.analyze(
        symbol: 'AAPL',
        spotPrice: 200.0,
        nextEarningsDate: nextEarnings,
        optionInstruments: options,
        simulatedNow: now,
      );

      final straddle = analysis.straddleEstimate!;
      expect(straddle.isEstimatedFromIv, isFalse);
      expect(straddle.atmStrike, 200.0);
      expect(straddle.straddleCost, 10.0);
      // 0.84 * 10.0 = 8.40 -> 4.20% of 200.0
      expect(straddle.impliedMoveDollars, 8.40);
      expect(straddle.impliedMovePct, 4.20);
      expect(straddle.expectedLowerPrice, 191.60);
      expect(straddle.expectedUpperPrice, 208.40);
      expect(analysis.daysToEarnings, 19);
    });

    test('correlates BMO (am) and AMC (pm) earnings with daily bars accurately',
        () {
      final now = DateTime(2026, 10, 1);
      final bars = [
        // Quarter 1 (AMC on 2026-07-30): pre close = 100, next day (07-31) open = 103, close = 105 -> +5.0% C2C, +1.94% O2C
        InstrumentHistorical(
            DateTime(2026, 7, 29), 99, 99, 101, 98, 1000, '', false),
        InstrumentHistorical(
            DateTime(2026, 7, 30), 99, 100, 101, 98, 1000, '', false),
        InstrumentHistorical(
            DateTime(2026, 7, 31), 103, 105, 106, 102, 2000, '', false),
        // Quarter 2 (BMO on 2026-04-30): prev day (04-29) close = 100, report day (04-30) open = 98, close = 96 -> -4.0% C2C, -2.04% O2C
        InstrumentHistorical(
            DateTime(2026, 4, 29), 99, 100, 101, 98, 1000, '', false),
        InstrumentHistorical(
            DateTime(2026, 4, 30), 98, 96, 99, 95, 2500, '', false),
      ];

      final rawEarnings = [
        {
          'report': {'date': '2026-07-30', 'timing': 'pm'},
          'eps': {'estimate': '1.20', 'actual': '1.35'},
        },
        {
          'report': {'date': '2026-04-30', 'timing': 'am'},
          'eps': {'estimate': '1.10', 'actual': '0.95'},
        },
        {
          'report': {'date': '2026-10-20', 'timing': 'pm'},
          'eps': {'estimate': '1.30', 'actual': null},
        },
      ];

      final analysis = EarningsMoveAnalyzer.analyze(
        symbol: 'AAPL',
        spotPrice: 100.0,
        currentIv: 0.40,
        rawEarnings: rawEarnings,
        historicalBars: bars,
        simulatedNow: now,
      );

      // Zero synthetic padding: only the 2 past earnings events exist.
      expect(analysis.quarters.length, 2);
      expect(analysis.summary.quartersWithRealizedMoves, 2);
      expect(analysis.summary.hasIvCrushData, isFalse);

      final q1 = analysis.quarters[0];
      expect(q1.timing, 'pm');
      expect(q1.hasRealizedBarData, isTrue);
      expect(q1.closeToCloseMovePct, 5.0);
      expect(q1.openToCloseMovePct, closeTo(1.94, 0.05));
      expect(q1.actualMovePct, 5.0);
      expect(q1.ivCrushPct, isNull);

      final q2 = analysis.quarters[1];
      expect(q2.timing, 'am');
      expect(q2.hasRealizedBarData, isTrue);
      expect(q2.closeToCloseMovePct, -4.0);
      expect(q2.openToCloseMovePct, closeTo(-2.04, 0.05));
      expect(q2.actualMovePct, 4.0);

      expect(analysis.summary.averageActualMovePct, 4.5);
      expect(analysis.summary.maxHistoricalMovePct, 5.0);
      expect(analysis.summary.upMovesCount, 1);
      expect(analysis.summary.downMovesCount, 1);
    });

    test('never fabricates quarters when earnings or daily bars are missing',
        () {
      final analysis = EarningsMoveAnalyzer.analyze(
        symbol: 'AAPL',
        spotPrice: 200.0,
        simulatedNow: DateTime(2026, 10, 1),
      );

      expect(analysis.quarters, isEmpty);
      expect(analysis.summary.quartersAnalyzed, 0);
      expect(analysis.summary.quartersWithRealizedMoves, 0);
      expect(analysis.summary.hasIvCrushData, isFalse);
      expect(analysis.straddleEstimate?.sampleSize, 0);
    });
  });
}
