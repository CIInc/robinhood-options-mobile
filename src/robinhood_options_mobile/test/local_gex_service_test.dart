import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/gamma_exposure_model.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_marketdata.dart';
import 'package:robinhood_options_mobile/services/local_gex_service.dart';

OptionInstrument _makeContract({
  required String type,
  required double strike,
  required double gamma,
  required int oi,
}) {
  final instrument = OptionInstrument.fromJson({
    'chain_id': 'chain-1',
    'chain_symbol': 'SNOW',
    'created_at': '2026-01-01T00:00:00Z',
    'expiration_date': '2027-01-15',
    'id': '$type-$strike',
    'issue_date': '2026-01-01',
    'min_ticks': {
      'above_tick': '0.05',
      'below_tick': '0.01',
      'cutoff_price': '3.00'
    },
    'rhs_tradability': 'tradable',
    'state': 'active',
    'strike_price': strike.toString(),
    'tradability': 'tradable',
    'type': type,
    'updated_at': '2026-01-01T00:00:00Z',
    'url': 'https://api.robinhood.com/options/instruments/$type-$strike/',
  });
  instrument.optionMarketData = OptionMarketData.fromJson({
    'ask_size': 1,
    'bid_size': 1,
    'instrument': instrument.url,
    'instrument_id': instrument.id,
    'open_interest': oi,
    'volume': 10,
    'gamma': gamma.toString(),
    'symbol': 'SNOW',
    'occ_symbol': 'SNOW',
    'previous_close_date': '2026-12-24',
  });
  return instrument;
}

void main() {
  test('computeFromContracts returns null when no usable OI', () {
    final result = LocalGexService.computeFromContracts(
      symbol: 'SNOW',
      spotPrice: 150,
      contracts: [_makeContract(type: 'call', strike: 155, gamma: 0.05, oi: 0)],
    );
    expect(result, isNull);
  });

  test('computeFromContracts falls back to Black-Scholes gamma when gamma is 0',
      () {
    final result = LocalGexService.computeFromContracts(
      symbol: 'AAPL',
      spotPrice: 150,
      contracts: [_makeContract(type: 'call', strike: 155, gamma: 0, oi: 100)],
    );
    expect(result, isNotNull);
    expect(result!.totalCallGEX, greaterThan(0));
  });

  test('computeFromContracts computes walls, flip, and positioning', () {
    final result = LocalGexService.computeFromContracts(
      symbol: 'snow',
      spotPrice: 100,
      contracts: [
        _makeContract(type: 'put', strike: 95, gamma: 0.05, oi: 200),
        _makeContract(type: 'call', strike: 105, gamma: 0.06, oi: 500),
      ],
      updatedAtMs: 123456,
    );

    expect(result, isNotNull);
    expect(result!.symbol, 'SNOW');
    expect(result.callWall, 105);
    expect(result.putWall, 95);
    expect(result.totalCallGEX, closeTo(300000, 0.1));
    expect(result.totalPutGEX, closeTo(-100000, 0.1));
    expect(result.totalNetGEX, closeTo(200000, 0.1));
    expect(result.dealerPositioning, DealerPositioning.longGamma);
    expect(result.gammaFlip, isNotNull);
    expect(result.updatedAt, 123456);
    expect(result.expirationFilter, 'brokerage_local');
  });
}
