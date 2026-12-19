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
  group('PortfolioHistoricals.fromPerformanceJson 1H open anchor', () {
    test('drops discontinuous leading baseline spike and re-anchors open', () {
      final json = {
        'display_span': 'hour',
        'performance_baseline': {'amount': '44579.02'},
        'lines': [
          {
            'is_primary': true,
            'segments': [
              {
                'points': [
                  _perfPoint('1:00:00 AM', 44579.02),
                  _perfPoint('1:01:00 AM', 44548.10),
                  _perfPoint('1:02:00 AM', 44549.25),
                  _perfPoint('1:03:00 AM', 44550.00),
                  _perfPoint('1:04:00 AM', 44551.15),
                  _perfPoint('1:05:00 AM', 44552.00),
                ],
              },
            ],
          },
        ],
      };

      final hist = PortfolioHistoricals.fromPerformanceJson(json);
      expect(hist.equityHistoricals.length, 5);
      expect(hist.equityHistoricals.first.adjustedOpenEquity,
          closeTo(44548.10, 1e-4));
      expect(hist.adjustedOpenEquity, closeTo(44548.10, 1e-4));
    });

    test('preserves normal continuous 1H series untouched', () {
      final json = {
        'display_span': 'hour',
        'performance_baseline': {'amount': '44548.00'},
        'lines': [
          {
            'is_primary': true,
            'segments': [
              {
                'points': [
                  _perfPoint('1:00:00 AM', 44548.00),
                  _perfPoint('1:01:00 AM', 44549.10),
                  _perfPoint('1:02:00 AM', 44550.20),
                  _perfPoint('1:03:00 AM', 44551.00),
                  _perfPoint('1:04:00 AM', 44552.10),
                ],
              },
            ],
          },
        ],
      };

      final hist = PortfolioHistoricals.fromPerformanceJson(json);
      expect(hist.equityHistoricals.length, 5);
      expect(hist.equityHistoricals.first.adjustedOpenEquity,
          closeTo(44548.00, 1e-4));
    });
  });
}
