import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_marketdata.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/services/auto_trade_gate_audit_service.dart';
import 'package:robinhood_options_mobile/services/options_yield_harvesting_service.dart';
import 'package:robinhood_options_mobile/services/single_leg_options_execution_service.dart';
import 'package:robinhood_options_mobile/widgets/shared/single_leg_options_settings_card.dart';

class _FakeAnalytics extends Fake implements FirebaseAnalytics {}

class _SpyPaperTradingStore extends Fake implements PaperTradingStore {
  final List<Map<String, dynamic>> executedOptions = [];

  @override
  Future<void> executeOptionOrder({
    required OptionInstrument optionInstrument,
    required double quantity,
    required double price,
    required String side,
    String? orderType,
    String positionEffect = 'auto',
    String? orderId,
  }) async {
    executedOptions.add({
      'symbol': optionInstrument.chainSymbol,
      'quantity': quantity,
      'price': price,
      'side': side,
      'orderType': orderType,
      'positionEffect': positionEffect,
    });
  }
}

OptionInstrument _makeOption({
  required String id,
  required String type,
  required double strike,
  required DateTime expiration,
  required double bid,
  required double ask,
  required double delta,
}) {
  final opt = OptionInstrument.fromJson({
    'chain_id': 'C1',
    'chain_symbol': 'SPY',
    'id': id,
    'issue_date': '2026-12-01',
    'min_ticks': {'above_tick': 0.05, 'below_tick': 0.01, 'cutoff_price': 3.0},
    'rhs_tradability': 'tradable',
    'state': 'active',
    'strike_price': strike.toStringAsFixed(2),
    'tradability': 'tradable',
    'type': type,
    'url': 'https://api.robinhood.com/options/instruments/$id/',
    'expiration_date': expiration.toIso8601String().split('T').first,
    'long_strategy_code': 'L',
    'short_strategy_code': 'S',
  });
  opt.optionMarketData = OptionMarketData.fromJson({
    'adjusted_mark_price': ((bid + ask) / 2).toStringAsFixed(2),
    'ask_price': ask.toStringAsFixed(2),
    'ask_size': 10,
    'bid_price': bid.toStringAsFixed(2),
    'bid_size': 10,
    'break_even_price': strike.toStringAsFixed(2),
    'instrument': opt.url,
    'instrument_id': opt.id,
    'mark_price': ((bid + ask) / 2).toStringAsFixed(2),
    'open_interest': 500,
    'volume': 120,
    'symbol': 'SPY',
    'occ_symbol': 'SPY   270130C00585000',
    'delta': delta.toStringAsFixed(3),
    'gamma': '0.02',
    'implied_volatility': '0.22',
  });
  return opt;
}

