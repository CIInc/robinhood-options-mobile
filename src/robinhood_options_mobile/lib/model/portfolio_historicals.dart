import 'package:robinhood_options_mobile/model/equity_historical.dart';

class PortfolioHistoricals {
  double? adjustedOpenEquity;
  double? adjustedPreviousCloseEquity;
  double? openEquity;
  double? previousCloseEquity;
  final String? openTime;
  final String interval;
  final String span;
  final String bounds;
  final double? totalReturn;
  List<EquityHistorical> equityHistoricals;
  final bool useNewHp;

  PortfolioHistoricals(
      this.adjustedOpenEquity,
      this.adjustedPreviousCloseEquity,
      this.openEquity,
      this.previousCloseEquity,
      this.openTime,
      this.interval,
      this.span,
      this.bounds,
      this.totalReturn,
      this.equityHistoricals,
      this.useNewHp);

  PortfolioHistoricals.fromJson(dynamic json)
      : adjustedOpenEquity = json['adjusted_open_equity'] != null
            ? double.tryParse(json['adjusted_open_equity'])
            : null,
        adjustedPreviousCloseEquity =
            json['adjusted_previous_close_equity'] != null
                ? double.tryParse(json['adjusted_previous_close_equity'])
                : null,
        openEquity = json['open_equity'] != null
            ? double.tryParse(json['open_equity'])
            : null,
        previousCloseEquity = json['previous_close_equity'] != null
            ? double.tryParse(json['previous_close_equity'])
            : null,
        openTime = json['open_time'],
        interval = json['interval'],
        span = json['span'],
        bounds = json['bounds'],
        totalReturn = double.tryParse(json['total_return']),
        equityHistoricals =
            EquityHistorical.fromJsonArray(json['equity_historicals']),
        useNewHp = json['use_new_hp'];

/*
{
    "title": null,
    "weight": null,
    "lines": [
        {
            "identifier": "returns",
            "segments": [
                {
                    "points": [ ... ],
                    "styles": {
                        "default": {
                            "color": {
                                "light": "positive",
                                "dark": "positive"
                            },
                            "opacity": 1.0,
                            "line_type": {
                                "type": "solid",
                                "stroke_width": 1.5,
                                "cap_style": "round"
                            },
                            "gradient_color": null
                        },
                        "active": {
                            "color": {
                                "light": "positive",
                                "dark": "positive"
                            },
                            "opacity": 1.0,
                            "line_type": {
                                "type": "solid",
                                "stroke_width": 1.5,
                                "cap_style": "round"
                            },
                            "gradient_color": null
                        },
                        "inactive": {
                            "color": {
                                "light": "positive",
                                "dark": "positive"
                            },
                            "opacity": 0.5,
                            "line_type": {
                                "type": "solid",
                                "stroke_width": 1.5,
                                "cap_style": "round"
                            },
                            "gradient_color": null
                        }
                    }
                }
            ],
            "direction": "up",
            "is_primary": true
        },
        {
            "identifier": "baseline",
            "segments": [
                {
                    "points": [
                        {
                            "x": 0.0,
                            "y": 0.0,
                            "cursor_data": null
                        },
                        {
                            "x": 1.0,
                            "y": 0.0,
                            "cursor_data": null
                        }
                    ],
                    "styles": {
                        "default": {
                            "color": {
                                "light": "fg2",
                                "dark": "fg2"
                            },
                            "opacity": 1.0,
                            "line_type": {
                                "type": "dotted",
                                "dash_gap": 0.013937282229965157
                            },
                            "gradient_color": null
                        },
                        "active": {
                            "color": {
                                "light": "fg",
                                "dark": "fg"
                            },
                            "opacity": 1.0,
                            "line_type": {
                                "type": "dotted",
                                "dash_gap": 0.013937282229965157
                            },
                            "gradient_color": null
                        },
                        "inactive": {
                            "color": {
                                "light": "fg2",
                                "dark": "fg2"
                            },
                            "opacity": 1.0,
                            "line_type": {
                                "type": "dotted",
                                "dash_gap": 0.013937282229965157
                            },
                            "gradient_color": null
                        }
                    }
                }
            ],
            "direction": "up",
            "is_primary": false
        }
    ],
    "x_axis": null,
    "y_axis": null,
    "legend_data": {},
    "fills": [],
    "overlays": [
        {
            "sdui_component_type": "CHART_LAYERED_STACK",
            "current_platform": null,
            "skip_compatibility_check": null,
            "content": [
                {
                    "content": {
                        "sdui_component_type": "CHART_PULSING_DOT",
                        "current_platform": null,
                        "skip_compatibility_check": null,
                        "id": "returns-c49ca12e-b97f-4561-9f0c-53c7e7a2b7f2",
                        "color": {
                            "light": "positive",
                            "dark": "positive"
                        },
                        "size": 6.0,
                        "pulse_duration": 1.0,
                        "pulse_frequency": "AUTOMATIC",
                        "pulse_scale": 5.0
                    },
                    "position": {
                        "x": 0.5505226480836237,
                        "y": 0.7563477113445074,
                        "horizontal_edge": "CENTER",
                        "vertical_edge": "CENTER"
                    },
                    "size": null
                }
            ]
        }
    ],
    "id": "0f25eb04-d66b-41d1-87fc-c318d1155da7",
    "default_display": {
        "label": {
            "value": "1:09 PM",
            "color": {
                "light": "fg2",
                "dark": "fg2"
            },
            "text_style": null
        },
        "secondary_label": null,
        "tertiary_label": null,
        "quaternary_label": null,
        "primary_value": {
            "value": "$63,189.47",
            "color": {
                "light": "fg2",
                "dark": "fg2"
            },
            "text_style": null
        },
        "secondary_value": {
            "main": {
                "value": "$111.28 (0.18%)",
                "color": {
                    "light": "positive",
                    "dark": "positive"
                },
                "icon": "stock_up_16",
                "gradient_color": null
            },
            "string_format": null,
            "description": {
                "value": "Today",
                "color": {
                    "light": "fg",
                    "dark": "fg"
                },
                "text_style": null
            }
        },
        "tertiary_value": null,
        "quaternary_value": null,
        "price_chart_data": {
            "dollar_value": {
                "currency_code": "USD",
                "currency_id": "1072fc76-1862-41ab-82c2-485837590762",
                "amount": "63189.4695280075124702"
            },
            "dollar_value_for_return": {
                "currency_code": "USD",
                "currency_id": "1072fc76-1862-41ab-82c2-485837590762",
                "amount": "63189.469528007510234601795673370361328125"
            },
            "dollar_value_for_rate_of_return": {
                "currency_code": "USD",
                "currency_id": "1072fc76-1862-41ab-82c2-485837590762",
                "amount": "63189.469528007510234601795673370361328125"
            }
        }
    },
    "display_span": "day",
    "page_direction": "up",
    "chart_type": "historical_portfolio",
    "chart_style": "PERFORMANCE",
    "account_number": "5DM12345",
    "benchmark_ids": "",
    "spans": {
        "available_spans": [
            {
                "display_value": "LIVE",
                "query_value": "hour",
                "has_blinking_dot": true
            },
            {
                "display_value": "1D",
                "query_value": "day",
                "has_blinking_dot": false
            },
            {
                "display_value": "1W",
                "query_value": "week",
                "has_blinking_dot": false
            },
            {
                "display_value": "1M",
                "query_value": "month",
                "has_blinking_dot": false
            },
            {
                "display_value": "3M",
                "query_value": "3month",
                "has_blinking_dot": false
            },
            {
                "display_value": "YTD",
                "query_value": "ytd",
                "has_blinking_dot": false
            },
            {
                "display_value": "1Y",
                "query_value": "year",
                "has_blinking_dot": false
            },
            {
                "display_value": "ALL",
                "query_value": "all",
                "has_blinking_dot": false
            }
        ],
        "default_selected_index": 1
    },
    "include_all_hours": true,
    "line_ordering": [],
    "performance_baseline": {
        "currency_code": "USD",
        "currency_id": "1072fc76-1862-41ab-82c2-485837590762",
        "amount": "63078.18880018416"
    },
    "is_for_widget": false,
    "is_privacy_enabled": false
}
*/
  PortfolioHistoricals.fromPerformanceJson(dynamic json)
      : adjustedOpenEquity = json['performance_baseline'] != null
            ? double.parse(json['performance_baseline']['amount'])
            : null,
        adjustedPreviousCloseEquity = null,
        openEquity = null,
        previousCloseEquity = null,
        openTime = null,
        interval = '',
        span = json['display_span'] ?? 'day',
        bounds = '',
        totalReturn = null,
        equityHistoricals = [],
        useNewHp = false {
    if (json == null) {
      return;
    }
    var lines = json['lines'];
    if (lines == null) {
      return;
    }
    var primaryLines = lines.where((line) => line['is_primary'] == true);
    for (var line in primaryLines) {
      var segments = line['segments'];
      if (segments != null) {
        for (var segment in segments) {
          List<dynamic>? points = segment['points'];
          if (points != null) {
            for (var point in points) {
              var cursorData = point['cursor_data'];
              if (cursorData != null) {
                equityHistoricals
                    .add(EquityHistorical.fromPerformanceJson(cursorData));
              }
            }
          }
        }
      }
    }
    // Robinhood's 1H/1D performance labels are time-only (no date) in Eastern
    // Time. Unwrap midnight crossings monotonically, then align the series end
    // date to current Eastern Time so devices in earlier timezones (e.g. CT/PT)
    // do not stamp post-midnight ET bars with yesterday's local date.
    if ((span == 'hour' || span == 'day') && equityHistoricals.isNotEmpty) {
      int dayOffset = 0;
      DateTime? prevAdjusted;
      for (int i = 0; i < equityHistoricals.length; i++) {
        final bar = equityHistoricals[i];
        final raw = bar.beginsAt;
        if (raw == null) continue;
        var adjusted = raw.add(Duration(days: dayOffset));
        if (prevAdjusted != null &&
            prevAdjusted.difference(adjusted) > const Duration(hours: 6)) {
          dayOffset += 1;
          adjusted = raw.add(Duration(days: dayOffset));
        }
        if (dayOffset != 0) {
          equityHistoricals[i] = EquityHistorical(
            bar.adjustedOpenEquity,
            bar.adjustedCloseEquity,
            bar.openEquity,
            bar.closeEquity,
            bar.openMarketValue,
            bar.closeMarketValue,
            adjusted,
            bar.netReturn,
            bar.session,
          );
        }
        prevAdjusted = adjusted;
      }

      // Align the last bar to Eastern Time date (handles CT/PT behind midnight ET).
      final lastDate = equityHistoricals.last.beginsAt;
      if (lastDate != null) {
        final nowUtc = DateTime.now().toUtc();
        final etOffsetHours = _easternUtcOffsetHours(nowUtc);
        final etNow = nowUtc.add(Duration(hours: etOffsetHours));
        final etWallNow = DateTime(
          etNow.year,
          etNow.month,
          etNow.day,
          etNow.hour,
          etNow.minute,
          etNow.second,
        );
        final diff = etWallNow.difference(lastDate);
        int alignDays = 0;
        if (diff > const Duration(hours: 12)) {
          alignDays = (diff.inHours + 12) ~/ 24;
        } else if (diff < const Duration(hours: -12)) {
          alignDays = -(((-diff.inHours) + 12) ~/ 24);
        }
        // Never allow a closing bar to land in the future (e.g. Saturday noon ET
        // seeing Friday 4 PM closing bar initially parsed with Saturday's date).
        final candidateLast = lastDate.add(Duration(days: alignDays));
        if (candidateLast.isAfter(etWallNow.add(const Duration(minutes: 15)))) {
          alignDays -= 1;
        }
        for (int i = 0; i < equityHistoricals.length; i++) {
          final bar = equityHistoricals[i];
          if (bar.beginsAt == null) continue;
          final alignedEt = bar.beginsAt!.add(Duration(days: alignDays));
          // Convert ET wall-clock timestamp to UTC, then to the device's local timezone.
          final localTime = DateTime.utc(
            alignedEt.year,
            alignedEt.month,
            alignedEt.day,
            alignedEt.hour,
            alignedEt.minute,
            alignedEt.second,
          ).subtract(Duration(hours: etOffsetHours)).toLocal();
          equityHistoricals[i] = EquityHistorical(
            bar.adjustedOpenEquity,
            bar.adjustedCloseEquity,
            bar.openEquity,
            bar.closeEquity,
            bar.openMarketValue,
            bar.closeMarketValue,
            localTime,
            bar.netReturn,
            bar.session,
          );
        }
      }
    }

    // Robinhood's 1H performance response can include a discontinuous leading
    // baseline/snapshot point at index 0 that drops sharply to index 1, which
    // misplaces the chart's "open" band and creates a vertical spike at start.
    if (span == 'hour' && equityHistoricals.length >= 4) {
      final p0 = equityHistoricals[0].adjustedOpenEquity;
      final p1 = equityHistoricals[1].adjustedOpenEquity;
      if (p0 != null && p1 != null && p1 > 0) {
        final initialJump = (p1 - p0).abs();
        final restSteps = <double>[];
        for (int i = 1; i < equityHistoricals.length - 1; i++) {
          final a = equityHistoricals[i].adjustedOpenEquity;
          final b = equityHistoricals[i + 1].adjustedOpenEquity;
          if (a != null && b != null) {
            restSteps.add((b - a).abs());
          }
        }
        if (restSteps.isNotEmpty) {
          restSteps.sort();
          final medianStep = restSteps[restSteps.length ~/ 2];
          final minSpike = p1 * 0.0005; // 5 bps
          final threshold =
              (medianStep * 6.0) > minSpike ? (medianStep * 6.0) : minSpike;
          if (initialJump > threshold) {
            equityHistoricals.removeAt(0);
            adjustedOpenEquity = equityHistoricals.first.adjustedOpenEquity;
          }
        }
      }
    }
  }

