import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/services/rebalance_order_planner_service.dart';

/// Interactive dry-run staging sheet for reviewing and sequentially executing
/// multi-account rebalancing orders with per-order toggles and safety gates.
class RebalanceExecutionSheet extends StatefulWidget {
  final List<RebalanceHoldingInput> holdings;
  final Map<String, double> targetWeights;
  final double availableCash;
  final bool disableNavigation;
  final bool isCircuitBreakerLocked;
  final bool isAuthenticated;
  final Future<bool> Function(RebalanceOrderInstruction order)? onSubmitOrder;
  final Duration staggerDelay;

  const RebalanceExecutionSheet({
    super.key,
    required this.holdings,
    required this.targetWeights,
    required this.availableCash,
    this.disableNavigation = false,
    this.isCircuitBreakerLocked = false,
    this.isAuthenticated = true,
    this.onSubmitOrder,
    this.staggerDelay = const Duration(milliseconds: 350),
  });

  static Future<void> show(
    BuildContext context, {
    required List<RebalanceHoldingInput> holdings,
    required Map<String, double> targetWeights,
    required double availableCash,
    bool disableNavigation = false,
    bool isCircuitBreakerLocked = false,
    bool isAuthenticated = true,
    Future<bool> Function(RebalanceOrderInstruction order)? onSubmitOrder,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.88,
        child: RebalanceExecutionSheet(
          holdings: holdings,
          targetWeights: targetWeights,
          availableCash: availableCash,
          disableNavigation: disableNavigation,
          isCircuitBreakerLocked: isCircuitBreakerLocked,
          isAuthenticated: isAuthenticated,
          onSubmitOrder: onSubmitOrder,
        ),
      ),
    );
  }

  @override
  State<RebalanceExecutionSheet> createState() =>
      _RebalanceExecutionSheetState();
}

class _RebalanceExecutionSheetState extends State<RebalanceExecutionSheet> {
  static const String _maskedValue = r'$••••';

  double _minTradeDollars = 25.0;
  double _cashReservePercent = 0.05;
  final Set<String> _excludedOrderIds = {};
  final Map<String, RebalanceOrderStatus> _statuses = {};
  bool _isExecuting = false;

  bool _getShowBalances(BuildContext context) {
    try {
      return Provider.of<AccountStore>(context).showBalances;
    } catch (_) {
      // Fail closed outside an AccountStore scope.
      return false;
    }
  }

  String _fmtCurrency(double value, bool showBalances) =>
      showBalances ? formatCurrency.format(value) : _maskedValue;

  RebalanceOrderPlan _buildPlan() {
    return RebalanceOrderPlannerService.plan(
      holdings: widget.holdings,
      targetWeights: widget.targetWeights,
      availableCash: widget.availableCash,
      constraints: RebalanceConstraints(
        minTradeDollars: _minTradeDollars,
        cashReservePercent: _cashReservePercent,
      ),
    );
  }

  bool get _executionBlocked =>
      widget.disableNavigation ||
      !widget.isAuthenticated ||
      widget.isCircuitBreakerLocked;

  String? get _blockedReason {
    if (widget.disableNavigation) {
      return 'Order placement is disabled in Aggregate view. Switch to an individual account to execute.';
    }
    if (!widget.isAuthenticated) {
      return 'Sign in to an eligible brokerage account before executing orders.';
    }
    if (widget.isCircuitBreakerLocked) {
      return 'Execution paused by Risk Circuit Breaker lockout.';
    }
    return null;
  }

