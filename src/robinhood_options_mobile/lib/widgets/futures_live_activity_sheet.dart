import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:robinhood_options_mobile/model/live_activity_models.dart';
import 'package:robinhood_options_mobile/services/live_activity_service.dart';

/// Modal bottom sheet for configuring and starting/updating iOS Live Activity
/// and Dynamic Island real-time tracking for a futures position.
class FuturesLiveActivitySheet extends StatefulWidget {
  final Map<String, dynamic> position;
  final LiveActivityService? liveActivityService;
  final VoidCallback? onSessionChanged;

  const FuturesLiveActivitySheet({
    super.key,
    required this.position,
    this.liveActivityService,
    this.onSessionChanged,
  });

  @override
  State<FuturesLiveActivitySheet> createState() =>
      _FuturesLiveActivitySheetState();
}

class _FuturesLiveActivitySheetState extends State<FuturesLiveActivitySheet> {
  late LiveActivityService _service;
  late double _trailingStopPercent;
  bool _isLoading = false;

  final List<double> _presetPercentages = [0.0, 2.0, 5.0, 10.0, 15.0, 20.0];

  String get _positionId =>
      OptionLiveActivitySession.futuresPositionId(widget.position);

  @override
  void initState() {
    super.initState();
    _service = widget.liveActivityService ?? LiveActivityService.instance;
    final existingSession = _service.getSession(_positionId);
    _trailingStopPercent = existingSession?.trailingStopPercent ?? 0.0;
  }

  OptionLiveActivitySession? get _currentSession =>
      _service.getSession(_positionId);

  bool get _isTracking => _currentSession != null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pos = widget.position;

    final product = pos['product'];
    final contract = pos['contract'];
    final symbol = OptionLiveActivitySession.futuresDisplaySymbol(pos);
    final description =
        product is Map ? product['description']?.toString() ?? '' : '';
    final expDate = contract is Map
        ? OptionLiveActivitySession.parseFuturesExpiration(
            contract['expirationDate'])
        : null;
    final isZeroDte = OptionLiveActivitySession.calculateIs0DTE(expDate);
    final daysToExpiry = OptionLiveActivitySession.calculateDTE(expDate);

    final quantity =
        double.tryParse(pos['quantity']?.toString() ?? '0') ?? 0.0;
    final isShort = quantity < 0;
    final absQty = quantity.abs();
    final multiplier = contract is Map
        ? double.tryParse(contract['multiplier']?.toString() ?? '1') ?? 1.0
        : 1.0;

    final avgPrice =
        double.tryParse(pos['avgTradePrice']?.toString() ?? '0') ?? 0.0;
    final lastPrice =
        double.tryParse(pos['lastTradePrice']?.toString() ?? '') ?? avgPrice;
    final openPnl = double.tryParse(pos['openPnlCalc']?.toString() ?? '') ??
        (lastPrice - avgPrice) * quantity * multiplier;
    final costBasis = avgPrice * absQty * multiplier;
    final gainLossPercent = costBasis > 0 ? openPnl / costBasis : 0.0;

    final peak = _currentSession?.peakPrice ?? lastPrice;
    final stopPrice = isShort
        ? peak * (1.0 + (_trailingStopPercent / 100.0))
        : peak * (1.0 - (_trailingStopPercent / 100.0));

