import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/option_campaign_ledger_models.dart';
import 'package:robinhood_options_mobile/model/option_event.dart';
import 'package:robinhood_options_mobile/model/option_leg.dart';
import 'package:robinhood_options_mobile/model/option_order.dart';
import 'package:robinhood_options_mobile/services/option_campaign_ledger_service.dart';
import 'package:robinhood_options_mobile/widgets/option_campaign_ledger_card.dart';

InstrumentOrder _stockOrder({
  required String id,
  required String symbol,
  required String side,
  required double qty,
  required double price,
  required DateTime date,
  String state = 'filled',
  double fees = 0.0,
}) {
  final order = InstrumentOrder(
    id,
    id,
    'https://api.robinhood.com/orders/$id/',
    'acct_1',
    'pos_1',
    null,
    'https://api.robinhood.com/instruments/$symbol/',
    symbol,
    qty,
    price,
    fees,
    state,
    null,
    'limit',
    side,
    'gtc',
    'immediate',
    price,
    null,
    qty,
    null,
    date,
    date,
    null,
  );
  order.instrumentObj = Instrument.forSymbol(
    symbol,
    instrumentUrl: 'https://api.robinhood.com/instruments/$symbol/',
  );
  return order;
}

OptionOrder _optionOrder({
  required String id,
  required String symbol,
  required String direction,
  required double premium,
  required double qty,
  required DateTime date,
  required List<OptionLeg> legs,
  String state = 'filled',
  String? openingStrategy,
  String? closingStrategy,
}) {
  return OptionOrder(
    id,
    'chain_$symbol',
    symbol,
    null,
    0,
    direction,
    legs,
    0,
    premium,
    premium,
    premium / (100 * qty),
    qty,
    qty,
    id,
    state,
    'gtc',
    'immediate',
    'limit',
    null,
    openingStrategy,
    closingStrategy,
    null,
    date,
    date,
  );
}

OptionLeg _leg({
  required String id,
  required String optionType,
  required String effect,
  required String side,
  required double strike,
  required DateTime exp,
  String optionUrl = '',
}) {
  return OptionLeg(
    id,
    null,
    side == 'sell' ? 'short' : 'long',
    optionUrl.isNotEmpty ? optionUrl : 'https://api.robinhood.com/options/$id/',
    effect,
    1,
    side,
    exp,
    strike,
    optionType,
    const [],
  );
}