  /// Exact US Eastern UTC offset (-4 EDT, -5 EST) using 2nd Sunday of March
  /// through 1st Sunday of November transitions.
  static int _easternUtcOffsetHours(DateTime utc) {
    final year = utc.year;
    final marchFirst = DateTime.utc(year, 3, 1);
    final dstStartDay = 1 + ((7 - marchFirst.weekday) % 7) + 7; // 2nd Sunday
    final novFirst = DateTime.utc(year, 11, 1);
    final dstEndDay = 1 + ((7 - novFirst.weekday) % 7); // 1st Sunday
    final dstStartUtc = DateTime.utc(year, 3, dstStartDay, 7); // 2 AM EST
    final dstEndUtc = DateTime.utc(year, 11, dstEndDay, 6); // 2 AM EDT
    return (!utc.isBefore(dstStartUtc) && utc.isBefore(dstEndUtc)) ? -4 : -5;
  }

  void add(EquityHistorical item) {
    equityHistoricals.add(item);
    // This call tells the widgets that are listening to this model to rebuild.
  }

  bool update(EquityHistorical item) {
    var index = equityHistoricals
        .indexWhere((element) => element.beginsAt == item.beginsAt);
    if (index == -1) {
      return false;
    }
    equityHistoricals[index] = item;
    return true;
  }

  void addOrUpdate(EquityHistorical item) {
    if (!update(item)) {
      add(item);
    }
  }
}
