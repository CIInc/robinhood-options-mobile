import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/dividend_payment_event.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_leg.dart';
import 'package:robinhood_options_mobile/services/catalyst_calendar_service.dart';
import 'package:robinhood_options_mobile/widgets/catalyst_calendar_widget.dart';
import 'package:shared_preferences/shared_preferences.dart';

OptionAggregatePosition _makeShortCallPosition({
  required String id,
  required String symbol,
  required DateTime expiration,
  required double strike,
}) {
  final leg = OptionLeg(
    'leg_short_$id',
    null,
    'short',
    'opt_short_$id',
    'open',
    1,
    'sell',
    expiration,
    strike,
    'call',
    [],
  );
  return OptionAggregatePosition(
    id,
    'chain_$symbol',
    'acc_1',
    symbol,
    'short_call',
    150.0,
    [leg],
    1,
    null,
    null,
    'credit',
    'credit',
    100.0,
    DateTime(2026, 12, 1),
    DateTime(2026, 12, 1),
    'short_call',
  );
}

OptionAggregatePosition _makePinCliffSpread({
  required String id,
  required String symbol,
  required DateTime expiration,
}) {
  final shortLeg = OptionLeg(
    'leg_s_$id',
    null,
    'short',
    'opt_s_$id',
    'open',
    1,
    'sell',
    expiration,
    500,
    'call',
    [],
  );
  final longLeg = OptionLeg(
    'leg_l_$id',
    null,
    'long',
    'opt_l_$id',
    'open',
    1,
    'buy',
    expiration,
    505,
    'call',
    [],
  );
  return OptionAggregatePosition(
    id,
    'chain_$symbol',
    'acc_1',
    symbol,
    'call_credit_spread',
    120.0,
    [shortLeg, longLeg],
    1,
    null,
    null,
    'credit',
    'credit',
    100.0,
    DateTime(2026, 12, 1),
    DateTime(2026, 12, 1),
    'call_credit_spread',
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  final now = DateTime(2026, 12, 25, 10, 0);

  group('CatalystCalendarService', () {
    test(
        'aggregates ex-div, earnings blackout, short option, and pin cliff chronologically',
        () {
      final exDivDate = DateTime(2026, 12, 27);
      final earnDate = DateTime(2026, 12, 29);
      final shortExp = DateTime(2026, 12, 26);

      final shortCall = _makeShortCallPosition(
        id: 'sc_1',
        symbol: 'AAPL',
        expiration: shortExp,
        strike: 230,
      );
      final pinSpread = _makePinCliffSpread(
        id: 'pc_1',
        symbol: 'SPY',
        expiration: DateTime(2026, 12, 28),
      );

      final timeline = CatalystCalendarService.buildTimeline(
        now: now,
        dividendEvents: [
          DividendPaymentEvent(
            symbol: 'AAPL',
            exDividendDate: exDivDate,
            rate: 0.25,
            sharesHeld: 100,
          ),
        ],
        rawEarningsBySymbol: {
          'NVDA': [
            {
              'report': {'date': '2026-12-29', 'timing': 'pm'}
            }
          ],
        },
        optionPositions: [shortCall, pinSpread],
        spotPricesBySymbol: {'SPY': 502.0},
      );

      expect(timeline.length, 4);
      // Sorted chronologically: Dec 26, Dec 27, Dec 28, Dec 29
      expect(timeline[0].kind, CatalystEventKind.shortOptionAssignment);
      expect(timeline[0].symbol, 'AAPL');
      expect(timeline[1].kind, CatalystEventKind.exDividend);
      expect(timeline[1].symbol, 'AAPL');
      expect(timeline[1].actionLabel, 'Roll Ahead of Ex-Div');
      expect(timeline[1].severity, CatalystSeverity.critical);
      expect(timeline[1].estimatedImpactDollar, closeTo(25.0, 0.001));
      expect(timeline[2].kind, CatalystEventKind.pinCliff);
      expect(timeline[2].symbol, 'SPY');
      expect(timeline[3].kind, CatalystEventKind.earningsBlackout);
      expect(timeline[3].symbol, 'NVDA');

      // Assignment filter includes both single-leg short and pin cliff
      final assignmentOnly = CatalystCalendarService.filterByKind(
        timeline,
        CatalystEventKind.shortOptionAssignment,
      );
      expect(assignmentOnly.length, 2);
      expect(
        assignmentOnly.map((e) => e.kind),
        containsAll([
          CatalystEventKind.shortOptionAssignment,
          CatalystEventKind.pinCliff,
        ]),
      );
      expect(earnDate.day, 29);
    });

    test('masks dollar impact and semantics label when showBalances is false',
        () {
      final event = CatalystCalendarEvent(
        id: 'ev_1',
        symbol: 'MSFT',
        kind: CatalystEventKind.exDividend,
        severity: CatalystSeverity.warning,
        date: DateTime(2026, 12, 27),
        daysUntil: 2,
        title: 'MSFT Ex-Div · Short Call Risk',
        subtitle: 'Early assignment risk on short call.',
        actionLabel: 'Roll Ahead of Ex-Div',
        estimatedImpactDollar: 83.50,
        impactLabel: 'Est. Dividend',
      );

      expect(
          event.formattedImpact(showBalances: true), r'Est. Dividend: $83.50');
      expect(
        event.formattedImpact(showBalances: false),
        r'Est. Dividend: $••••••',
      );
      expect(
        event.semanticsLabel(showBalances: false),
        contains('amount hidden'),
      );
      expect(
        event.semanticsLabel(showBalances: false),
        isNot(contains('83.50')),
      );
    });

    test(
        'includes futures expiration, dividend payable date, and macro catalysts',
        () {
      final timeline = CatalystCalendarService.buildTimeline(
        now: now,
        horizonDays: 45,
        dividendEvents: [
          DividendPaymentEvent(
            symbol: 'O',
            exDividendDate: DateTime(2026, 12, 28),
            payableDate: DateTime(2027, 1, 15),
            rate: 0.26,
            sharesHeld: 50,
          ),
        ],
        futuresPositions: [
          {
            'contractId': 'fut_1',
            'notionalValue': '25000.00',
            'contract': {
              'displaySymbol': '/MNGH27',
              'firstNoticeDate': '2027-01-10',
              'expiration': '2027-01-20',
            },
          },
        ],
        includeMacroCatalysts: true,
      );

      expect(
        timeline.any((e) =>
            e.kind == CatalystEventKind.dividendPayable && e.symbol == 'O'),
        true,
      );
      expect(
        timeline.any((e) =>
            e.kind == CatalystEventKind.futuresExpiration &&
            e.title.contains('First Notice')),
        true,
      );
      expect(
        timeline.any((e) =>
            e.kind == CatalystEventKind.futuresExpiration &&
            e.title.contains('Expiration')),
        true,
      );
      expect(
        timeline.any((e) => e.kind == CatalystEventKind.macroCatalyst),
        true,
      );

      final exDivAndPay = CatalystCalendarService.filterByKind(
        timeline,
        CatalystEventKind.exDividend,
      );
      expect(exDivAndPay.length, 2);
      final assignmentsAndFutures = CatalystCalendarService.filterByKind(
        timeline,
        CatalystEventKind.shortOptionAssignment,
      );
      expect(assignmentsAndFutures.length, 2);
      final macros = CatalystCalendarService.filterByKind(
        timeline,
        CatalystEventKind.macroCatalyst,
      );
      expect(macros, isNotEmpty);
    });
  });

  group('CatalystCalendarWidget', () {
    testWidgets(
        'renders on 320px viewport, filters by kind, and masks balances',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final accountStore = AccountStore()..toggleShowBalances();
      final events = [
        CatalystCalendarEvent(
          id: 'e1',
          symbol: 'AAPL',
          kind: CatalystEventKind.exDividend,
          severity: CatalystSeverity.critical,
          date: DateTime(2026, 12, 26),
          daysUntil: 1,
          title: 'AAPL Ex-Div · Short Call Risk',
          subtitle: 'Early assignment risk on short call ahead of ex-dividend.',
          actionLabel: 'Roll Ahead of Ex-Div',
          estimatedImpactDollar: 125.0,
          impactLabel: 'Est. Dividend',
        ),
        CatalystCalendarEvent(
          id: 'e2',
          symbol: 'NVDA',
          kind: CatalystEventKind.earningsBlackout,
          severity: CatalystSeverity.warning,
          date: DateTime(2026, 12, 28),
          daysUntil: 3,
          title: 'NVDA Earnings Blackout (After Close)',
          subtitle: 'Automated entries paused.',
        ),
      ];

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: accountStore,
          child: MaterialApp(
            home: CatalystCalendarWidget(events: events),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('AAPL Ex-Div · Short Call Risk'), findsOneWidget);
      expect(find.text('NVDA Earnings Blackout (After Close)'), findsOneWidget);
      expect(find.text(r'Est. Dividend: $••••••'), findsOneWidget);
      expect(find.text(r'Est. Dividend: $125.00'), findsNothing);

      // Filter to Earnings
      await tester.tap(find.widgetWithText(FilterChip, 'Earnings'));
      await tester.pumpAndSettle();
      expect(find.text('AAPL Ex-Div · Short Call Risk'), findsNothing);
      expect(find.text('NVDA Earnings Blackout (After Close)'), findsOneWidget);
    });

    testWidgets('blocks action routing in aggregate multi-account view',
        (WidgetTester tester) async {
      bool actionInvoked = false;
      final userStore = BrokerageUserStore([
        BrokerageUser(BrokerageSource.robinhood, 'rh_1', null, null),
        BrokerageUser(BrokerageSource.schwab, 'sch_1', null, null),
      ], 0, aggregateAllAccounts: true);

      final events = [
        CatalystCalendarEvent(
          id: 'e1',
          symbol: 'AAPL',
          kind: CatalystEventKind.exDividend,
          severity: CatalystSeverity.critical,
          date: DateTime(2026, 12, 26),
          daysUntil: 1,
          title: 'AAPL Ex-Div · Short Call Risk',
          subtitle: 'Early assignment risk.',
          actionLabel: 'Roll Ahead of Ex-Div',
        ),
      ];

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: userStore,
          child: MaterialApp(
            home: CatalystCalendarWidget(
              events: events,
              showBalances: true,
              onEventAction: (_) => actionInvoked = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Roll Ahead of Ex-Div'));
      await tester.pumpAndSettle();

      expect(actionInvoked, false);
      expect(
        find.textContaining('Switch to a single brokerage account'),
        findsOneWidget,
      );
    });

    testWidgets('invokes onEventTap for symbol rows and opens sheet for macro',
        (WidgetTester tester) async {
      CatalystCalendarEvent? tappedEvent;
      final events = [
        CatalystCalendarEvent(
          id: 'e_ear',
          symbol: 'NVDA',
          kind: CatalystEventKind.earningsBlackout,
          severity: CatalystSeverity.warning,
          date: DateTime(2026, 12, 28),
          daysUntil: 3,
          title: 'NVDA Earnings Blackout (After Close)',
          subtitle: 'Automated entries paused.',
        ),
        CatalystCalendarEvent(
          id: 'e_macro',
          symbol: 'MACRO',
          kind: CatalystEventKind.macroCatalyst,
          severity: CatalystSeverity.info,
          date: DateTime(2026, 12, 29),
          daysUntil: 4,
          title: 'FOMC Rate Decision',
          subtitle: 'Federal Reserve policy announcement.',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: CatalystCalendarWidget(
            events: events,
            showBalances: true,
            onEventTap: (event) => tappedEvent = event,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(ListView),
          matching: find.byIcon(Icons.chevron_right),
        ),
        findsNWidgets(2),
      );

      await tester.tap(find.text('NVDA Earnings Blackout (After Close)'));
      await tester.pumpAndSettle();
      expect(tappedEvent?.id, 'e_ear');

      await tester.ensureVisible(find.text('FOMC Rate Decision'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('FOMC Rate Decision'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Tier-1 macro releases can widen'),
        findsOneWidget,
      );
    });

    testWidgets(
        'scopes Calendar View to visible month and jumps to next position event',
        (WidgetTester tester) async {
      final macroOnlyEvents = [
        CatalystCalendarEvent(
          id: 'e_macro',
          symbol: 'MACRO',
          kind: CatalystEventKind.macroCatalyst,
          severity: CatalystSeverity.info,
          date: DateTime(2026, 12, 25),
          daysUntil: 0,
          title: 'Core PCE Print',
          subtitle: 'Deterministic US Macro Calendar',
        ),
      ];
      final allExpirationEvents = [
        ...macroOnlyEvents,
        CatalystCalendarEvent(
          id: 'long_spy_exp',
          symbol: 'SPY',
          kind: CatalystEventKind.shortOptionAssignment,
          severity: CatalystSeverity.info,
          date: DateTime(2027, 1, 15),
          daysUntil: 21,
          title: 'SPY Long Call Expiration (21d)',
          subtitle: 'Standard option expiration.',
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: CatalystCalendarWidget(
            events: macroOnlyEvents,
            allExpirationEvents: allExpirationEvents,
            showBalances: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Calendar View hides All Expirations chip and scopes list to Dec 2026
      expect(find.widgetWithText(FilterChip, 'All Expirations'), findsNothing);
      expect(find.text('Core PCE Print'), findsOneWidget);
      expect(find.text('SPY Long Call Expiration (21d)'), findsNothing);
      expect(find.text('Next position event: Jan 15'), findsOneWidget);

      // Jump straight to January 2027
      await tester.tap(find.text('Next position event: Jan 15'));
      await tester.pumpAndSettle();

      expect(find.text('Core PCE Print'), findsNothing);
      expect(find.text('SPY Long Call Expiration (21d)'), findsOneWidget);

      // Switching to List View restores All Expirations chip & full timeline
      await tester.tap(find.byTooltip('List View'));
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(FilterChip, 'All Expirations'),
        findsOneWidget,
      );
    });
  });
}