void main() {
  group('OptionCampaignLedgerService', () {
    final now = DateTime(2026, 12, 29);

    test('chains full wheel cycle with rolls, assignment, and dividend', () {
      final d0 = DateTime(2026, 10, 1);
      final d1 = DateTime(2026, 10, 15);
      final d2 = DateTime(2026, 10, 30);
      final d3 = DateTime(2026, 11, 5);
      final d4 = DateTime(2026, 11, 20);
      final d5 = DateTime(2026, 12, 10);
      final d6 = DateTime(2026, 12, 20);

      final optionOrders = [
        // 1. STO $100 CSP for $250 credit
        _optionOrder(
          id: 'o1',
          symbol: 'AAPL',
          direction: 'credit',
          premium: 250,
          qty: 1,
          date: d0,
          openingStrategy: 'short_put',
          legs: [
            _leg(
              id: 'l1',
              optionType: 'put',
              effect: 'open',
              side: 'sell',
              strike: 100,
              exp: d1,
              optionUrl: 'opt_csp_1',
            ),
          ],
        ),
        // 2. Roll CSP out for $120 net credit
        _optionOrder(
          id: 'o2',
          symbol: 'AAPL',
          direction: 'credit',
          premium: 120,
          qty: 1,
          date: d1,
          legs: [
            _leg(
              id: 'l2c',
              optionType: 'put',
              effect: 'close',
              side: 'buy',
              strike: 100,
              exp: d1,
            ),
            _leg(
              id: 'l2o',
              optionType: 'put',
              effect: 'open',
              side: 'sell',
              strike: 98,
              exp: d2,
              optionUrl: 'opt_csp_2',
            ),
          ],
        ),
        // 4. Sell $102 covered call for $180 credit
        _optionOrder(
          id: 'o3',
          symbol: 'AAPL',
          direction: 'credit',
          premium: 180,
          qty: 1,
          date: d3,
          openingStrategy: 'short_call',
          legs: [
            _leg(
              id: 'l3',
              optionType: 'call',
              effect: 'open',
              side: 'sell',
              strike: 102,
              exp: d4,
            ),
          ],
        ),
        // 6. Roll covered call up/out for $50 debit
        _optionOrder(
          id: 'o4',
          symbol: 'AAPL',
          direction: 'debit',
          premium: 50,
          qty: 1,
          date: d5,
          legs: [
            _leg(
              id: 'l4c',
              optionType: 'call',
              effect: 'close',
              side: 'buy',
              strike: 102,
              exp: d4,
            ),
            _leg(
              id: 'l4o',
              optionType: 'call',
              effect: 'open',
              side: 'sell',
              strike: 105,
              exp: d6,
            ),
          ],
        ),
      ];

      final optionEvents = [
        OptionEvent(
          'acct_1',
          '-9800',
          'chain_AAPL',
          d2,
          'debit',
          const ['https://api.robinhood.com/instruments/AAPL/'],
          d2,
          'ev1',
          'opt_csp_2',
          'pos_opt',
          1,
          null,
          'processed',
          -9800,
          'assignment',
          97.5,
          d2,
        ),
      ];

      final stockOrders = [
        // 3. Assigned 100 shares at $98
        _stockOrder(
          id: 's1',
          symbol: 'AAPL',
          side: 'buy',
          qty: 100,
          price: 98,
          date: d2,
        ),
      ];

      final dividends = [
        {
          'symbol': 'AAPL',
          'amount': '25.00',
          'payable_date': d4.toIso8601String(),
          'state': 'paid',
        },
        // Pending dividend should be ignored
        {
          'symbol': 'AAPL',
          'amount': '99.00',
          'payable_date': d5.toIso8601String(),
          'state': 'pending',
        },
      ];

      final campaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: stockOrders,
        optionOrders: optionOrders,
        dividendItems: dividends,
        optionEvents: optionEvents,
        now: now,
      );

      expect(campaigns, hasLength(1));
      final c = campaigns.first;
      expect(c.symbol, 'AAPL');
      expect(c.status, OptionCampaignStatus.open);
      expect(c.shareCount, 100);
      expect(c.grossStockBasis, closeTo(9800, 0.01));
      // 250 + 120 + 180 - 50 = 500
      expect(c.netOptionPremium, closeTo(500, 0.01));
      expect(c.netDividendCredits, closeTo(25, 0.01));
      expect(c.totalCreditsCollected, closeTo(525, 0.01));
      // (9800 - 525) / 100 = 92.75
      expect(c.effectiveAdjustedBreakeven, closeTo(92.75, 0.01));
      expect(c.rollCount, 2);
      expect(c.totalRollCreditsDebits, closeTo(70, 0.01));
      expect(c.openCycleRisk, closeTo(9800, 0.01));
      expect(c.annualizedCampaignYield, isNotNull);
    });

    test('closes campaign when shares sold flat and starts new campaign', () {
      final stockOrders = [
        _stockOrder(
          id: 'b1',
          symbol: 'MSFT',
          side: 'buy',
          qty: 100,
          price: 400,
          date: DateTime(2026, 9, 1),
        ),
        _stockOrder(
          id: 's1',
          symbol: 'MSFT',
          side: 'sell',
          qty: 100,
          price: 410,
          date: DateTime(2026, 10, 1),
        ),
        _stockOrder(
          id: 'b2',
          symbol: 'MSFT',
          side: 'buy',
          qty: 100,
          price: 415,
          date: DateTime(2026, 11, 1),
        ),
      ];
      final optionOrders = [
        _optionOrder(
          id: 'c1',
          symbol: 'MSFT',
          direction: 'credit',
          premium: 300,
          qty: 1,
          date: DateTime(2026, 9, 5),
          openingStrategy: 'short_call',
          legs: [
            _leg(
              id: 'cl1',
              optionType: 'call',
              effect: 'open',
              side: 'sell',
              strike: 410,
              exp: DateTime(2026, 10, 1),
            ),
          ],
        ),
        _optionOrder(
          id: 'c2',
          symbol: 'MSFT',
          direction: 'debit',
          premium: 50,
          qty: 1,
          date: DateTime(2026, 9, 29),
          closingStrategy: 'short_call',
          legs: [
            _leg(
              id: 'cl2',
              optionType: 'call',
              effect: 'close',
              side: 'buy',
              strike: 410,
              exp: DateTime(2026, 10, 1),
            ),
          ],
        ),
      ];

      final allCampaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: stockOrders,
        optionOrders: optionOrders,
        wheelOnly: false,
        now: now,
      );

      expect(allCampaigns, hasLength(2));
      // Open campaign sorted first
      expect(allCampaigns.first.isOpen, isTrue);
      expect(allCampaigns.first.grossStockBasis, closeTo(41500, 0.01));
      expect(allCampaigns.last.isOpen, isFalse);
      expect(allCampaigns.last.openCycleRisk, 0);
      // 100*(410-400) + 300 - 50 = 1250
      expect(allCampaigns.last.realizedCampaignPnl, closeTo(1250, 0.01));

      // With wheelOnly: true (default), only the covered-call campaign remains.
      final wheelCampaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: stockOrders,
        optionOrders: optionOrders,
        now: now,
      );
      expect(wheelCampaigns, hasLength(1));
      expect(wheelCampaigns.first.isOpen, isFalse);
      expect(wheelCampaigns.first.realizedCampaignPnl, closeTo(1250, 0.01));
    });

    test('filters out cancelled and unfilled orders', () {
      final campaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: [
          _stockOrder(
            id: 'x1',
            symbol: 'NVDA',
            side: 'buy',
            qty: 100,
            price: 120,
            date: DateTime(2026, 11, 1),
            state: 'cancelled',
          ),
        ],
        optionOrders: [
          _optionOrder(
            id: 'x2',
            symbol: 'NVDA',
            direction: 'credit',
            premium: 200,
            qty: 1,
            date: DateTime(2026, 11, 2),
            state: 'rejected',
            legs: [
              _leg(
                id: 'xl1',
                optionType: 'put',
                effect: 'open',
                side: 'sell',
                strike: 115,
                exp: DateTime(2026, 12, 1),
              ),
            ],
          ),
        ],
        now: now,
      );

      expect(campaigns, isEmpty);
    });

    test('excludes pure buy-and-hold stocks and standalone long options', () {
      final campaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: [
          _stockOrder(
            id: 'h1',
            symbol: 'VOO',
            side: 'buy',
            qty: 10,
            price: 500,
            date: DateTime(2026, 10, 1),
          ),
        ],
        optionOrders: [
          _optionOrder(
            id: 'lc1',
            symbol: 'GOOG',
            direction: 'debit',
            premium: 400,
            qty: 1,
            date: DateTime(2026, 11, 1),
            openingStrategy: 'long_call',
            legs: [
              _leg(
                id: 'lcl1',
                optionType: 'call',
                effect: 'open',
                side: 'buy',
                strike: 190,
                exp: DateTime(2027, 1, 15),
              ),
            ],
          ),
        ],
        now: now,
      );

      expect(campaigns, isEmpty);
    });

    test(
        'excludes unrelated directional long options inside an active wheel campaign',
        () {
      final stockOrders = [
        _stockOrder(
          id: 'fw1',
          symbol: 'F',
          side: 'buy',
          qty: 100,
          price: 12,
          date: DateTime(2026, 10, 1),
        ),
      ];
      final optionOrders = [
        // Short covered call (+$100 credit)
        _optionOrder(
          id: 'fcc1',
          symbol: 'F',
          direction: 'credit',
          premium: 100,
          qty: 1,
          date: DateTime(2026, 10, 5),
          openingStrategy: 'short_call',
          legs: [
            _leg(
              id: 'fl1',
              optionType: 'call',
              effect: 'open',
              side: 'sell',
              strike: 14,
              exp: DateTime(2026, 11, 20),
            ),
          ],
        ),
        // Unrelated directional long call close (+$2,260 credit) on same ticker
        _optionOrder(
          id: 'flc1',
          symbol: 'F',
          direction: 'credit',
          premium: 2260,
          qty: 4,
          date: DateTime(2026, 10, 15),
          closingStrategy: 'long_call',
          legs: [
            _leg(
              id: 'fl2',
              optionType: 'call',
              effect: 'close',
              side: 'sell',
              strike: 10,
              exp: DateTime(2026, 12, 18),
            ),
          ],
        ),
      ];

      final wheelCampaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: stockOrders,
        optionOrders: optionOrders,
        now: now,
      );
      expect(wheelCampaigns, hasLength(1));
      final c = wheelCampaigns.first;
      expect(c.netOptionPremium, closeTo(100, 0.01));
      // (1200 - 100) / 100 = 11.00 (NOT negative from the long call close)
      expect(c.effectiveAdjustedBreakeven, closeTo(11.00, 0.01));
      expect(
        c.events
            .any((e) => e.type == OptionCampaignEventType.otherOptionCredit),
        isFalse,
      );

      // With wheelOnly: false, the long call credit is included.
      final allCampaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: stockOrders,
        optionOrders: optionOrders,
        wheelOnly: false,
        now: now,
      );
      expect(allCampaigns.first.netOptionPremium, closeTo(2360, 0.01));
    });

    test('expires old short option legs and separates later campaigns', () {
      final campaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: const [],
        optionOrders: [
          // 2024 CSP that expired worthless with no BTC order
          _optionOrder(
            id: 'exp1',
            symbol: 'JBLU',
            direction: 'credit',
            premium: 16,
            qty: 1,
            date: DateTime(2024, 1, 5),
            openingStrategy: 'short_put',
            legs: [
              _leg(
                id: 'expl1',
                optionType: 'put',
                effect: 'open',
                side: 'sell',
                strike: 6,
                exp: DateTime(2024, 1, 19),
              ),
            ],
          ),
          // Separate 2027 CSP that is still open
          _optionOrder(
            id: 'open1',
            symbol: 'JBLU',
            direction: 'credit',
            premium: 30,
            qty: 1,
            date: DateTime(2026, 12, 20),
            openingStrategy: 'short_put',
            legs: [
              _leg(
                id: 'openl1',
                optionType: 'put',
                effect: 'open',
                side: 'sell',
                strike: 7,
                exp: DateTime(2027, 1, 15),
              ),
            ],
          ),
        ],
        now: now,
      );

      expect(campaigns, hasLength(2));
      // Open 2026/2027 campaign sorted first
      expect(campaigns.first.isOpen, isTrue);
      expect(campaigns.first.netOptionPremium, closeTo(30, 0.01));
      expect(campaigns.first.openCycleRisk, closeTo(700, 0.01));
      // Expired 2024 campaign closed cleanly at expiration date
      expect(campaigns.last.isOpen, isFalse);
      expect(campaigns.last.closedAt, DateTime(2024, 1, 19));
      expect(campaigns.last.netOptionPremium, closeTo(16, 0.01));
      expect(campaigns.last.openCycleRisk, 0);
    });

    test('closes stale CSP with missing expiration when symbol not open live',
        () {
      final campaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: const [],
        optionOrders: [
          _optionOrder(
            id: 'fit1',
            symbol: 'FIT',
            direction: 'credit',
            premium: 25,
            qty: 1,
            date: DateTime(2020, 10, 1),
            openingStrategy: 'short_put',
            legs: [
              OptionLeg(
                'fitl1',
                null,
                'short',
                'https://api.robinhood.com/options/fitl1/',
                'open',
                1,
                'sell',
                null, // Missing expirationDate from older broker order payload
                6.5,
                'put',
                const [],
              ),
            ],
          ),
        ],
        openOptionSymbols: const {},
        heldStockSymbols: const {},
        now: now,
      );

      expect(campaigns, hasLength(1));
      expect(campaigns.first.isOpen, isFalse);
      expect(campaigns.first.openCycleRisk, 0);
      expect(campaigns.first.closedAt, DateTime(2020, 10, 1));
    });

    test('filters by accountNumber and ignores cross-account orders', () {
      final demoOrder = _optionOrder(
        id: 'demo_lyft',
        symbol: 'LYFT',
        direction: 'credit',
        premium: 67,
        qty: 1,
        date: DateTime(2026, 12, 10),
        openingStrategy: 'short_put',
        legs: [
          _leg(
            id: 'dl1',
            optionType: 'put',
            effect: 'open',
            side: 'sell',
            strike: 14,
            exp: DateTime(2027, 1, 15),
          ),
        ],
      );
      final liveOrder = OptionOrder(
        'live_1',
        'chain_AMD',
        'AMD',
        null,
        0,
        'credit',
        [
          _leg(
            id: 'll1',
            optionType: 'put',
            effect: 'open',
            side: 'sell',
            strike: 120,
            exp: DateTime(2027, 1, 15),
          ),
        ],
        0,
        250,
        250,
        2.5,
        1,
        1,
        'live_1',
        'filled',
        'gtc',
        'immediate',
        'limit',
        null,
        'short_put',
        null,
        null,
        DateTime(2026, 12, 10),
        DateTime(2026, 12, 10),
        account: '5QR24141',
      );
      final demoWithAcct = OptionOrder(
        demoOrder.id,
        demoOrder.chainId,
        demoOrder.chainSymbol,
        null,
        0,
        demoOrder.direction,
        demoOrder.legs,
        0,
        demoOrder.premium,
        demoOrder.processedPremium,
        demoOrder.price,
        demoOrder.processedQuantity,
        demoOrder.quantity,
        demoOrder.refId,
        demoOrder.state,
        demoOrder.timeInForce,
        demoOrder.trigger,
        demoOrder.type,
        null,
        demoOrder.openingStrategy,
        null,
        null,
        demoOrder.createdAt,
        demoOrder.updatedAt,
        account: '5DM12345',
      );

      final campaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: const [],
        optionOrders: [demoWithAcct, liveOrder],
        accountNumber: '5QR24141',
        now: now,
      );

      expect(campaigns, hasLength(1));
      expect(campaigns.first.symbol, 'AMD');
    });

    test('seeds opening stock lot for pre-history covered calls', () {
      final campaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: const [],
        optionOrders: [
          _optionOrder(
            id: 'cc_seed',
            symbol: 'MSFT',
            direction: 'credit',
            premium: 200,
            qty: 1,
            date: DateTime(2026, 12, 1),
            openingStrategy: 'short_call',
            legs: [
              _leg(
                id: 'csl1',
                optionType: 'call',
                effect: 'open',
                side: 'sell',
                strike: 450,
                exp: DateTime(2027, 1, 15),
              ),
            ],
          ),
        ],
        openingStockLots: const {
          'MSFT': OptionCampaignOpeningLot(shares: 100, averageCost: 420),
        },
        now: now,
      );

      expect(campaigns, hasLength(1));
      final c = campaigns.first;
      expect(c.hasSeededOpeningLot, isTrue);
      expect(c.phase, OptionCampaignPhase.coveredCall);
      expect(c.nearestOpenShortLegDte, 17);
      // (42000 - 200) / 100 = 418.00
      expect(c.effectiveAdjustedBreakeven, closeTo(418.0, 0.01));
    });

    test('pairs same-day separate BTC and STO orders as a synthetic roll', () {
      final campaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: const [],
        optionOrders: [
          _optionOrder(
            id: 'r1',
            symbol: 'SPY',
            direction: 'credit',
            premium: 300,
            qty: 1,
            date: DateTime(2026, 12, 1, 10, 0),
            openingStrategy: 'short_put',
            legs: [
              _leg(
                id: 'rl1',
                optionType: 'put',
                effect: 'open',
                side: 'sell',
                strike: 580,
                exp: DateTime(2026, 12, 18),
              ),
            ],
          ),
          _optionOrder(
            id: 'r2',
            symbol: 'SPY',
            direction: 'debit',
            premium: 150,
            qty: 1,
            date: DateTime(2026, 12, 15, 11, 0),
            closingStrategy: 'short_put',
            legs: [
              _leg(
                id: 'rl2',
                optionType: 'put',
                effect: 'close',
                side: 'buy',
                strike: 580,
                exp: DateTime(2026, 12, 18),
              ),
            ],
          ),
          _optionOrder(
            id: 'r3',
            symbol: 'SPY',
            direction: 'credit',
            premium: 260,
            qty: 1,
            date: DateTime(2026, 12, 15, 11, 15),
            openingStrategy: 'short_put',
            legs: [
              _leg(
                id: 'rl3',
                optionType: 'put',
                effect: 'open',
                side: 'sell',
                strike: 575,
                exp: DateTime(2027, 1, 15),
              ),
            ],
          ),
        ],
        now: now,
      );

      expect(campaigns, hasLength(1));
      final c = campaigns.first;
      expect(c.rollCount, 1);
      expect(c.totalRollCreditsDebits, closeTo(110, 0.01));
      expect(c.phase, OptionCampaignPhase.rolled);
    });

    test('guards short-duration yield and exports watermarked CSV', () {
      final campaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: const [],
        optionOrders: [
          _optionOrder(
            id: 'sd1',
            symbol: 'QQQ',
            direction: 'credit',
            premium: 200,
            qty: 1,
            date: DateTime(2026, 12, 27),
            openingStrategy: 'short_put',
            legs: [
              _leg(
                id: 'sdl1',
                optionType: 'put',
                effect: 'open',
                side: 'sell',
                strike: 500,
                exp: DateTime(2027, 1, 15),
              ),
            ],
          ),
        ],
        now: now,
      );

      final c = campaigns.first;
      expect(c.isShortDuration, isTrue);
      expect(c.safeAnnualizedYield, isNull);
      expect(c.cumulativeReturnPct, closeTo(0.4, 0.01));

      final summary = OptionCampaignLedgerService.buildSummary(campaigns);
      expect(summary.weightedAnnualizedYield, isNull);

      final csv = OptionCampaignLedgerService.exportToCsv(campaigns);
      expect(csv, contains('Form 8949'));
      expect(csv, contains('QQQ,open,CSP'));
    });

    test('ignores fractional DRIP buys in wheelOnly mode and keeps CSP BE', () {
      final campaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: [
          _stockOrder(
            id: 'drip1',
            symbol: 'SPY',
            side: 'buy',
            qty: 0.25,
            price: 550,
            date: DateTime(2025, 11, 1),
          ),
          _stockOrder(
            id: 'drip2',
            symbol: 'SPY',
            side: 'buy',
            qty: 0.5,
            price: 560,
            date: DateTime(2026, 5, 1),
          ),
        ],
        optionOrders: [
          _optionOrder(
            id: 'spy_csp',
            symbol: 'SPY',
            direction: 'credit',
            premium: 520,
            qty: 1,
            date: DateTime(2026, 12, 1),
            openingStrategy: 'short_put',
            legs: [
              _leg(
                id: 'spyl1',
                optionType: 'put',
                effect: 'open',
                side: 'sell',
                strike: 565,
                exp: DateTime(2027, 1, 22),
              ),
            ],
          ),
        ],
        now: now,
      );

      expect(campaigns, hasLength(1));
      final c = campaigns.first;
      expect(c.shareCount, 0);
      // $565 - $5.20 = $559.80 (NOT skewed by fractional DRIP shares)
      expect(c.effectiveAdjustedBreakeven, closeTo(559.80, 0.01));
      expect(c.wheelDurationDays, 28);
    });

    test('computes CSP breakeven when no shares are assigned yet', () {
      final campaigns = OptionCampaignLedgerService.buildCampaigns(
        stockOrders: const [],
        optionOrders: [
          _optionOrder(
            id: 'p1',
            symbol: 'AMD',
            direction: 'credit',
            premium: 350,
            qty: 1,
            date: DateTime(2026, 12, 1),
            openingStrategy: 'short_put',
            legs: [
              _leg(
                id: 'pl1',
                optionType: 'put',
                effect: 'open',
                side: 'sell',
                strike: 140,
                exp: DateTime(2027, 1, 15),
              ),
            ],
          ),
        ],
        now: now,
      );

      expect(campaigns, hasLength(1));
      final c = campaigns.first;
      expect(c.effectiveAdjustedBreakeven, closeTo(136.50, 0.01));
      expect(c.openCycleRisk, closeTo(14000, 0.01));
      expect(c.annualizedCampaignYield, isNotNull);
    });
  });

  group('OptionCampaignLedgerCard widget', () {
    OptionCampaign sampleCampaign() {
      return OptionCampaign(
        id: 'AAPL_1',
        symbol: 'AAPL',
        status: OptionCampaignStatus.open,
        startedAt: DateTime(2026, 11, 1),
        shareCount: 100,
        grossStockBasis: 20000,
        netOptionPremium: 450,
        netDividendCredits: 25,
        totalRollCreditsDebits: 100,
        rollCount: 1,
        openShortPutCollateral: 0,
        openShortPutContracts: 0,
        openShortCallContracts: 1,
        realizedCampaignPnl: 0,
        capitalAtRisk: 20000,
        referenceDate: DateTime(2026, 12, 29),
        events: [
          OptionCampaignEvent(
            id: 'e1',
            timestamp: DateTime(2026, 11, 1),
            type: OptionCampaignEventType.stockBuy,
            label: 'Buy 100 sh @ \$200.00',
            cashFlow: -20000,
            shareDelta: 100,
            quantity: 100,
          ),
        ],
      );
    }

    testWidgets('renders cleanly at 320px width with Form 8949 disclaimer',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OptionCampaignLedgerCard(
              campaigns: [sampleCampaign()],
              showBalances: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Wheel & Roll Campaign Ledger'), findsOneWidget);
      expect(find.textContaining('Form 8949'), findsOneWidget);
      expect(find.text('+\$450'), findsOneWidget);
    });

    testWidgets('masks dollar values and semantics when showBalances is false',
        (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OptionCampaignLedgerCard(
              campaigns: [sampleCampaign()],
              showBalances: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('+\$450'), findsNothing);
      expect(find.text('\$20,000'), findsNothing);
      expect(find.text('••••'), findsWidgets);

      final semantics = tester.getSemantics(
        find.byType(OptionCampaignLedgerCard),
      );
      expect(semantics.label, contains('Balances hidden'));
      expect(semantics.label, contains('Form 8949'));
      handle.dispose();
    });

    testWidgets('opens sheet, filters status, and expands timeline',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: OptionCampaignLedgerCard(
              campaigns: [sampleCampaign()],
              showBalances: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byType(OptionCampaignLedgerCard));
      await tester.pumpAndSettle();

      expect(find.text('Options Campaign Ledger'), findsOneWidget);
      expect(find.text('AAPL'), findsOneWidget);

      await tester.tap(find.text('Closed'));
      await tester.pumpAndSettle();
      expect(find.text('No matching campaigns'), findsOneWidget);

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('AAPL'), findsOneWidget);

      await tester.tap(find.text('AAPL'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Buy 100 sh @ \$200.00'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
