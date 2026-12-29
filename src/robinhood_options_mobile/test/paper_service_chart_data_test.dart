import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/equity_historical.dart';
import 'package:robinhood_options_mobile/model/instrument_historical.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/services/paper_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('PaperService chart data parameters', () {
    final cases =
        <ChartDateSpan, ({String range, String interval, String appInterval})>{
      ChartDateSpan.day: (range: '1d', interval: '5m', appInterval: '5minute'),
      ChartDateSpan.week: (range: '5d', interval: '5m', appInterval: '5minute'),
      ChartDateSpan.month: (
        range: '1mo',
        interval: '5m',
        appInterval: '5minute'
      ),
      ChartDateSpan.month_3: (range: '3mo', interval: '1d', appInterval: 'day'),
      ChartDateSpan.year: (range: '1y', interval: '1d', appInterval: 'day'),
      ChartDateSpan.year_5: (range: '5y', interval: '1wk', appInterval: 'week'),
    };

    for (final entry in cases.entries) {
      test('${entry.key.name} uses a supported Yahoo range and interval', () {
        expect(
          PaperService.chartDataParameters(entry.key),
          entry.value,
        );
      });
    }

    test('an explicit chart interval still overrides the span default', () {
      expect(
        PaperService.chartDataParameters(
          ChartDateSpan.month,
          chartInterval: 'day',
        ),
        (range: '1mo', interval: '1d', appInterval: 'day'),
      );
    });
  });

  group('PaperService.filterHistoricalsForSpan', () {
    EquityHistorical point(DateTime ts, double equity) {
      return EquityHistorical(
        equity,
        equity,
        equity,
        equity,
        equity,
        equity,
        ts,
        0,
        'regular',
      );
    }

    test('1D filters out multi-month points and anchors at 24h cutoff', () {
      final now = DateTime(2026, 12, 20, 12, 0);
      final points = [
        point(DateTime(2026, 6, 1), 100000),
        point(DateTime(2026, 9, 1), 100000),
        point(DateTime(2026, 12, 10), 98000),
        point(DateTime(2026, 12, 20, 10, 0), 97500),
        point(now, 97496.51),
      ];

      final filtered = PaperService.filterHistoricalsForSpan(
        points,
        ChartDateSpan.day,
        now,
      );

      expect(filtered.length, 3);
      expect(filtered.first.beginsAt, DateTime(2026, 12, 19, 12, 0));
      expect(filtered.first.adjustedCloseEquity, 98000);
      expect(filtered.last.adjustedCloseEquity, 97496.51);
    });

    test('all returns every historical point unfiltered', () {
      final now = DateTime(2026, 12, 20, 12, 0);
      final points = [
        point(DateTime(2026, 6, 1), 100000),
        point(now, 97496.51),
      ];

      final filtered = PaperService.filterHistoricalsForSpan(
        points,
        ChartDateSpan.all,
        now,
      );

      expect(filtered.length, 2);
      expect(filtered.first.beginsAt, DateTime(2026, 6, 1));
    });

    test('anchor does not fabricate market value when source lacks it', () {
      final now = DateTime(2026, 12, 20, 12, 0);
      final points = [
        EquityHistorical(
          98000,
          98000,
          98000,
          98000,
          null,
          null,
          DateTime(2026, 12, 10),
          0,
          'regular',
        ),
        EquityHistorical(
          97500,
          97500,
          97500,
          97500,
          null,
          null,
          now,
          -500,
          'regular',
        ),
      ];

      final filtered = PaperService.filterHistoricalsForSpan(
        points,
        ChartDateSpan.day,
        now,
      );

      expect(filtered.length, 2);
      expect(filtered.first.openMarketValue, isNull);
      expect(filtered.first.closeMarketValue, isNull);
    });
  });

  group('PaperService.buildIntradayEquityHistoricals', () {
    InstrumentHistorical bar(DateTime ts, double close) {
      return InstrumentHistorical(
        ts,
        close,
        close,
        close,
        close,
        100,
        'reg',
        false,
      );
    }

    test('aligns multi-symbol timestamps, carries forward, supports shorts',
        () {
      final t1 = DateTime(2026, 12, 29, 9, 30);
      final t2 = DateTime(2026, 12, 29, 9, 35);
      final t3 = DateTime(2026, 12, 29, 9, 40);

      final result = PaperService.buildIntradayEquityHistoricals(
        cashBalance: 10000,
        otherPositionsValue: 500,
        previousClose: 11000,
        stockSeries: [
          (quantity: 10, bars: [bar(t1, 100), bar(t3, 110)]),
          (quantity: -5, bars: [bar(t2, 200), bar(t3, 210)]),
        ],
      );

      expect(result.length, 3);
      // t1: AAPL=100 (1000) + short seeded at 200 (-1000) + 10000 + 500 = 10500
      expect(result[0].beginsAt, t1);
      expect(result[0].adjustedCloseEquity, 10500);
      expect(result[0].openEquity, 10500);
      expect(result[0].openMarketValue, isNull);
      expect(result[0].closeMarketValue, isNull);
      // t2: AAPL carried at 100 (1000) + short=200 (-1000) + 10500 = 10500
      expect(result[1].beginsAt, t2);
      expect(result[1].adjustedCloseEquity, 10500);
      // t3: AAPL=110 (1100) + short=210 (-1050) + 10500 = 10550
      expect(result[2].beginsAt, t3);
      expect(result[2].adjustedCloseEquity, 10550);
      expect(result[2].netReturn, -450);
    });

    test('returns empty list when no valid intraday bars exist', () {
      final result = PaperService.buildIntradayEquityHistoricals(
        cashBalance: 50000,
        otherPositionsValue: 0,
        stockSeries: [
          (quantity: 5, bars: []),
        ],
      );
      expect(result, isEmpty);
    });
  });

  group('Guest paper equity history persistence', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('records daily snapshots, updates same day, and clears on reset',
        () async {
      final store = PaperTradingStore(
        firestore: FakeFirebaseFirestore(),
        isMarketOpen: () => true,
      );

      await store.recordGuestEquitySnapshot(
        100000,
        now: DateTime(2026, 12, 27, 16, 0),
      );
      await store.recordGuestEquitySnapshot(
        101500,
        now: DateTime(2026, 12, 28, 12, 0),
      );
      // Same day update overwrites day entry rather than duplicating
      await store.recordGuestEquitySnapshot(
        102000,
        now: DateTime(2026, 12, 28, 15, 30),
      );

      final history = await store.loadGuestEquityHistory();
      expect(history.length, 2);
      expect(history[0]['close_equity'], 100000);
      expect(history[1]['open_equity'], 100000);
      expect(history[1]['close_equity'], 102000);
      expect(history[1]['net_return'], 2000);

      await store.resetAccount(initialCapital: 50000);
      expect(await store.loadGuestEquityHistory(), isEmpty);
    });
  });
}
