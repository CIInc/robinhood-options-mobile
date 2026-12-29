import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/futures_auto_trading_provider.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';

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
    final order = widget.order;
    final proposal = order['proposal'] as Map<String, dynamic>?;
    final assessment = order['assessment'] as Map<String, dynamic>?;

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
                  '${price != null ? currencyFmt.format(price) : 'Market'}',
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
                    currencyFmt.format(notional),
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

          // RiskGuard / Assessment Card (when present)
          if (assessment != null && assessment.isNotEmpty) ...[
            const SizedBox(height: 16),
            _buildSectionHeader(
              context,
              'RiskGuard Assessment',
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
