import 'dart:math' as math;

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/widgets/sliverappbar_widget.dart';
import 'package:robinhood_options_mobile/widgets/animated_price_text.dart';

/// Shared directional trend icon + formatted change indicator with
/// brightness-aware colors (`Colors.green` on light, `Colors.lightGreenAccent`
/// on dark).
class PriceChangeIndicator extends StatelessWidget {
  final double changeToday;
  final double changePercentToday;
  final NumberFormat formatPercentage;
  final NumberFormat? formatCurrency;
  final double fontSize;
  final double iconSize;

  const PriceChangeIndicator({
    super.key,
    required this.changeToday,
    required this.changePercentToday,
    required this.formatPercentage,
    this.formatCurrency,
    this.fontSize = 12.0,
    this.iconSize = 14.0,
  });

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final positiveColor = isLight ? Colors.green : Colors.lightGreenAccent;
    final color = changeToday > 0
        ? positiveColor
        : (changeToday < 0 ? Colors.red : Colors.grey);
    final icon = changeToday > 0
        ? Icons.trending_up
        : (changeToday < 0 ? Icons.trending_down : Icons.trending_flat);
    final percentText = formatPercentage.format(changePercentToday);
    final dollarText = formatCurrency != null
        ? ' (${changeToday > 0 ? '+' : changeToday < 0 ? '-' : ''}${formatCurrency!.format(changeToday.abs())})'
        : '';

    return Semantics(
      label:
          '${changeToday > 0 ? 'Up' : changeToday < 0 ? 'Down' : 'Flat'} $percentText$dollarText',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: iconSize),
          const SizedBox(width: 2),
          Text(
            '$percentText$dollarText',
            style: TextStyle(fontSize: fontSize),
          ),
        ],
      ),
    );
  }
}

/// Consistent 2-column collapsed app bar header shared by equity, option,
/// futures, and crypto detail screens.
class CollapsedAssetHeader extends StatelessWidget {
  final String symbol;
  final String? subtitle;
  final bool showPaperBadge;
  final double? price;
  final double? changeToday;
  final double? changePercentToday;
  final NumberFormat formatCurrency;
  final NumberFormat formatPercentage;

  const CollapsedAssetHeader({
    super.key,
    required this.symbol,
    this.subtitle,
    this.showPaperBadge = false,
    this.price,
    this.changeToday,
    this.changePercentToday,
    required this.formatCurrency,
    required this.formatPercentage,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      symbol,
                      style: const TextStyle(
                        fontSize: 16.0,
                        fontWeight: FontWeight.bold,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ),
                  if (showPaperBadge) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: Colors.amber.withValues(alpha: 0.5),
                        ),
                      ),
                      child: const Text(
                        'PAPER',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.amber,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (subtitle != null && subtitle!.isNotEmpty)
                Text(
                  subtitle!,
                  style: const TextStyle(fontSize: 12.0),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
            ],
          ),
        ),
        if (price != null) ...[
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedPriceText(
                price: price!,
                format: formatCurrency,
                style: const TextStyle(
                  fontSize: 16.0,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (changeToday != null && changePercentToday != null)
                PriceChangeIndicator(
                  changeToday: changeToday!,
                  changePercentToday: changePercentToday!,
                  formatPercentage: formatPercentage,
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Shared collapsible [SliverAppBar] for asset detail views with consistent
/// crossfade transition math, `FlexibleSpaceBar` alignment, `Hero` logo
/// background, and tap-to-scroll-to-top support.
class AssetDetailSliverAppBar extends StatelessWidget {
  final double expandedHeight;
  final Widget collapsedTitle;
  final Widget expandedTitle;
  final String heroTag;
  final String? logoUrl;
  final Widget Function(BuildContext, Object, StackTrace?)? logoErrorBuilder;
  final List<Widget>? actions;
  final ScrollController? scrollController;

  const AssetDetailSliverAppBar({
    super.key,
    required this.expandedHeight,
    required this.collapsedTitle,
    required this.expandedTitle,
    required this.heroTag,
    this.logoUrl,
    this.logoErrorBuilder,
    this.actions,
    this.scrollController,
  });

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (BuildContext context, constraints) {
        final scrolled =
            math.min(expandedHeight, constraints.scrollOffset) / expandedHeight;
        final t = (1 - scrolled).clamp(0.0, 1.0);
        final collapsedOpacity = 1.0 - const Interval(0.0, 0.5).transform(t);

        return SliverAppBar(
          centerTitle: false,
          title: AppBarUtils.buildScrollToTopGestureDetector(
            context: context,
            scrollController: scrollController,
            child: Opacity(
              opacity: collapsedOpacity,
              child: collapsedTitle,
            ),
          ),
          expandedHeight: expandedHeight,
          floating: false,
          snap: false,
          pinned: true,
          flexibleSpace: Stack(
            fit: StackFit.expand,
            children: [
              LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final settings = context.dependOnInheritedWidgetOfExactType<
                      FlexibleSpaceBarSettings>();
                  final deltaExtent = settings!.maxExtent - settings.minExtent;
                  final flexT = (1.0 -
                          (settings.currentExtent - settings.minExtent) /
                              deltaExtent)
                      .clamp(0.0, 1.0);
                  final fadeStart =
                      math.max(0.0, 1.0 - kToolbarHeight * 2 / deltaExtent);
                  const fadeEnd = 1.0;
                  final expandedOpacity =
                      1.0 - Interval(fadeStart, fadeEnd).transform(flexT);

                  return FlexibleSpaceBar(
                    centerTitle: false,
                    expandedTitleScale: 1.0,
                    titlePadding: const EdgeInsetsDirectional.only(
                      start: 16.0,
                      end: 16.0,
                      bottom: 16.0,
                    ),
                    background: Hero(
                      tag: heroTag,
                      child: SizedBox(
                        width: double.infinity,
                        child: logoUrl != null
                            ? Image.network(
                                logoUrl!,
                                fit: BoxFit.none,
                                errorBuilder: logoErrorBuilder ??
                                    (BuildContext context, Object exception,
                                        StackTrace? stackTrace) {
                                      return const SizedBox.shrink();
                                    },
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
                    title: Opacity(
                      opacity: expandedOpacity,
                      child: SingleChildScrollView(child: expandedTitle),
                    ),
                  );
                },
              ),
              AppBarUtils.buildScrollToTopGestureDetector(
                context: context,
                scrollController: scrollController,
                child: Container(color: Colors.transparent),
              ),
            ],
          ),
          actions: actions,
        );
      },
    );
  }
}
