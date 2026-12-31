import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/trade_strategy_config.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/trade_lifecycle_timeline_card.dart';

/// Shared bottom sheet displaying detailed execution metrics, signal
/// convergence, and raw audit data for an automated or paper trade.
class TradeExecutionDetailSheet extends StatelessWidget {
  final Map<String, dynamic> trade;
  final VoidCallback? onViewHistory;

  const TradeExecutionDetailSheet({
    super.key,
    required this.trade,
    this.onViewHistory,
  });

  static final _currencyFormat = NumberFormat.simpleCurrency();
  static final _percentFormat = NumberFormat.decimalPercentPattern(
    decimalDigits: 1,
  );
  static final _dateFormat = DateFormat('MMM dd, yyyy • HH:mm');

  static void show(
    BuildContext context, {
    required Map<String, dynamic> trade,
    VoidCallback? onViewHistory,
  }) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: false,
      backgroundColor: Colors.transparent,
      builder: (context) => TradeExecutionDetailSheet(
        trade: trade,
        onViewHistory: onViewHistory,
      ),
    );
  }

  static int? _parseTimestamp(dynamic timestamp) {
    if (timestamp == null) return null;
    if (timestamp is int) return timestamp;
    if (timestamp is String) {
      return DateTime.tryParse(timestamp)?.millisecondsSinceEpoch;
    }
    return null;
  }

  static String formatIndicatorName(String key) {
    const labels = <String, String>{
      'priceMovement': 'Price Movement',
      'momentum': 'RSI (Momentum)',
      'marketDirection': 'Market Direction',
      'volume': 'Volume Analysis',
      'macd': 'MACD',
      'bollingerBands': 'Bollinger Bands',
      'stochastic': 'Stochastic',
      'atr': 'ATR',
      'obv': 'OBV',
      'vwap': 'VWAP',
      'adx': 'ADX',
      'williamsR': 'Williams %R',
      'ichimoku': 'Ichimoku Cloud',
      'cci': 'CCI',
      'parabolicSar': 'Parabolic SAR',
      'roc': 'Rate of Change',
      'chaikinMoneyFlow': 'Chaikin Money Flow',
      'fibonacciRetracement': 'Fibonacci',
      'fibonacciRetracements': 'Fibonacci',
      'pivotPoints': 'Pivot Points',
      'gammaExposure': 'Gamma Exposure (GEX)',
    };
    return labels[key] ?? key;
  }

  static bool _resolveShowBalances(BuildContext context) {
    try {
      return Provider.of<AccountStore?>(context)?.showBalances ?? true;
    } on ProviderNotFoundException {
      return true;
    }
  }

  static AgenticTradingProvider? _resolveAgenticProvider(BuildContext context) {
    try {
      return Provider.of<AgenticTradingProvider?>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final showBalances = _resolveShowBalances(context);
    final agenticProvider = _resolveAgenticProvider(context);
    final symbol = trade['symbol'] as String? ?? 'N/A';
    final action = (trade['action'] as String? ?? 'N/A').toUpperCase();
    final isRejected =
        trade['rejected'] == true || trade['status'] == 'rejected';
    final quantity = (trade['quantity'] as num?)?.toInt() ?? 0;
    final price =
        ((trade['price'] ?? trade['exitPrice'] ?? trade['entryPrice']) as num?)
                ?.toDouble() ??
            0.0;
    final timestamp = _parseTimestamp(trade['timestamp']);
    final profitLoss = (trade['profitLoss'] as num?)?.toDouble();
    final reason =
        trade['reason'] as String? ?? trade['rejectionReason'] as String?;
    final isPaper = trade['paperMode'] as bool? ?? false;
    final proposal = trade['proposal'] as Map<String, dynamic>?;
    final TradeStrategyConfig? strategyConfig =
        agenticProvider?.config.strategyConfig;
    Map<String, dynamic>? matchedTrackedBuy;
    if (agenticProvider != null && action == 'BUY' && !isRejected) {
      for (final tracked in agenticProvider.automatedBuyTrades) {
        final trackedSymbol =
            (tracked['symbol'] as String?)?.toUpperCase() ?? '';
        final trackedPaper = tracked['paperMode'] as bool? ?? false;
        if (trackedSymbol == symbol.toUpperCase() && trackedPaper == isPaper) {
          matchedTrackedBuy = tracked;
          break;
        }
      }
    }

    int? signalStrength;
    Map<String, dynamic>? indicators;
    if (proposal != null) {
      final multiIndicatorResult =
          proposal['multiIndicatorResult'] as Map<String, dynamic>?;
      if (multiIndicatorResult != null) {
        signalStrength =
            (multiIndicatorResult['signalStrength'] as num?)?.toInt();
        indicators =
            multiIndicatorResult['indicators'] as Map<String, dynamic>?;
      }
    }

    final totalValue = price * quantity;
    final isBuy = action == 'BUY';
    final color = isRejected
        ? colorScheme.error
        : isBuy
            ? Colors.blue
            : (profitLoss != null && profitLoss >= 0
                ? Colors.green
                : Colors.red);
    final icon = isRejected
        ? Icons.cancel_outlined
        : isBuy
            ? Icons.shopping_cart
            : (profitLoss != null && profitLoss >= 0
                ? Icons.trending_up
                : Icons.trending_down);

    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollController) {
        return Material(
          color: colorScheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 12, bottom: 8),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colorScheme.onSurface.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  Text(
                                    symbol,
                                    style: TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.bold,
                                      color: colorScheme.onSurface,
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(icon, size: 16, color: color),
                                        const SizedBox(width: 4),
                                        Text(
                                          isRejected ? 'REJECTED' : action,
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                            color: color,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isPaper)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.blue.withValues(alpha: 0.15),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Text(
                                        'PAPER',
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.blue,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if (timestamp != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  _dateFormat.format(
                                      DateTime.fromMillisecondsSinceEpoch(
                                          timestamp)),
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: colorScheme.onSurface
                                        .withValues(alpha: 0.6),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(context),
                          style: IconButton.styleFrom(
                            backgroundColor: colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.5),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                            color: colorScheme.outlineVariant
                                .withValues(alpha: 0.5)),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: _buildDetailMetric(
                                  'Price',
                                  showBalances
                                      ? _currencyFormat.format(price)
                                      : r'$••••',
                                  colorScheme,
                                ),
                              ),
                              Container(
                                  width: 1,
                                  height: 40,
                                  color: colorScheme.outlineVariant),
                              Expanded(
                                child: _buildDetailMetric(
                                  'Quantity',
                                  quantity.toString(),
                                  colorScheme,
                                ),
                              ),
                              Container(
                                  width: 1,
                                  height: 40,
                                  color: colorScheme.outlineVariant),
                              Expanded(
                                child: _buildDetailMetric(
                                  'Total Value',
                                  showBalances
                                      ? _currencyFormat.format(totalValue)
                                      : r'$••••',
                                  colorScheme,
                                ),
                              ),
                            ],
                          ),
                          if (profitLoss != null) ...[
                            const Divider(height: 32),
                            Column(
                              children: [
                                Text(
                                  'Realized P&L',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: colorScheme.onSurface
                                        .withValues(alpha: 0.7),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  showBalances
                                      ? _currencyFormat.format(profitLoss)
                                      : r'$••••',
                                  style: TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.bold,
                                    color: profitLoss >= 0
                                        ? Colors.green
                                        : Colors.red,
                                  ),
                                ),
                                if (totalValue > 0 &&
                                    (totalValue - profitLoss) != 0)
                                  Container(
                                    margin: const EdgeInsets.only(top: 4),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: (profitLoss.abs() < 0.005
                                              ? Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant
                                              : (profitLoss > 0
                                                  ? Colors.green
                                                  : Colors.red))
                                          .withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Text(
                                      '${profitLoss > 0 ? '+' : ''}${_percentFormat.format(profitLoss / (totalValue - profitLoss))}',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                        color: profitLoss.abs() < 0.005
                                            ? Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant
                                            : (profitLoss > 0
                                                ? Colors.green
                                                : Colors.red),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    TradeLifecycleTimelineCard(
                      trade: trade,
                      activeTrackedBuy: matchedTrackedBuy,
                      strategyConfig: strategyConfig,
                      showBalancesOverride: showBalances,
                    ),
                    const SizedBox(height: 20),
                    if (reason != null) ...[
                      Text(
                        'Execution Context',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: colorScheme.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colorScheme.outlineVariant),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline,
                                color: colorScheme.primary),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                reason,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: colorScheme.onSurface,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                    if (signalStrength != null || indicators != null) ...[
                      Text(
                        'Signal Intelligence',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (signalStrength != null) ...[
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                colorScheme.primaryContainer
                                    .withValues(alpha: 0.1),
                                colorScheme.surface,
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: colorScheme.outlineVariant
                                    .withValues(alpha: 0.5)),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 60,
                                height: 60,
                                child: Stack(
                                  children: [
                                    Center(
                                      child: CircularProgressIndicator(
                                        value: signalStrength / 100,
                                        strokeWidth: 6,
                                        backgroundColor: colorScheme
                                            .outlineVariant
                                            .withValues(alpha: 0.3),
                                        valueColor:
                                            AlwaysStoppedAnimation<Color>(
                                          signalStrength >= 80
                                              ? Colors.green
                                              : signalStrength >= 60
                                                  ? Colors.blue
                                                  : Colors.orange,
                                        ),
                                      ),
                                    ),
                                    Center(
                                      child: Text(
                                        signalStrength.toString(),
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Signal Strength',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: colorScheme.onSurface,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      signalStrength >= 80
                                          ? 'Strong alignment across multiple indicators.'
                                          : signalStrength >= 60
                                              ? 'Moderate consensus among active indicators.'
                                              : 'Weak or mixed signals detected.',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: colorScheme.onSurface
                                            .withValues(alpha: 0.7),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      if (indicators != null && indicators.isNotEmpty) ...[
                        Text(
                          'Active Indicators',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: indicators.entries.map((entry) {
                            final data = entry.value;
                            String? signal;
                            if (data is Map<String, dynamic>) {
                              signal = data['signal'] as String?;
                            } else if (data is String) {
                              signal = data;
                            }
                            final isBullish = signal == 'BUY';
                            final isBearish = signal == 'SELL';
                            final chipColor = isBullish
                                ? Colors.green
                                : (isBearish ? Colors.red : Colors.grey);

                            return Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: chipColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                    color: chipColor.withValues(alpha: 0.3)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    isBullish
                                        ? Icons.arrow_upward
                                        : (isBearish
                                            ? Icons.arrow_downward
                                            : Icons.remove),
                                    size: 14,
                                    color: chipColor,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    formatIndicatorName(entry.key),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: chipColor.withValues(alpha: 0.9),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 24),
                      ],
                    ],
                    if (onViewHistory != null) ...[
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          key: const ValueKey('trade-detail-view-history-btn'),
                          onPressed: () {
                            Navigator.pop(context);
                            onViewHistory!();
                          },
                          icon: const Icon(Icons.history),
                          label: const Text('View Full Performance & History'),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],
                    Theme(
                      data: Theme.of(context)
                          .copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        title: Text(
                          'Raw Trade Data',
                          style: TextStyle(
                            fontSize: 14,
                            color: colorScheme.onSurface.withValues(alpha: 0.6),
                          ),
                        ),
                        iconColor: colorScheme.onSurface.withValues(alpha: 0.6),
                        collapsedIconColor:
                            colorScheme.onSurface.withValues(alpha: 0.6),
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: trade.entries.map((entry) {
                                var displayValue = entry.value;
                                var isComplex =
                                    displayValue is Map || displayValue is List;

                                if (!isComplex &&
                                    displayValue is String &&
                                    (displayValue.trim().startsWith('{') ||
                                        displayValue.trim().startsWith('['))) {
                                  try {
                                    displayValue = jsonDecode(displayValue);
                                    isComplex = true;
                                  } catch (_) {}
                                }

                                String valueString;
                                if (isComplex) {
                                  try {
                                    valueString =
                                        const JsonEncoder.withIndent('  ')
                                            .convert(displayValue);
                                  } catch (_) {
                                    valueString = displayValue.toString();
                                  }
                                } else {
                                  valueString = displayValue.toString();
                                }

                                if (isComplex) {
                                  return Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          entry.key,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontFamily: 'RobotoMono',
                                            color: colorScheme.onSurface
                                                .withValues(alpha: 0.6),
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: colorScheme.surface
                                                .withValues(alpha: 0.5),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: SelectableText(
                                            valueString,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontFamily: 'RobotoMono',
                                              color: colorScheme.onSurface,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        flex: 2,
                                        child: Text(
                                          entry.key,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontFamily: 'RobotoMono',
                                            color: colorScheme.onSurface
                                                .withValues(alpha: 0.6),
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        flex: 3,
                                        child: SelectableText(
                                          valueString,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontFamily: 'RobotoMono',
                                            color: colorScheme.onSurface,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildDetailMetric(
    String label,
    String value,
    ColorScheme colorScheme,
  ) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: colorScheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}