  Future<void> _executeSelected(RebalanceOrderPlan plan) async {
    if (_executionBlocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_blockedReason ?? 'Execution blocked.')),
      );
      return;
    }
    final submitFn = widget.onSubmitOrder;
    if (submitFn == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Dry-run preview only — no broker executor attached.'),
        ),
      );
      return;
    }

    final included = plan.orders
        .map((o) => o.id)
        .where((id) => !_excludedOrderIds.contains(id))
        .toSet();
    if (included.isEmpty) return;

    setState(() {
      _isExecuting = true;
      _statuses.clear();
    });

    await RebalanceOrderPlannerService.executeSequential(
      orders: plan.orders,
      includedOrderIds: included,
      submitOrder: submitFn,
      staggerDelay: widget.staggerDelay,
      onStatusChanged: (id, status, _) {
        if (!mounted) return;
        setState(() => _statuses[id] = status);
      },
    );

    if (mounted) {
      setState(() => _isExecuting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showBalances = _getShowBalances(context);
    final plan = _buildPlan();
    final includedCount =
        plan.orders.where((o) => !_excludedOrderIds.contains(o.id)).length;
    final grouped = plan.ordersByAccount;

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Icon(Icons.playlist_add_check_outlined,
                    color: theme.colorScheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Stage Rebalance Orders',
                        style: theme.textTheme.titleLarge,
                      ),
                      Text(
                        'Dry-run preview · Sell-first with HIFO lots',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_blockedReason != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Icon(Icons.block_outlined,
                      size: 18, color: theme.colorScheme.onErrorContainer),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _blockedReason!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _constraintChip(
                  context,
                  label: 'Min trade: \$${_minTradeDollars.toInt()}',
                  onTap: _isExecuting
                      ? null
                      : () => setState(() {
                            _minTradeDollars = _minTradeDollars == 25
                                ? 100
                                : (_minTradeDollars == 100 ? 250 : 25);
                          }),
                ),
                _constraintChip(
                  context,
                  label:
                      'Cash reserve: ${(_cashReservePercent * 100).toInt()}%',
                  onTap: _isExecuting
                      ? null
                      : () => setState(() {
                            _cashReservePercent = _cashReservePercent == 0.05
                                ? 0.10
                                : (_cashReservePercent == 0.10 ? 0.0 : 0.05);
                          }),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: _summaryPill(
                    context,
                    'Sells',
                    _fmtCurrency(plan.totalSellNotional, showBalances),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _summaryPill(
                    context,
                    'Buys',
                    _fmtCurrency(plan.totalBuyNotional, showBalances),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _summaryPill(
                    context,
                    'Reserve',
                    _fmtCurrency(plan.targetCashReserve, showBalances),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 16),
          Expanded(
            child: plan.orders.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        'No orders meet current thresholds and cash reserve constraints.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    children: [
                      for (final entry in grouped.entries) ...[
                        Padding(
                          padding: const EdgeInsets.only(top: 6, bottom: 4),
                          child: Text(
                            entry.key,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ),
                        for (final order in entry.value)
                          _orderRow(context, order, showBalances),
                      ],
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: _isExecuting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check_circle_outline),
                label: Text(
                  _isExecuting
                      ? 'Submitting sequentially...'
                      : 'Review & Execute $includedCount Order${includedCount == 1 ? '' : 's'}',
                ),
                onPressed: (_isExecuting || includedCount == 0)
                    ? null
                    : () => _executeSelected(plan),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _constraintChip(
    BuildContext context, {
    required String label,
    VoidCallback? onTap,
  }) {
    return ActionChip(
      label: Text(label),
      avatar: const Icon(Icons.tune, size: 16),
      onPressed: onTap,
    );
  }

  Widget _summaryPill(BuildContext context, String label, String value) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '$label: $value',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _orderRow(
    BuildContext context,
    RebalanceOrderInstruction order,
    bool showBalances,
  ) {
    final theme = Theme.of(context);
    final isIncluded = !_excludedOrderIds.contains(order.id);
    final status = _statuses[order.id];
    final isBuy = order.side == RebalanceOrderSide.buy;
    final sideColor = isBuy
        ? (theme.brightness == Brightness.dark
            ? Colors.green.shade300
            : Colors.green.shade700)
        : (theme.brightness == Brightness.dark
            ? Colors.red.shade300
            : theme.colorScheme.error);
    final notionalText = _fmtCurrency(order.estimatedNotional, showBalances);

    final submittedColor = theme.brightness == Brightness.dark
        ? Colors.green.shade300
        : Colors.green.shade700;

    return CheckboxListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      dense: true,
      value: isIncluded,
      onChanged: _isExecuting
          ? null
          : (val) => setState(() {
                if (val == true) {
                  _excludedOrderIds.remove(order.id);
                } else {
                  _excludedOrderIds.add(order.id);
                }
              }),
      title: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: sideColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              order.side.label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: sideColor,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          Text(
            '${order.quantity} ${order.symbol}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (order.taxLotNote != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: theme.colorScheme.secondaryContainer,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                order.taxLotNote!,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  color: theme.colorScheme.onSecondaryContainer,
                ),
              ),
            ),
        ],
      ),
      subtitle: Text(
        showBalances
            ? 'Limit ${formatCurrency.format(order.limitPrice)} · Est. $notionalText'
            : 'Est. $notionalText',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall,
      ),
      secondary: status != null
          ? Text(
              status.label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: status == RebalanceOrderStatus.submitted
                    ? submittedColor
                    : (status == RebalanceOrderStatus.failed ||
                            status == RebalanceOrderStatus.aborted
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurfaceVariant),
              ),
            )
          : null,
    );
  }
}
