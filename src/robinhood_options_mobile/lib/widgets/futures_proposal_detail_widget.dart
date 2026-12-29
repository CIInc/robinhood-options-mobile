import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/futures_auto_trading_provider.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/trade_lifecycle_timeline_card.dart';
import 'package:robinhood_options_mobile/widgets/shared/trade_execution_detail_sheet.dart';

/// Detailed inspection screen for a single Futures auto-trading proposal or
/// historical execution, mirroring `AutomatedTradeProposalDetailWidget`.
class FuturesProposalDetailWidget extends StatefulWidget {
  final Map<String, dynamic> order;
  final DocumentReference<User>? userDocRef;
  final IBrokerageService? service;
  final bool isPending;
  final bool defaultPaperMode;

  const FuturesProposalDetailWidget({
    super.key,
    required this.order,
    required this.userDocRef,
    required this.service,
    this.isPending = true,
    this.defaultPaperMode = true,
  });

  @override
  State<FuturesProposalDetailWidget> createState() =>
      _FuturesProposalDetailWidgetState();
}

class _FuturesProposalDetailWidgetState
    extends State<FuturesProposalDetailWidget> {
  bool _isProcessing = false;

  Future<void> _handleReject(FuturesAutoTradingProvider provider) async {
    if (_isProcessing) return;
    final symbol = (widget.order['contractLabel'] ??
            widget.order['symbol'] ??
            widget.order['contractId'] ??
            'Contract')
        .toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Reject Proposal?'),
        content: Text(
          'Rejecting will dismiss this $symbol futures proposal and log it '
          'in your trading audit history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isProcessing = true);
    try {
      await provider.rejectPendingOrder(widget.order, widget.userDocRef);
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _handleApprove(FuturesAutoTradingProvider provider) async {
    if (_isProcessing || widget.service == null) return;
    final order = widget.order;
    final symbol = (order['contractLabel'] ??
            order['symbol'] ??
            order['contractId'] ??
            'Contract')
        .toString();
    final action =
        (order['action'] ?? order['side'] ?? 'BUY').toString().toUpperCase();
    final rawQty = order['quantity'];
    final qty = rawQty is num
        ? rawQty.toInt()
        : int.tryParse(rawQty?.toString() ?? '') ?? 1;
    final rawPrice = order['price'];
    final price = rawPrice is num
        ? rawPrice.toDouble()
        : double.tryParse(rawPrice?.toString() ?? '');
    final modeLabel = provider.config.paperTradingMode ? 'paper' : 'live';
    final priceLabel = price != null
        ? ' at approx. ${NumberFormat.simpleCurrency().format(price)}'
        : '';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Approve $action Order?'),
        content: Text(
          'This will submit a $modeLabel $action order for $qty '
          '${qty == 1 ? 'contract' : 'contracts'} of $symbol$priceLabel.\n\n'
          'Are you sure you want to proceed?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogCtx, true),
            child: const Text('Approve & Execute'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isProcessing = true);
    try {
      await provider.approvePendingOrder(
        order: widget.order,
        context: context,
        brokerageService: widget.service!,
        userDocRef: widget.userDocRef,
      );
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final provider = Provider.of<FuturesAutoTradingProvider>(context);
    final showBalances = Provider.of<AccountStore>(context).showBalances;
    final order = widget.order;
    final proposal = order['proposal'] as Map<String, dynamic>?;
    final assessment = order['assessment'] as Map<String, dynamic>?;
    final macroAssessment = (order['macroAssessment'] ??
        proposal?['macroAssessment']) as Map<String, dynamic>?;
    final macroStatus =
        (macroAssessment?['status'] ?? order['macroStatus'])?.toString();
    final macroReason =
        (macroAssessment?['reason'] ?? order['macroReason'])?.toString();
    final multiIndicator = (order['multiIndicatorResult'] ??
        proposal?['multiIndicatorResult']) as Map<String, dynamic>?;
    final rawIndicators = (order['indicators'] ??
        multiIndicator?['indicators'] ??
        proposal?['indicators']);
    final indicators =
        rawIndicators is Map ? Map<String, dynamic>.from(rawIndicators) : null;

    final symbol = (order['contractLabel'] ??
            order['symbol'] ??
            order['contractId'] ??
            'Contract')
        .toString();
    final contractId = order['contractId']?.toString();
    final yahooSymbol = order['yahooSymbol']?.toString();
    final action =
        (order['action'] ?? order['side'] ?? 'BUY').toString().toUpperCase();
    final isBuy = action == 'BUY';
    final actionColor = isBuy ? Colors.green : Colors.red;

    final rawQty = order['quantity'];
    final qty = rawQty is num
        ? rawQty.toInt()
        : int.tryParse(rawQty?.toString() ?? '') ?? 1;
    final rawPrice = order['price'];
    final price = rawPrice is num
        ? rawPrice.toDouble()
        : double.tryParse(rawPrice?.toString() ?? '');
    final rawMult = order['multiplier'];
    final multiplier = rawMult is num
        ? rawMult.toDouble()
        : double.tryParse(rawMult?.toString() ?? '') ?? 1.0;
    final notional = price != null ? qty * price * multiplier : null;

    final timestamp = DateTime.tryParse(order['timestamp']?.toString() ?? '');
    final reason = (order['reason'] ?? proposal?['reason'])?.toString().trim();
    final confidence = (order['confidence'] ??
        proposal?['signalStrength'] ??
        proposal?['confidence']) as num?;
    final signalStrength = (order['signalStrength'] ??
        multiIndicator?['signalStrength'] ??
        confidence) as num?;
    final interval = proposal?['interval']?.toString();
    final isPaper = order['isPaperMode'] == true ||
        order['paperMode'] == true ||
        widget.defaultPaperMode;
    final statusLabel = widget.isPending
        ? 'Pending Approval'
        : (order['rejected'] == true || order['status'] == 'rejected'
            ? 'Rejected'
            : (order['status']?.toString() ?? 'Executed'));
    final macroRiskOff = order['macroRiskOffApplied'] == true ||
        proposal?['macroRiskOffApplied'] == true;
    final currencyFmt = NumberFormat.simpleCurrency();
    final confColor = confidence == null
        ? colorScheme.primary
        : (confidence >= 70
            ? Colors.green
            : (confidence >= 50 ? Colors.amber.shade700 : Colors.red));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          '$symbol Proposal Details',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          if (widget.isPending && provider.emergencyStopActivated)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.shield, color: colorScheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Emergency stop is active. Pending orders cannot be approved.',
                      style: TextStyle(
                        color: colorScheme.onErrorContainer,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Hero Header Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color:
                  colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: actionColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        action,
                        style: TextStyle(
                          color: actionColor,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    Text(
                      symbol,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: (isPaper ? Colors.blue : Colors.orange)
                            .withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        isPaper ? 'PAPER' : 'LIVE',
                        style: TextStyle(
                          color: isPaper ? Colors.blue : Colors.orange,
                          fontWeight: FontWeight.bold,
                          fontSize: 10,
                        ),
                      ),
                    ),
                    if (confidence != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: confColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(5),
                          border: Border.all(
                            color: confColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bolt, size: 12, color: confColor),
                            const SizedBox(width: 2),
                            Text(
                              '${confidence.round()}%',
                              style: TextStyle(
                                color: confColor,
                                fontWeight: FontWeight.bold,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  '$qty ${qty == 1 ? 'contract' : 'contracts'} @ '
                  '${price != null ? (showBalances ? currencyFmt.format(price) : '\$••••') : 'Market'}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (timestamp != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    DateFormat.yMMMd().add_jm().format(timestamp.toLocal()),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 5-Stage Trade Lifecycle Audit Timeline (matches Stocks Proposal Details)
          const SizedBox(height: 14),
          TradeLifecycleTimelineCard(
            trade: order,
            isPendingProposal: widget.isPending,
            showBalancesOverride: showBalances,
          ),

          // Signal Rationale Card
          if (reason != null && reason.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildSectionHeader(context, 'Signal Rationale', Icons.psychology),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color:
                    colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Text(
                reason,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontStyle: FontStyle.italic,
                  height: 1.4,
                ),
              ),
            ),
          ],

          // Signal Intelligence (matches trade_execution_detail_sheet.dart)
          if (signalStrength != null ||
              (indicators != null && indicators.isNotEmpty)) ...[
            const SizedBox(height: 16),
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
              Builder(builder: (context) {
                final score = signalStrength.toDouble().clamp(0.0, 100.0);
                final gaugeColor = score >= 80
                    ? Colors.green
                    : (score >= 60 ? Colors.blue : Colors.orange);
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        colorScheme.primaryContainer.withValues(alpha: 0.1),
                        colorScheme.surface,
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.5),
                    ),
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
                                value: score / 100.0,
                                strokeWidth: 6,
                                backgroundColor: colorScheme.outlineVariant
                                    .withValues(alpha: 0.3),
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(gaugeColor),
                              ),
                            ),
                            Center(
                              child: Text(
                                '${score.round()}',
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
                              score >= 80
                                  ? 'Strong alignment across multiple indicators.'
                                  : score >= 60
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
                );
              }),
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
                  final rawVal = entry.value;
                  String? signal;
                  if (rawVal is Map) {
                    signal = rawVal['signal']?.toString().toUpperCase();
                  } else if (rawVal is String) {
                    signal = rawVal.toUpperCase();
                  }
                  final isBullish = signal == 'BUY';
                  final isBearish = signal == 'SELL';
                  final chipColor = isBullish
                      ? Colors.green
                      : (isBearish ? Colors.red : Colors.grey);

                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: chipColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: chipColor.withValues(alpha: 0.3),
                      ),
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
                          TradeExecutionDetailSheet.formatIndicatorName(
                            entry.key,
                          ),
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
            ],
          ],

          // Order & Contract Parameters Card
          const SizedBox(height: 16),
          _buildSectionHeader(
            context,
            'Order & Contract Details',
            Icons.receipt_long_outlined,
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color:
                  colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.4),
              ),
            ),
            child: Column(
              children: [
                _buildMetricRow(context, 'Status', statusLabel),
                _buildMetricRow(context, 'Contract', symbol),
                if (yahooSymbol != null &&
                    yahooSymbol.isNotEmpty &&
                    yahooSymbol.toUpperCase() != symbol.toUpperCase())
                  _buildMetricRow(context, 'Signal Proxy', yahooSymbol),
                if (interval != null && interval.isNotEmpty)
                  _buildMetricRow(
                    context,
                    'Interval',
                    interval.toUpperCase(),
                  ),
                _buildMetricRow(context, 'Quantity', '$qty'),
                _buildMetricRow(
                  context,
                  'Multiplier',
                  '${multiplier == multiplier.roundToDouble() ? multiplier.toInt() : multiplier}x',
                ),
                if (notional != null)
                  _buildMetricRow(
                    context,
                    'Est. Notional',
                    showBalances ? currencyFmt.format(notional) : '\$••••',
                  ),
                _buildMetricRow(
                  context,
                  'Mode',
                  isPaper ? 'Paper (Simulated)' : 'Live Brokerage',
                ),
                if (macroRiskOff)
                  _buildMetricRow(
                    context,
                    'Macro Risk-Off',
                    'Size / Gate Applied',
                    valueColor: Colors.amber.shade700,
                  ),
                if (contractId != null && contractId.isNotEmpty) ...[
                  const Divider(height: 18),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Contract ID',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SelectableText(
                          contractId,
                          textAlign: TextAlign.end,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),

          // RiskGuard & Portfolio Safety Card (when present)
          if (assessment != null && assessment.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildSectionHeader(
              context,
              'RiskGuard & Portfolio Safety',
              Icons.shield_outlined,
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color:
                    colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (assessment['approved'] != null)
                    _buildMetricRow(
                      context,
                      'Decision',
                      assessment['approved'] == true ? 'Approved' : 'Blocked',
                      valueColor: assessment['approved'] == true
                          ? Colors.green
                          : Colors.red,
                    ),
                  if (assessment['reason'] != null)
                    _buildMetricRow(
                      context,
                      'Note',
                      assessment['reason'].toString(),
                    ),
                ],
              ),
            ),
          ],

          // Macro Economic Assessment Card (when present)
          if (macroStatus != null || macroRiskOff) ...[
            const SizedBox(height: 16),
            _buildSectionHeader(
              context,
              'Macro Economic Assessment',
              Icons.public_rounded,
            ),
            const SizedBox(height: 8),
            Builder(builder: (context) {
              final effectiveStatus =
                  macroStatus ?? (macroRiskOff ? 'RISK_OFF' : 'NEUTRAL');
              final macroColor = effectiveStatus.toUpperCase() == 'RISK_ON'
                  ? Colors.green
                  : effectiveStatus.toUpperCase() == 'RISK_OFF'
                      ? Colors.red
                      : Colors.amber.shade700;
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: macroColor.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: macroColor.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      effectiveStatus.toUpperCase() == 'RISK_ON'
                          ? Icons.trending_up
                          : effectiveStatus.toUpperCase() == 'RISK_OFF'
                              ? Icons.trending_down
                              : Icons.remove,
                      color: macroColor,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Regime: $effectiveStatus',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: macroColor,
                            ),
                          ),
                          if (macroReason != null &&
                              macroReason.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              macroReason,
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
      bottomNavigationBar: widget.isPending
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isProcessing
                            ? null
                            : () => _handleReject(provider),
                        icon: const Icon(Icons.close, size: 18),
                        label: const Text('Reject'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: BorderSide(
                            color: Colors.red.withValues(alpha: 0.5),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: (_isProcessing ||
                                provider.emergencyStopActivated ||
                                widget.service == null)
                            ? null
                            : () => _handleApprove(provider),
                        icon: _isProcessing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check, size: 18),
                        label: const Text('Approve'),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }

  Widget _buildSectionHeader(
    BuildContext context,
    String title,
    IconData icon,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 16, color: colorScheme.primary),
        const SizedBox(width: 6),
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
        ),
      ],
    );
  }

  Widget _buildMetricRow(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
