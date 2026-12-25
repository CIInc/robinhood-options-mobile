import 'package:community_charts_common/community_charts_common.dart' as common;
import 'package:community_charts_flutter/community_charts_flutter.dart'
    as charts;
// ignore: implementation_imports
import 'package:community_charts_flutter/src/behaviors/legend/legend.dart'
    show TappableLegend;
import 'package:material_ui/material_ui.dart';

/// Legend entry layout that keeps hidden series labels legible in both light
/// and dark themes instead of dimming them to 26% opacity.
class AccessibleLegendEntryLayout extends charts.SimpleLegendEntryLayout {
  const AccessibleLegendEntryLayout({this.hiddenAlpha = 0.62});

  /// Opacity applied to hidden legend labels relative to their base color.
  final double hiddenAlpha;

  @override
  Widget createLabel(
    BuildContext context,
    common.LegendEntry legendEntry,
    TappableLegend legend,
    bool isHidden,
  ) {
    final baseColor = legendEntry.textStyle?.color != null
        ? charts.ColorUtil.toDartColor(legendEntry.textStyle!.color!)
        : Theme.of(context).colorScheme.onSurface;
    final effectiveColor =
        isHidden ? baseColor.withValues(alpha: hiddenAlpha) : baseColor;
    final style = TextStyle(
      inherit: true,
      fontFamily: legendEntry.textStyle?.fontFamily,
      fontSize: legendEntry.textStyle?.fontSize?.toDouble(),
      color: effectiveColor,
    );
    return GestureDetector(
      onTapUp: makeTapUpCallback(context, legendEntry, legend),
      child: Text(legendEntry.label, style: style),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is AccessibleLegendEntryLayout && other.hiddenAlpha == hiddenAlpha;

  @override
  int get hashCode => hiddenAlpha.hashCode;
}
