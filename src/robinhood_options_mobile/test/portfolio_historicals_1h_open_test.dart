import 'package:flutter_test/flutter_test.dart';
import 'package:robinhood_options_mobile/model/portfolio_historicals.dart';

Map<String, dynamic> _perfPoint(String label, double value) {
  return {
    'cursor_data': {
      'label': {'value': label},
      'primary_value': {'value': '\$${value.toStringAsFixed(2)}'},
      'secondary_value': {
        'main': {'value': '\$0.00 (0.00%)'},
      },
      'price_chart_data': {
        'dollar_value': {'amount': value.toStringAsFixed(4)},
      },
    },
  };
}

void main() {
  group('PortfolioHistoricals.fromPerformanceJson 1H observations', () {
    test('preserves genuine sharp first-minute move without dropping point 0',
        () {
      final json = {
        'display_span': 'hour',
        'performance_baseline': {'amount': '10000.00'},
        'lines': [
          {
            'is_primary': true,
            'segments': [
              {
                'points': [
                  _perfPoint('1:00:00 AM', 10000.00),
                  _perfPoint('1:01:00 AM', 9900.00),
                  _perfPoint('1:02:00 AM', 9901.00),
                  _perfPoint('1:03:00 AM', 9902.00),
                  _perfPoint('1:04:00 AM', 9903.00),
                ],
              },
            ],
          },
        ],
      };

      final hist = PortfolioHistoricals.fromPerformanceJson(json);
      expect(hist.equityHistoricals.length, 5);
      expect(hist.equityHistoricals.first.adjustedOpenEquity,
          closeTo(10000.00, 1e-4));
      expect(hist.adjustedOpenEquity, closeTo(10000.00, 1e-4));
    });

    test('prefers full-precision price_chart_data.dollar_value.amount', () {
      final json = {
        'display_span': 'hour',
        'performance_baseline': {'amount': '44548.1234'},
        'lines': [
          {
            'is_primary': true,
            'segments': [
              {
                'points': [
                  _perfPoint('1:00:00 AM', 44548.1234),
                  _perfPoint('1:01:00 AM', 44549.5678),
                ],
              },
            ],
          },
        ],
      };

      final hist = PortfolioHistoricals.fromPerformanceJson(json);
      expect(hist.equityHistoricals.first.adjustedOpenEquity,
          closeTo(44548.1234, 1e-4));
      expect(hist.equityHistoricals.last.adjustedCloseEquity,
          closeTo(44549.5678, 1e-4));
    });
  });
}