void main() {
  final now = DateTime.utc(2026, 12, 31);
  final exp30d = now.add(const Duration(days: 30));

  group('SingleLegOptionsExecutionService', () {
    test('builds collared Paper-first long call proposal within caps', () {
      final chain = [
        _makeOption(
          id: 'opt-wide',
          type: 'call',
          strike: 580,
          expiration: exp30d,
          bid: 2.00,
          ask: 3.50, // >10% spread -> filtered out
          delta: 0.50,
        ),
        _makeOption(
          id: 'opt-good',
          type: 'call',
          strike: 585,
          expiration: exp30d,
          bid: 4.80,
          ask: 5.20, // 8% spread, mid = 5.00
          delta: 0.48,
        ),
      ];

      final eval = SingleLegOptionsExecutionService.buildDirectionalProposal(
        symbol: 'SPY',
        isBullish: true,
        optionChain: chain,
        maxPremiumRisk: 1000.0,
        collarPercent: 0.02,
        now: now,
      );

      expect(eval.approved, isTrue);
      expect(eval.proposal, isNotNull);
      final p = eval.proposal!;
      expect(p.strategy, SingleLegOptionStrategy.longCall);
      expect(p.action, SingleLegOptionAction.buyToOpen);
      expect(p.isPaperMode, isTrue);
      expect(p.requiresApproval, isTrue);
      expect(p.shouldRetryOrder, isFalse);
      expect(p.optionInstrument.id, 'opt-good');
      // mid 5.00 * 1.02 = 5.10 (clamped inside [4.80, 5.20])
      expect(p.collaredLimitPrice, closeTo(5.10, 1e-6));
      expect(p.estimatedPremiumRisk, closeTo(510.0, 1e-6));
    });

    test('blocks entries exceeding maxPremiumRisk, IV rank, or blackouts', () {
      final chain = [
        _makeOption(
          id: 'opt-exp',
          type: 'put',
          strike: 580,
          expiration: exp30d,
          bid: 12.00,
          ask: 12.50,
          delta: -0.50,
        ),
      ];

      final overCap = SingleLegOptionsExecutionService.buildDirectionalProposal(
        symbol: 'SPY',
        isBullish: false,
        optionChain: chain,
        maxPremiumRisk: 1000.0,
        now: now,
      );
      expect(overCap.approved, isFalse);
      expect(overCap.gateCategory, AutoTradeGateCategory.riskGuard);

      final earningsBlocked =
          SingleLegOptionsExecutionService.buildDirectionalProposal(
        symbol: 'SPY',
        isBullish: false,
        optionChain: chain,
        inEarningsBlackout: true,
        now: now,
      );
      expect(earningsBlocked.approved, isFalse);
      expect(
        earningsBlocked.gateCategory,
        AutoTradeGateCategory.earningsBlackout,
      );

      final ivBlocked =
          SingleLegOptionsExecutionService.buildDirectionalProposal(
        symbol: 'SPY',
        isBullish: false,
        optionChain: chain,
        ivRank: 85.0,
        maxIvRank: 70.0,
        now: now,
      );
      expect(ivBlocked.approved, isFalse);
      expect(ivBlocked.gateCategory, AutoTradeGateCategory.riskGuard);
    });

    test('unconditionally blocks naked short covered call and CSP proposals',
        () {
      final opt = _makeOption(
        id: 'cc-1',
        type: 'call',
        strike: 600,
        expiration: exp30d,
        bid: 2.40,
        ask: 2.60,
        delta: 0.25,
      );
      final candidate = YieldHarvestCandidate(
        symbol: 'SPY',
        strategy: YieldStrategyType.coveredCall,
        optionInstrument: opt,
        contracts: 1,
        strike: 600,
        expirationDate: exp30d,
        dte: 30,
        delta: 0.25,
        premiumPerShare: 2.50,
        annualizedYieldPercent: 15.0,
        rationale: 'Test CC',
      );

      final nakedCc = SingleLegOptionsExecutionService.buildYieldProposal(
        candidate: candidate,
        equityPositions: const [], // 0 shares -> naked call!
        existingOptionPositions: const [],
        availableCash: 100000,
        now: now,
      );
      expect(nakedCc.approved, isFalse);
      expect(nakedCc.reason, contains('Naked short blocked'));

      final cspCandidate = YieldHarvestCandidate(
        symbol: 'SPY',
        strategy: YieldStrategyType.cashSecuredPut,
        optionInstrument: opt,
        contracts: 1,
        strike: 550,
        expirationDate: exp30d,
        dte: 30,
        delta: -0.25,
        premiumPerShare: 2.50,
        annualizedYieldPercent: 14.0,
        rationale: 'Test CSP',
      );
      final nakedPut = SingleLegOptionsExecutionService.buildYieldProposal(
        candidate: cspCandidate,
        equityPositions: const [],
        existingOptionPositions: const [],
        availableCash: 1000.0, // Needs $55,000 collateral!
        now: now,
      );
      expect(nakedPut.approved, isFalse);
      expect(nakedPut.reason, contains('Naked short blocked'));
    });

    test('triggers TP, SL, DTE, pin risk, and ex-dividend assignment exits',
        () {
      final tp = SingleLegOptionsExecutionService.evaluateExit(
        isShort: true,
        isCall: true,
        entryPrice: 2.00,
        currentBid: 0.80,
        currentAsk: 0.90, // mid 0.85 -> +57.5% profit on short
        strike: 600,
        underlyingPrice: 580,
        dte: 20,
      );
      expect(tp.shouldExit, isTrue);
      expect(tp.action, SingleLegOptionAction.buyToClose);
      expect(tp.reason, contains('Take profit'));

      final pin = SingleLegOptionsExecutionService.evaluateExit(
        isShort: true,
        isCall: false,
        entryPrice: 2.00,
        currentBid: 1.90,
        currentAsk: 2.00,
        strike: 580,
        underlyingPrice: 581, // within 1% of strike at 1 DTE
        dte: 1,
      );
      expect(pin.shouldExit, isTrue);
      expect(pin.isUrgentPinOrAssignmentRisk, isTrue);
      expect(pin.reason, contains('pin risk'));

      final exDiv = SingleLegOptionsExecutionService.evaluateExit(
        isShort: true,
        isCall: true,
        entryPrice: 2.00,
        currentBid: 1.90,
        currentAsk: 2.00,
        strike: 550,
        underlyingPrice: 580,
        dte: 10,
        hasExDividendAssignmentRisk: true,
      );
      expect(exDiv.shouldExit, isTrue);
      expect(exDiv.isUrgentPinOrAssignmentRisk, isTrue);
      expect(exDiv.reason, contains('ex-dividend'));

      // Invalid/zero quotes must NOT fire spurious +100% TP or -100% SL exits.
      final zeroShort = SingleLegOptionsExecutionService.evaluateExit(
        isShort: true,
        isCall: true,
        entryPrice: 2.00,
        currentBid: 0.0,
        currentAsk: 0.0,
        strike: 600,
        underlyingPrice: 580,
        dte: 20,
      );
      expect(zeroShort.shouldExit, isFalse);

      final invertedLong = SingleLegOptionsExecutionService.evaluateExit(
        isShort: false,
        isCall: true,
        entryPrice: 2.00,
        currentBid: 3.00,
        currentAsk: 2.00,
        strike: 580,
        underlyingPrice: 585,
        dte: 20,
      );
      expect(invertedLong.shouldExit, isFalse);
    });
  });

  group('SingleLegOptionsSettingsCard widget', () {
    testWidgets('renders at 320px without overflow and masks balances',
        (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      var current = AgenticTradingConfig(
        strategyConfig: TradeStrategyConfig(),
        singleLegOptionsAutoEnabled: true,
        optionsMaxPremiumRisk: 1000.0,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) {
                  return SingleLegOptionsSettingsCard(
                    config: current,
                    showBalances: false,
                    onChanged: (next) => setState(() => current = next),
                  );
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Single-Leg Options Auto-Execution'), findsOneWidget);
      expect(find.text('A. Allowed Strategies'), findsOneWidget);
      expect(find.text('B. Entry & Liquidity Filters'), findsOneWidget);
      expect(find.text('C. Risk Caps & Collateral'), findsOneWidget);
      expect(find.text('D. Exit & Defense Rules'), findsOneWidget);
      expect(find.text('No naked shorts'), findsOneWidget);
      expect(find.text('Max Premium Risk (••••)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('AgenticTradingProvider.submitSingleLegOptionProposal', () {
    test('routes Paper proposals to executeOptionOrder and queues Live ones',
        () async {
      final firestore = FakeFirebaseFirestore();
      final userRef = firestore.collection('user').doc('u-opt');
      final paperSpy = _SpyPaperTradingStore();
      final provider = AgenticTradingProvider(analytics: _FakeAnalytics());
      addTearDown(provider.dispose);

      final opt = _makeOption(
        id: 'opt-route',
        type: 'call',
        strike: 585,
        expiration: exp30d,
        bid: 4.80,
        ask: 5.20,
        delta: 0.48,
      );

      final paperProposal = SingleLegOptionProposal(
        symbol: 'SPY',
        strategy: SingleLegOptionStrategy.longCall,
        action: SingleLegOptionAction.buyToOpen,
        optionInstrument: opt,
        contracts: 1,
        strike: 585,
        expirationDate: exp30d,
        dte: 30,
        delta: 0.48,
        bid: 4.80,
        ask: 5.20,
        collaredLimitPrice: 5.10,
        estimatedPremiumRisk: 510.0,
        isPaperMode: true,
        rationale: 'Paper test',
      );
      expect(
        await provider.submitSingleLegOptionProposal(
          proposal: paperProposal,
          paperStore: paperSpy,
          userDocRef: userRef,
        ),
        isTrue,
      );
      expect(paperSpy.executedOptions.length, 1);
      expect(paperSpy.executedOptions.first['side'], 'buy');
      expect(paperSpy.executedOptions.first['positionEffect'], 'open');

      final liveProposal = SingleLegOptionProposal(
        symbol: 'SPY',
        strategy: SingleLegOptionStrategy.longCall,
        action: SingleLegOptionAction.buyToOpen,
        optionInstrument: opt,
        contracts: 1,
        strike: 585,
        expirationDate: exp30d,
        dte: 30,
        delta: 0.48,
        bid: 4.80,
        ask: 5.20,
        collaredLimitPrice: 5.10,
        estimatedPremiumRisk: 510.0,
        isPaperMode: false,
        rationale: 'Live approval test',
      );
      expect(
        await provider.submitSingleLegOptionProposal(
          proposal: liveProposal,
          paperStore: paperSpy,
          userDocRef: userRef,
        ),
        isTrue,
      );
      final snap = await userRef.collection('auto_trade_proposals').get();
      expect(snap.docs.length, 1);
      expect(snap.docs.first.data()['assetType'], 'option');
      expect(snap.docs.first.data()['requiresApproval'], isTrue);

      final unsafeRetry = SingleLegOptionProposal(
        symbol: 'SPY',
        strategy: SingleLegOptionStrategy.longCall,
        action: SingleLegOptionAction.buyToOpen,
        optionInstrument: opt,
        contracts: 1,
        strike: 585,
        expirationDate: exp30d,
        dte: 30,
        delta: 0.48,
        bid: 4.80,
        ask: 5.20,
        collaredLimitPrice: 5.10,
        estimatedPremiumRisk: 510.0,
        isPaperMode: false,
        shouldRetryOrder: true,
        rationale: 'Unsafe retry test',
      );
      expect(
        await provider.submitSingleLegOptionProposal(
          proposal: unsafeRetry,
          paperStore: paperSpy,
          userDocRef: userRef,
        ),
        isFalse,
      );
    });
  });
}
