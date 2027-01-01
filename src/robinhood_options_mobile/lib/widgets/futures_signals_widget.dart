import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/futures_auto_trading_provider.dart';

/// Displays the latest evaluated Futures Auto-Trading signal snapshots
/// (BUY/SELL/HOLD, strength %, Buy/Sell/Hold votes, notional vs. cap,
/// rejection reason, and per-indicator chips).
class FuturesSignalsSliver extends StatelessWidget {
  const FuturesSignalsSliver({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<FuturesAutoTradingProvider>(context);
    final configured = provider.config.strategyConfig.contractIds;
    final snapshots = provider.latestSignals;
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (configured.isEmpty && snapshots.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            elevation: 0,
            color: colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.candlestick_chart_outlined,
                    size: 36,
                    color: colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No Futures Signals Yet',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Add micro or standard contracts in Futures Auto-Trading and tap Run Now to populate live signal cards.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final items = snapshots.values.toList()
      ..sort((a, b) => (a['contractLabel']?.toString() ?? '')
          .compareTo(b['contractLabel']?.toString() ?? ''));

    if (items.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Card(
            elevation: 0,
            color: colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(
                color: colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.hourglass_empty_rounded,
                    size: 32,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${configured.length} contract${configured.length == 1 ? '' : 's'} monitored',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tap Run Now in Futures Auto-Trading to evaluate signals.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      sliver: SliverList.separated(
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (context, index) => _FuturesSignalCard(data: items[index]),
      ),
    );
  }
}

/// Standalone page wrapper used when navigating from Futures Auto-Trading.
class FuturesSignalsPage extends StatelessWidget {
  const FuturesSignalsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Futures Signals')),
      body: const CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: SizedBox(height: 8)),
          FuturesSignalsSliver(),
          SliverToBoxAdapter(child: SizedBox(height: 24)),
        ],
      ),
    );
  }
}

class _FuturesSignalCard extends StatelessWidget {
  final Map<String, dynamic> data;
  static final NumberFormat _currency =
      NumberFormat.simpleCurrency(decimalDigits: 0);

  const _FuturesSignalCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final label = data['contractLabel']?.toString() ??
        data['contractId']?.toString() ??
        'Contract';
    final symbol = data['symbol']?.toString() ?? '';
    final interval = data['interval']?.toString() ?? '';
    final signal = (data['signal']?.toString() ?? 'HOLD').toUpperCase();
    final status = (data['status']?.toString() ?? '').toLowerCase();
    final reason = data['reason']?.toString() ?? '';
    final strength = (data['signalStrength'] as num?)?.toDouble() ?? 0.0;
    final buyCount = (data['buyCount'] as num?)?.toInt() ?? 0;
    final sellCount = (data['sellCount'] as num?)?.toInt() ?? 0;
    final holdCount = (data['holdCount'] as num?)?.toInt() ?? 0;
    final notional = (data['notional'] as num?)?.toDouble() ?? 0.0;
    final maxNotional = (data['maxNotional'] as num?)?.toDouble() ?? 0.0;
    final barCount = (data['barCount'] as num?)?.toInt() ?? 0;
    final indicators = (data['indicatorSignals'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), v.toString())) ??
        const <String, String>{};

    final signalColor = switch (signal) {
      'BUY' => Colors.green,
      'SELL' => Colors.red,
      _ => colorScheme.onSurfaceVariant,
    };
    final isOverCap = maxNotional > 0 && notional > maxNotional;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: (status == 'approved' ? signalColor : colorScheme.outline)
              .withValues(alpha: status == 'approved' ? 0.5 : 0.16),
          width: status == 'approved' ? 1.5 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        [
                          if (symbol.isNotEmpty) symbol,
                          if (interval.isNotEmpty) interval,
                          if (barCount > 0) '$barCount bars',
                        ].join(' • '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: signalColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$signal • ${strength.toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: signalColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _metaChip(context, 'Buy $buyCount', Colors.green),
                _metaChip(context, 'Sell $sellCount', Colors.red),
                _metaChip(
                    context, 'Hold $holdCount', colorScheme.onSurfaceVariant),
                if (notional > 0)
                  _metaChip(
                    context,
                    '${_currency.format(notional)} / ${_currency.format(maxNotional)}',
                    isOverCap ? Colors.red : colorScheme.primary,
                  ),
              ],
            ),
            if (reason.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: (status == 'approved' ? Colors.green : Colors.amber)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  reason,
                  style: TextStyle(
                    fontSize: 11,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
            if (indicators.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: indicators.entries.take(12).map((entry) {
                  final color = switch (entry.value) {
                    'BUY' => Colors.green,
                    'SELL' => Colors.red,
                    _ => colorScheme.onSurfaceVariant,
                  };
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: color.withValues(alpha: 0.25)),
                    ),
                    child: Text(
                      entry.key,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: color,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _metaChip(BuildContext context, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