    final currencyFormat = NumberFormat.simpleCurrency();
    final percentFormat = NumberFormat.decimalPercentPattern(decimalDigits: 1);
    final qtyText = quantity.toStringAsFixed(
      quantity.truncateToDouble() == quantity ? 0 : 2,
    );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag handle indicator
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header Row
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isZeroDte
                        ? Colors.deepOrange.withValues(alpha: 0.15)
                        : colorScheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.sensors,
                    color: isZeroDte ? Colors.deepOrange : colorScheme.primary,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              symbol,
                              style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: isZeroDte
                                  ? Colors.deepOrange
                                  : Colors.teal.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              isZeroDte
                                  ? '0DTE'
                                  : (expDate != null
                                      ? '${daysToExpiry}DTE'
                                      : 'FUTURES'),
                              style: TextStyle(
                                color: isZeroDte
                                    ? Colors.white
                                    : colorScheme.onSurface,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${isShort ? 'SHORT' : 'LONG'} $qtyText${description.isNotEmpty ? ' • $description' : ''}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      currencyFormat.format(lastPrice),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      '${openPnl >= 0 ? '+' : ''}${currencyFormat.format(openPnl)} (${percentFormat.format(gainLossPercent)})',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: openPnl >= 0 ? Colors.green : Colors.red,
                      ),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 12),

            // Dynamic Island Mock Preview Capsule
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: _isTracking
                      ? (_currentSession?.isTrailingStopTriggered ?? false
                          ? Colors.redAccent
                          : Colors.greenAccent.withValues(alpha: 0.6))
                      : Colors.white24,
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: _isTracking
                          ? (_currentSession?.isTrailingStopTriggered ?? false
                              ? Colors.redAccent
                              : Colors.greenAccent)
                          : Colors.grey,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    symbol,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: isShort ? Colors.redAccent : Colors.teal,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      isShort ? 'SHORT' : 'LONG',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (_currentSession?.isTrailingStopTriggered ?? false)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.redAccent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'STOPPED',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    )
                  else
                    Text(
                      '${gainLossPercent >= 0 ? '+' : ''}${(gainLossPercent * 100).toStringAsFixed(1)}%',
                      style: TextStyle(
                        color: gainLossPercent >= 0
                            ? Colors.greenAccent
                            : Colors.redAccent,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Center(
              child: Text(
                'Live Activity & Dynamic Island Preview',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),

            const SizedBox(height: 20),

            // Trailing Stop Setting Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Trailing Stop Loss',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  _trailingStopPercent <= 0
                      ? 'Off'
                      : '${_trailingStopPercent.toStringAsFixed(0)}%',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: _trailingStopPercent <= 0
                        ? colorScheme.onSurfaceVariant
                        : colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              _trailingStopPercent <= 0
                  ? 'No stop loss configured. Tracks live price and P&L on your lock screen and Dynamic Island without stop alerts.'
                  : (isShort
                      ? 'Tracks new intraday lows and alerts your lock screen if the contract reverses above your trailing stop.'
                      : 'Ratchets up as the futures contract reaches new intraday highs. Alerts your lock screen on a pullback.'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),

            const SizedBox(height: 12),

            // Preset percent chips
            Wrap(
              spacing: 8,
              children: _presetPercentages.map((pct) {
                final isSelected = _trailingStopPercent == pct;
                return ChoiceChip(
                  label: Text(pct == 0 ? 'Off' : '${pct.toInt()}%'),
                  selected: isSelected,
                  onSelected: (selected) {
                    if (selected) {
                      setState(() {
                        _trailingStopPercent = pct;
                      });
                    }
                  },
                );
              }).toList(),
            ),

            if (_trailingStopPercent > 0) ...[
              const SizedBox(height: 12),

              // Calculated Stop Metrics Card
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _buildMetricColumn(
                      isShort ? 'Low Water Mark' : 'High Water Mark',
                      currencyFormat.format(peak),
                      theme,
                    ),
                    _buildMetricColumn(
                      'Stop Trigger Price',
                      currencyFormat.format(stopPrice),
                      theme,
                      color: Colors.redAccent,
                    ),
                    _buildMetricColumn(
                      'Trailing Distance',
                      '${isShort ? '+' : '-'}${_trailingStopPercent.toStringAsFixed(0)}%',
                      theme,
                      color: colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 24),

            // Action Buttons
            if (_isTracking) ...[
              FilledButton.icon(
                onPressed: _isLoading ? null : _handleUpdateStop,
                icon: const Icon(Icons.sync),
                label: const Text('Update Trailing Stop'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _isLoading ? null : _handleEndActivity,
                style: OutlinedButton.styleFrom(
                  foregroundColor: colorScheme.error,
                  side: BorderSide(color: colorScheme.error),
                ),
                icon: const Icon(Icons.stop_circle_outlined),
                label: const Text('End Live Activity'),
              ),
            ] else ...[
              FilledButton.icon(
                onPressed: _isLoading ? null : _handleStartActivity,
                icon: const Icon(Icons.play_circle_fill),
                label: Text(
                  isZeroDte
                      ? 'Track 0DTE Position on Lock Screen'
                      : 'Start Live Activity & Dynamic Island',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMetricColumn(String title, String value, ThemeData theme,
      {Color? color}) {
    return Column(
      children: [
        Text(
          title,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontSize: 10,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Future<void> _handleStartActivity() async {
    setState(() => _isLoading = true);
    try {
      await _service.startFuturesPositionActivity(
        widget.position,
        trailingStopPercent: _trailingStopPercent,
      );
      widget.onSessionChanged?.call();
      if (mounted) {
        final symbol =
            OptionLiveActivitySession.futuresDisplaySymbol(widget.position);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _trailingStopPercent <= 0
                  ? 'Live Activity started for $symbol'
                  : 'Live Activity started for $symbol (${_trailingStopPercent.toInt()}% trailing stop)',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleUpdateStop() async {
    setState(() => _isLoading = true);
    try {
      await _service.updateTrailingStopPercent(
        _positionId,
        _trailingStopPercent,
      );
      widget.onSessionChanged?.call();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _trailingStopPercent <= 0
                  ? 'Trailing stop disabled'
                  : 'Updated trailing stop to ${_trailingStopPercent.toInt()}%',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleEndActivity() async {
    setState(() => _isLoading = true);
    try {
      await _service.endOptionPositionActivity(_positionId);
      widget.onSessionChanged?.call();
      if (mounted) {
        final symbol =
            OptionLiveActivitySession.futuresDisplaySymbol(widget.position);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Live Activity ended for $symbol'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.pop(context);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}
