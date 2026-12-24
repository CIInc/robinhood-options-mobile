import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/live_activity_models.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_leg.dart';
import 'package:robinhood_options_mobile/model/option_marketdata.dart';
import 'package:robinhood_options_mobile/services/live_activity_service.dart';

OptionAggregatePosition _make0DtePosition({
  required String id,
  required String symbol,
  required double markPrice,
  required double avgOpenCents,
}) {
  final today = DateTime.now();
  final leg = OptionLeg(
    'leg_$id',
    null,
    'long',
    'opt_$id',
    'open',
    1,
    'buy',
    today,
    500,
    'call',
    [],
  );
  final pos = OptionAggregatePosition(
    id,
    'chain_$symbol',
    'acc_1',
    symbol,
    'long_call',
    avgOpenCents,
    [leg],
    2,
    null,
    null,
    'debit',
    'debit',
    100.0,
    today,
    today,
    'long_call',
  );
  pos.optionInstrument = OptionInstrument(
    'chain_$symbol',
    symbol,
    today.subtract(const Duration(days: 10)),
    today,
    'id_$id',
    null,
    const MinTicks(0.01, 0.05, 3.0),
    'tradable',
    'active',
    500,
    'tradable',
    'call',
    today,
    '',
    null,
    '',
    '',
  )..optionMarketData = OptionMarketData(
      markPrice, // adjustedMarkPrice
      markPrice + 0.05, // askPrice
      10, // askSize
      markPrice - 0.05, // bidPrice
      10, // bidSize
      500 + markPrice, // breakEvenPrice
      markPrice * 1.1, // highPrice
      'id_$id', // instrument
      'id_$id', // instrumentId
      markPrice, // lastTradePrice
      5, // lastTradeSize
      markPrice * 0.9, // lowPrice
      markPrice, // markPrice
      1000, // openInterest
      today.subtract(const Duration(days: 1)), // previousCloseDate
      markPrice * 0.9, // previousClosePrice
      500, // volume
      symbol, // symbol
      '${symbol}261223C00500000', // occSymbol
      0.55, // chanceOfProfitLong
      0.45, // chanceOfProfitShort
      0.50, // delta
      0.05, // gamma
      0.25, // impliedVolatility
      0.01, // rho
      -0.02, // theta
      0.05, // vega
      null,
      null,
      null,
      null,
      today,
    );
  return pos;
}

