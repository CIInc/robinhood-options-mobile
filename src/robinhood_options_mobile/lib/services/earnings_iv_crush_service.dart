import 'package:robinhood_options_mobile/model/earnings_iv_crush_model.dart';
import 'package:robinhood_options_mobile/model/instrument_historical.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/services/earnings_move_analyzer.dart';

/// Quantitative service for evaluating pre/post earnings implied move
/// (`0.84 × ATM straddle`), realized historical 1-day earnings moves from daily
/// bars, and Expected Value (EV) straddle pricing.
class EarningsIvCrushService {
  /// Computes the complete Earnings IV Crush and Straddle Pricing Analysis.
  static EarningsIvCrushAnalysis computeAnalysis({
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
    return EarningsMoveAnalyzer.analyze(
      symbol: symbol,
      spotPrice: spotPrice,
      nextEarningsDate: nextEarningsDate,
      currentIv: currentIv,
      rawEarnings: rawEarnings,
      historicalBars: historicalBars,
      optionInstruments: optionInstruments,
      optionsChains: optionsChains,
      simulatedNow: simulatedNow,
    );
  }
}
