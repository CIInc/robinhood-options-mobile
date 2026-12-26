import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/forex_holding.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/live_activity_models.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/widgets/analytics_style_card.dart';
import 'package:robinhood_options_mobile/widgets/animated_price_text.dart';

/// Asset class represented by a [PortfolioMover] row.
enum PortfolioMoverAssetType { stock, option, future, crypto, forex }

/// A single ranked holding shown in the winners/losers columns.
class PortfolioMover {
  final String symbol;
  final double gainLoss;
  final double gainLossPercent;
  final PortfolioMoverAssetType assetType;
  final InstrumentPosition? position;
  final OptionAggregatePosition? optionPosition;
  final Map<String, dynamic>? futurePosition;
  final ForexHolding? forexHolding;

  const PortfolioMover({
    required this.symbol,
    required this.gainLoss,
    required this.gainLossPercent,
    this.assetType = PortfolioMoverAssetType.stock,
    this.position,
    this.optionPosition,
    this.futurePosition,
    this.forexHolding,
  });
}

/// Today's largest contributors and detractors, side by side.
///
/// Shows top winners and losers across stocks/ETFs, options, futures, and
/// crypto/forex and supports expanding inline to reveal up to
/// [expandedRowCount] holdings without leaving the page.
class PortfolioMoversWidget extends StatefulWidget {
  final List<InstrumentPosition> positions;
  final List<OptionAggregatePosition> optionPositions;
  final List<dynamic> futuresPositions;
  final List<ForexHolding> forexHoldings;
  final VoidCallback? onTap;
  final void Function(PortfolioMover mover)? onMoverTap;
  final int rowCount;
  final int expandedRowCount;
  final bool expandable;
  final bool initiallyExpanded;

  const PortfolioMoversWidget({
    super.key,
    required this.positions,
    this.optionPositions = const [],
    this.futuresPositions = const [],
    this.forexHoldings = const [],
    this.onTap,
    this.onMoverTap,
    this.rowCount = 3,
    this.expandedRowCount = 10,
    this.expandable = true,
    this.initiallyExpanded = false,
  });

  @override
  State<PortfolioMoversWidget> createState() => _PortfolioMoversWidgetState();
}

