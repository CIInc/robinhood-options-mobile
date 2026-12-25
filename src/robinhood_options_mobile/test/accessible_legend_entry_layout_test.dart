import 'package:community_charts_common/community_charts_common.dart' as common;
import 'package:community_charts_flutter/community_charts_flutter.dart'
    as charts;
// ignore: implementation_imports
import 'package:community_charts_flutter/src/behaviors/legend/legend.dart'
    show TappableLegend;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/widgets/shared/accessible_legend_entry_layout.dart';

class _NoopTappableLegend implements TappableLegend {
  @override
  void onLegendEntryTapUp(common.LegendEntry detail) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

common.ImmutableSeries<int> _makeSeries(String id) {
  return common.MutableSeries<int>(
    common.Series<int, int>(
      id: id,
      data: const [1],
      domainFn: (v, _) => v,
      measureFn: (v, _) => v,
    ),
  );
}

void main() {
  testWidgets('keeps hidden legend labels readable in dark theme',
      (tester) async {
    const layout = AccessibleLegendEntryLayout();
    final darkScheme = ColorScheme.fromSeed(
      seedColor: Colors.blue,
      brightness: Brightness.dark,
    );
    final entry = common.LegendEntry(
      _makeSeries('Equity'),
      'Equity',
      textStyle: charts.TextStyleSpec(
        color: charts.ColorUtil.fromDartColor(darkScheme.onSurface),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorScheme: darkScheme),
        home: Scaffold(
          body: Builder(
            builder: (context) => layout.createLabel(
              context,
              entry,
              _NoopTappableLegend(),
              true,
            ),
          ),
        ),
      ),
    );

    final textWidget = tester.widget<Text>(find.text('Equity'));
    expect(textWidget.style?.color,
        darkScheme.onSurface.withValues(alpha: layout.hiddenAlpha));
    expect(textWidget.style?.color?.a, greaterThan(0.5));
  });

  testWidgets('renders active legend labels at full onSurface opacity',
      (tester) async {
    const layout = AccessibleLegendEntryLayout();
    final darkScheme = ColorScheme.fromSeed(
      seedColor: Colors.blue,
      brightness: Brightness.dark,
    );
    final entry = common.LegendEntry(
      _makeSeries('Adjusted Equity'),
      'Adjusted Equity',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(colorScheme: darkScheme),
        home: Scaffold(
          body: Builder(
            builder: (context) => layout.createLabel(
              context,
              entry,
              _NoopTappableLegend(),
              false,
            ),
          ),
        ),
      ),
    );

    final textWidget = tester.widget<Text>(find.text('Adjusted Equity'));
    expect(textWidget.style?.color, darkScheme.onSurface);
  });
}
