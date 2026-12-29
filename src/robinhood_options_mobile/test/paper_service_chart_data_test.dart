import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/equity_historical.dart';
import 'package:robinhood_options_mobile/services/paper_service.dart';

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
}