class _PortfolioMoversWidgetState extends State<PortfolioMoversWidget> {
  late bool _isExpanded;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyExpanded;
  }

  @override
  Widget build(BuildContext context) {
    QuoteStore? quoteStore;
    try {
      quoteStore = Provider.of<QuoteStore>(context);
    } on ProviderNotFoundException {
      quoteStore = null;
    }
    final ranked = _rank(
      widget.positions,
      widget.optionPositions,
      widget.futuresPositions,
      widget.forexHoldings,
      quoteStore,
    );
    if (ranked.isEmpty) return const SizedBox.shrink();

    final allWinners = ranked.where((mover) => mover.gainLoss > 0).toList();
    final allLosers =
        ranked.reversed.where((mover) => mover.gainLoss < 0).toList();

    if (allWinners.isEmpty && allLosers.isEmpty) return const SizedBox.shrink();

    final hasMore = allWinners.length > widget.rowCount ||
        allLosers.length > widget.rowCount;
    final effectiveLimit = (widget.expandable && _isExpanded)
        ? widget.expandedRowCount
        : widget.rowCount;

    final winners = allWinners.take(effectiveLimit).toList();
    final losers = allLosers.take(effectiveLimit).toList();

    final theme = Theme.of(context);
    return AnalyticsStyleCard(
      onTap: widget.expandable && widget.onTap == null
          ? () => setState(() => _isExpanded = !_isExpanded)
          : widget.onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.swap_vert, color: theme.colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child:
                    Text("Today's Movers", style: theme.textTheme.titleLarge),
              ),
              if (widget.expandable && hasMore)
                IconButton(
                  icon: Icon(
                    _isExpanded ? Icons.expand_less : Icons.expand_more,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  tooltip: _isExpanded ? 'Show fewer' : 'Show more',
                  onPressed: () => setState(() => _isExpanded = !_isExpanded),
                )
              else if (widget.onTap != null)
                Icon(Icons.chevron_right,
                    color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
          const SizedBox(height: 16),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _column(context, 'Winners', winners, Colors.green),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _column(
                      context, 'Losers', losers, theme.colorScheme.error),
                ),
              ],
            ),
          ),
          if (widget.expandable && hasMore) ...[
            const SizedBox(height: 12),
            Semantics(
              button: true,
              expanded: _isExpanded,
              label: _isExpanded
                  ? 'Show fewer movers'
                  : 'Show more movers, ${allWinners.length + allLosers.length} total',
              hint: _isExpanded
                  ? 'Double tap to collapse movers list'
                  : 'Double tap to expand movers list',
              child: InkWell(
                borderRadius: BorderRadius.circular(4),
                onTap: () => setState(() => _isExpanded = !_isExpanded),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _isExpanded
                            ? 'Show fewer movers'
                            : 'Show more (${allWinners.length + allLosers.length} total)',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _isExpanded
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        size: 16,
                        color: theme.colorScheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Ranks stock/ETF, option, futures, and crypto/forex positions by today's
  /// signed dollar P&L, descending, using the latest streaming [QuoteStore]
  /// quote for equities when available.
  List<PortfolioMover> _rank(
    List<InstrumentPosition> positions,
    List<OptionAggregatePosition> optionPositions,
    List<dynamic> futuresPositions,
    List<ForexHolding> forexHoldings,
    QuoteStore? quoteStore,
  ) {
    final movers = <PortfolioMover>[];
    for (final position in positions) {
      final symbol = position.instrumentObj?.symbol;
      if (symbol == null) continue;
      final upper = symbol.trim().toUpperCase();
      final quote = quoteStore?.items.firstWhereOrNull(
            (q) => q.symbol.trim().toUpperCase() == upper,
          ) ??
          position.instrumentObj?.quoteObj;
      final prevClose = quote?.adjustedPreviousClose ?? quote?.previousClose;
      final price = quote?.lastExtendedHoursTradePrice ?? quote?.lastTradePrice;
      final qty = position.quantity;
      if (prevClose == null || price == null || qty == null || qty == 0) {
        continue;
      }
      final gainLoss = (price - prevClose) * qty;
      final previousMarketValue = (prevClose * qty).abs();
      final gainLossPercent =
          previousMarketValue == 0 ? 0.0 : gainLoss / previousMarketValue;
      movers.add(PortfolioMover(
        symbol: symbol,
        gainLoss: gainLoss,
        gainLossPercent: gainLossPercent,
        assetType: PortfolioMoverAssetType.stock,
        position: position,
      ));
    }

    for (final option in optionPositions) {
      final marketData = option.optionInstrument?.optionMarketData;
      final qty = option.quantity;
      if (marketData == null || qty == null || qty == 0) continue;
      final rawChangeToday = option.changeToday;
      final rawChangePct = marketData.previousClosePrice != null &&
              marketData.previousClosePrice! > 0
          ? option.changePercentToday
          : 0.0;
      final isShort = option.direction.toLowerCase() == 'credit' ||
          option.direction.toLowerCase() == 'short';
      final gainLoss = isShort ? -rawChangeToday : rawChangeToday;
      final gainLossPercent = isShort ? -rawChangePct : rawChangePct;
      if (gainLoss == 0 || !gainLoss.isFinite) continue;
      movers.add(PortfolioMover(
        symbol: option.symbol,
        gainLoss: gainLoss,
        gainLossPercent: gainLossPercent.isFinite ? gainLossPercent : 0.0,
        assetType: PortfolioMoverAssetType.option,
        optionPosition: option,
      ));
    }

    for (final raw in futuresPositions) {
      if (raw is! Map) continue;
      final pos = Map<String, dynamic>.from(raw);
      final qty = double.tryParse(pos['quantity']?.toString() ?? '') ?? 0.0;
      if (qty == 0) continue;
      final prevClose =
          double.tryParse(pos['previousClosePrice']?.toString() ?? '');
      final lastPrice = double.tryParse(pos['lastTradePrice']?.toString() ??
              pos['lastPrice']?.toString() ??
              '') ??
          0.0;
      final contract = pos['contract'];
      final product = pos['product'];
      final multiplier = double.tryParse(
            (pos['multiplier'] ??
                        (contract is Map ? contract['multiplier'] : null) ??
                        (product is Map ? product['multiplier'] : null))
                    ?.toString() ??
                '',
          ) ??
          1.0;
      final dayPnl = double.tryParse(pos['dayPnlCalc']?.toString() ?? '') ??
          (prevClose != null && lastPrice > 0
              ? (lastPrice - prevClose) * qty * multiplier
              : 0.0);
      if (dayPnl == 0 || !dayPnl.isFinite) continue;
      final rawNotional =
          (double.tryParse(pos['notionalValue']?.toString() ?? '') ?? 0.0)
              .abs();
      final previousNotional = prevClose != null && multiplier > 1.0
          ? (prevClose * qty * multiplier).abs()
          : (rawNotional > 0
              ? rawNotional
              : (prevClose != null
                  ? (prevClose * qty * multiplier).abs()
                  : 0.0));
      final gainLossPercent = previousNotional > 0
          ? dayPnl / previousNotional
          : (prevClose != null && prevClose > 0 && lastPrice > 0
              ? (lastPrice - prevClose) / prevClose * (qty < 0 ? -1 : 1)
              : 0.0);
      final symbol = OptionLiveActivitySession.futuresDisplaySymbol(pos);
      movers.add(PortfolioMover(
        symbol: symbol,
        gainLoss: dayPnl,
        gainLossPercent: gainLossPercent.isFinite ? gainLossPercent : 0.0,
        assetType: PortfolioMoverAssetType.future,
        futurePosition: pos,
      ));
    }

    for (final holding in forexHoldings) {
      final quote = holding.quoteObj;
      final qty = holding.quantity;
      final markPrice = quote?.markPrice;
      final openPrice = quote?.openPrice;
      if (qty == null ||
          qty == 0 ||
          markPrice == null ||
          openPrice == null ||
          openPrice <= 0) {
        continue;
      }
      final gainLoss = (markPrice - openPrice) * qty;
      final gainLossPercent = (markPrice - openPrice) / openPrice;
      if (gainLoss == 0 || !gainLoss.isFinite) continue;
      movers.add(PortfolioMover(
        symbol: holding.currencyCode,
        gainLoss: gainLoss,
        gainLossPercent: gainLossPercent.isFinite ? gainLossPercent : 0.0,
        assetType: holding.isFiatForex
            ? PortfolioMoverAssetType.forex
            : PortfolioMoverAssetType.crypto,
        forexHolding: holding,
      ));
    }

    movers.sort((a, b) => b.gainLoss.compareTo(a.gainLoss));
    return movers;
  }

  Widget _column(BuildContext context, String heading,
      List<PortfolioMover> movers, Color color) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          heading,
          style: theme.textTheme.labelMedium
              ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        if (movers.isEmpty)
          Text('—',
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant))
        else
          for (final mover in movers) _row(context, mover, color),
      ],
    );
  }

  Widget _row(BuildContext context, PortfolioMover mover, Color color) {
    final theme = Theme.of(context);
    final showBalances = Provider.of<AccountStore>(context).showBalances;
    final currency = NumberFormat.simpleCurrency(decimalDigits: 0);
    final percent = NumberFormat.percentPattern()..maximumFractionDigits = 1;

    // Avoid rendering signed "-$0" or "-0%" when small moves round to zero.
    final displayGainLoss = mover.gainLoss.abs() < 0.5 ? 0.0 : mover.gainLoss;
    final displayGainLossPercent =
        mover.gainLossPercent.abs() < 0.0005 ? 0.0 : mover.gainLossPercent;

    final isPositive = displayGainLoss > 0;
    final isNegative = displayGainLoss < 0;
    final direction =
        isPositive ? 'gained' : (isNegative ? 'lost' : 'unchanged');
    final amountText = showBalances
        ? (isNegative
            ? currency.format(displayGainLoss.abs())
            : currency.format(displayGainLoss))
        : 'hidden balance';
    final percentText = percent.format(displayGainLossPercent.abs());
    final assetLabel = switch (mover.assetType) {
      PortfolioMoverAssetType.option => 'option',
      PortfolioMoverAssetType.future => 'future',
      PortfolioMoverAssetType.crypto => 'crypto',
      PortfolioMoverAssetType.forex => 'forex',
      PortfolioMoverAssetType.stock => '',
    };
    final badgeText = switch (mover.assetType) {
      PortfolioMoverAssetType.option => 'OPT',
      PortfolioMoverAssetType.future => 'FUT',
      PortfolioMoverAssetType.crypto => 'CRYPTO',
      PortfolioMoverAssetType.forex => 'FX',
      PortfolioMoverAssetType.stock => null,
    };
    final semanticLabel = assetLabel.isEmpty
        ? '${mover.symbol}, $direction $amountText, $percentText today'
        : '${mover.symbol} $assetLabel, $direction $amountText, $percentText today';

    final rowContent = Semantics(
      container: true,
      excludeSemantics: true,
      button: widget.onMoverTap != null,
      label: semanticLabel,
      hint: widget.onMoverTap != null
          ? 'Double tap to view ${mover.symbol} details'
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mover.symbol,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  if (badgeText != null) ...[
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        badgeText,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 4),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                showBalances
                    ? AnimatedPriceText(
                        price: displayGainLoss,
                        format: currency,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: color,
                          fontWeight: FontWeight.bold,
                        ),
                      )
                    : Text(
                        '\$••••',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: color,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                Text(
                  percent.format(displayGainLossPercent),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (widget.onMoverTap != null) {
      return InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () => widget.onMoverTap!(mover),
        child: rowContent,
      );
    }

    return rowContent;
  }
}