void main() {
  group('OptionLiveActivitySession privacy & kinds', () {
    test('masks dollar values and quantities when maskBalances is true', () {
      final session = OptionLiveActivitySession.forAutoTradeAtrStop(
        positionId: 'atr_1',
        symbol: 'nvda',
        currentPrice: 120.0,
        averageEntryPrice: 100.0,
        quantity: 10,
        atrValue: 4.0,
        atrStopMultiplier: 1.5,
        ratchetPhase: 'Tightened',
      );

      expect(session.sessionKind, LiveActivitySessionKind.autoTradeAtrStop);
      expect(session.symbol, 'NVDA');
      expect(session.trailingStopPrice, closeTo(114.0, 0.001));
      expect(session.gainLoss, closeTo(200.0, 0.001));
      expect(session.gainLossPercent, closeTo(0.20, 0.001));

      final maskedPayload = session.toChannelPayload(maskBalances: true);
      expect(maskedPayload['balancesMasked'], true);
      expect(maskedPayload['displayMode'], 'percent_only');
      expect(maskedPayload['marketValue'], 0.0);
      expect(maskedPayload['gainLoss'], 0.0);
      expect(maskedPayload['quantity'], 0.0);
      expect(maskedPayload['marketValueDisplay'], r'$••••••');
      expect(maskedPayload['gainLossDisplay'], r'$••••••');
      expect(maskedPayload['gainLossPercent'], closeTo(0.20, 0.001));
      expect(maskedPayload['sessionKind'], 'autoTradeAtrStop');
      expect(maskedPayload['ratchetPhase'], 'Tightened');

      final roundTripped = OptionLiveActivitySession.fromJson(
        session.toJson(),
      );
      expect(
          roundTripped.sessionKind, LiveActivitySessionKind.autoTradeAtrStop);
      expect(roundTripped.atrValue, 4.0);
      expect(roundTripped.atrStopMultiplier, 1.5);
    });

    test('forAutoTradeAtrStop preserves signed loss for short equity', () {
      final session = OptionLiveActivitySession.forAutoTradeAtrStop(
        positionId: 'atr_short',
        symbol: 'TSLA',
        currentPrice: 220.0,
        averageEntryPrice: 200.0,
        quantity: 5,
        atrValue: 10.0,
        atrStopMultiplier: 1.5,
        isShort: true,
      );

      expect(session.gainLoss, closeTo(-100.0, 0.001));
      expect(session.gainLossPercent, closeTo(-0.10, 0.001));
      expect(session.trailingStopPrice, closeTo(235.0, 0.001));
      expect(session.isTrailingStopTriggered, false);
    });

    test('forZeroDteCountdown computes expiration countdown & round-trips', () {
      final pos = _make0DtePosition(
        id: 'zero_1',
        symbol: 'SPY',
        markPrice: 3.5,
        avgOpenCents: 300.0,
      );
      final expiry = DateTime.now().add(const Duration(minutes: 95));
      final session = OptionLiveActivitySession.forZeroDteCountdown(
        pos,
        expirationTimestamp: expiry,
      );

      expect(session.sessionKind, LiveActivitySessionKind.zeroDteCountdown);
      expect(session.is0DTE, true);
      expect(session.dte, 0);
      expect(session.formattedExpirationCountdown, contains('h'));
      expect(session.statusText, contains('0DTE'));

      final payload = session.toChannelPayload(maskBalances: true);
      expect(payload['sessionKind'], 'zeroDteCountdown');
      expect(payload['expirationCountdown'], isNotNull);
      expect(payload['balancesMasked'], true);
      expect(payload['marketValue'], 0.0);
    });

    test('forPendingApproval and forComboSpread build masked-safe payloads',
        () {
      final now = DateTime.utc(2026, 12, 24, 15, 0);
      final approval = OptionLiveActivitySession.forPendingApproval(
        proposalId: 'prop_1',
        symbol: 'msft',
        actionLabel: 'BUY 2',
        currentPrice: 420.0,
        estimatedValue: 840.0,
        expiresAt: now.add(const Duration(minutes: 25)),
        now: now,
      );
      expect(approval.sessionKind, LiveActivitySessionKind.pendingApproval);
      expect(approval.symbol, 'MSFT');
      expect(approval.statusText, contains('25m left'));

      final maskedApproval = approval.toChannelPayload(maskBalances: true);
      expect(maskedApproval['marketValue'], 0.0);
      expect(maskedApproval['marketValueDisplay'], r'$••••••');
      expect(maskedApproval['sessionKind'], 'pendingApproval');

      final combo = OptionLiveActivitySession.forComboSpread(
        comboId: 'combo_1',
        symbol: 'spy',
        strategy: 'Iron Condor',
        expirationDate: '2026-12-24',
        dte: 0,
        quantity: 2,
        isCredit: true,
        netEntryPrice: 1.50,
        netMarkPrice: 1.00,
        breakevenDistancePercent: 1.2,
        now: now,
      );
      expect(combo.sessionKind, LiveActivitySessionKind.comboSpread);
      expect(combo.is0DTE, true);
      expect(combo.gainLoss, closeTo(100.0, 0.001));
      expect(combo.gainLossPercent, closeTo(33.333, 0.01));
      expect(combo.marketValue, closeTo(-200.0, 0.001));
      expect(combo.statusText, contains('Credit'));

      final maskedCombo = combo.toChannelPayload(maskBalances: true);
      expect(maskedCombo['balancesMasked'], true);
      expect(maskedCombo['marketValue'], 0.0);
      expect(maskedCombo['gainLoss'], 0.0);
      expect(maskedCombo['gainLossPercent'], closeTo(33.333, 0.01));

      final roundTripped = OptionLiveActivitySession.fromJson(combo.toJson());
      expect(roundTripped.sessionKind, LiveActivitySessionKind.comboSpread);
    });

    test('cleanupExpiredActivities removes only expired sessions', () async {
      final service = LiveActivityService.instance;
      service.clearInternalState();

      await service.startPendingApprovalActivity(
        proposalId: 'expired_1',
        symbol: 'AAPL',
        actionLabel: 'BUY 1',
        currentPrice: 200.0,
        estimatedValue: 200.0,
        expiresAt: DateTime.now().subtract(const Duration(minutes: 5)),
      );
      await service.startPendingApprovalActivity(
        proposalId: 'active_1',
        symbol: 'NVDA',
        actionLabel: 'BUY 1',
        currentPrice: 130.0,
        estimatedValue: 130.0,
        expiresAt: DateTime.now().add(const Duration(minutes: 15)),
      );

      final removed = await service.cleanupExpiredActivities();
      expect(removed, 1);
      expect(service.activeSessionsNotifier.value.containsKey('expired_1'),
          isFalse);
      expect(
          service.activeSessionsNotifier.value.containsKey('active_1'), isTrue);
      service.clearInternalState();
    });

    test('LiveActivityService tracks ATR stop, 0DTE, and privacy mask state',
        () async {
      final service = LiveActivityService.instance;
      await service.setBalancesMasked(true);
      expect(service.balancesMasked, true);

      final atrSession = await service.startAutoTradeAtrStopActivity(
        positionId: 'svc_atr_1',
        symbol: 'AAPL',
        currentPrice: 210.0,
        averageEntryPrice: 200.0,
        quantity: 4,
        atrValue: 3.0,
      );
      expect(atrSession, isNotNull);
      expect(service.isPositionTracked('svc_atr_1'), true);

      final pos = _make0DtePosition(
        id: 'svc_0dte_1',
        symbol: 'QQQ',
        markPrice: 2.0,
        avgOpenCents: 180.0,
      );
      final dteSession = await service.startZeroDteCountdownActivity(
        pos,
        expirationTimestamp: DateTime.now().add(const Duration(minutes: 45)),
      );
      expect(dteSession, isNotNull);
      expect(service.isPositionTracked('svc_0dte_1'), true);

      await service.endOptionPositionActivity('svc_atr_1');
      await service.endOptionPositionActivity('svc_0dte_1');
      await service.setBalancesMasked(false);
    });
  });
}
