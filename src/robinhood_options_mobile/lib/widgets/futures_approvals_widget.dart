import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/futures_auto_trading_provider.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/auto_trade_gate_audit_service.dart';
import 'package:robinhood_options_mobile/services/demo_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/widgets/auto_trade_gate_audit_tab.dart';
import 'package:robinhood_options_mobile/widgets/futures_proposal_detail_widget.dart';

/// Shared styled card representing a single Futures auto-trading proposal,
/// matching the Stocks Auto-Trading Pending Approvals visual design.
class FuturesPendingOrderCard extends StatelessWidget {
  final Map<String, dynamic> order;
  final bool defaultPaperMode;
  final bool emergencyStopActive;
  final VoidCallback? onReject;
  final VoidCallback? onApprove;
  final VoidCallback? onTap;

  const FuturesPendingOrderCard({
    super.key,
    required this.order,
    this.defaultPaperMode = true,
    this.emergencyStopActive = false,
    this.onReject,
    this.onApprove,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final symbol = (order['contractLabel'] ??
            order['symbol'] ??
            order['contractId'] ??
            'Contract')
        .toString();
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
    final timestamp = DateTime.tryParse(order['timestamp']?.toString() ?? '');
    final proposal = order['proposal'] as Map<String, dynamic>?;
    final reason = (order['reason'] ?? proposal?['reason'])?.toString().trim();
    final confidence = (order['confidence'] ??
        proposal?['signalStrength'] ??
        proposal?['confidence']) as num?;
    final interval = proposal?['interval']?.toString();
    final isPaper = order['isPaperMode'] == true ||
        order['paperMode'] == true ||
        defaultPaperMode;
    final isRejected =
        order['rejected'] == true || order['status'] == 'rejected';
    final confColor = confidence == null
        ? colorScheme.primary
        : (confidence >= 70
            ? Colors.green
            : (confidence >= 50 ? Colors.amber.shade700 : Colors.red));

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest
                .withValues(alpha: isRejected ? 0.18 : 0.3),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isRejected
                  ? colorScheme.error.withValues(alpha: 0.35)
                  : colorScheme.outline.withValues(alpha: 0.15),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: actionColor.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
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
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              symbol,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: (isPaper ? Colors.blue : Colors.orange)
                                  .withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(4),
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
                          if (isRejected) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    colorScheme.error.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                'REJECTED',
                                style: TextStyle(
                                  color: colorScheme.error,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (timestamp != null)
                      Text(
                        DateFormat.jm().format(timestamp.toLocal()),
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(
                            '$qty ${qty == 1 ? 'contract' : 'contracts'} @ '
                            '${price != null ? NumberFormat.simpleCurrency().format(price) : 'MKT'}',
                            style: const TextStyle(fontSize: 14),
                          ),
                          if (yahooSymbol != null &&
                              yahooSymbol.isNotEmpty &&
                              yahooSymbol.toUpperCase() != symbol.toUpperCase())
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.4),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                yahooSymbol,
                                style: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          if (interval != null && interval.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.surfaceContainerHighest
                                    .withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                interval.toUpperCase(),
                                style: TextStyle(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (confidence != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: confColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: confColor.withValues(alpha: 0.5),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.bolt, size: 12, color: confColor),
                            const SizedBox(width: 3),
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
                if (reason != null && reason.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest
                          .withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color:
                            colorScheme.outlineVariant.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 16,
                          color: colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            reason,
                            style: TextStyle(
                              fontSize: 13,
                              color: colorScheme.onSurfaceVariant,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (onReject != null || onApprove != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onReject,
                          icon: const Icon(Icons.close, size: 16),
                          label: const Text('Reject'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.red,
                            side: BorderSide(
                              color: Colors.red.withValues(alpha: 0.5),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: emergencyStopActive ? null : onApprove,
                          icon: const Icon(Icons.check, size: 16),
                          label: const Text('Approve'),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Dedicated Pending Approvals & History sub-view for Futures Auto-Trading,
/// mirroring `AutomatedTradingApprovalsWidget` for Stocks Auto-Trading.
class FuturesApprovalsWidget extends StatefulWidget {
  final User? user;
  final DocumentReference<User>? userDocRef;
  final IBrokerageService? service;
  final int initialTabIndex;

  const FuturesApprovalsWidget({
    super.key,
    required this.user,
    required this.userDocRef,
    required this.service,
    this.initialTabIndex = 0,
  });

  @override
  State<FuturesApprovalsWidget> createState() => _FuturesApprovalsWidgetState();
}

class _FuturesApprovalsWidgetState extends State<FuturesApprovalsWidget>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  String _actionFilter = 'ALL'; // 'ALL' | 'BUY' | 'SELL'
  bool _isBatchProcessing = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 3,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 2),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<FuturesAutoTradingProvider>().loadGateDecisions();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _sorted(List<Map<String, dynamic>> source) {
    final copy = List<Map<String, dynamic>>.from(source);
    copy.sort((a, b) {
      final tA = DateTime.tryParse(a['timestamp']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final tB = DateTime.tryParse(b['timestamp']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return tB.compareTo(tA);
    });
    return copy;
  }

  Future<void> _batchAction(
    FuturesAutoTradingProvider provider,
    List<Map<String, dynamic>> orders, {
    required bool approve,
  }) async {
    if (_isBatchProcessing || orders.isEmpty) return;
    setState(() => _isBatchProcessing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (approve) {
        if (widget.service == null) return;
        final result = await provider.batchApproveOrders(
          orders: orders,
          context: context,
          brokerageService: widget.service!,
          userDocRef: widget.userDocRef,
        );
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Batch approved ${result.approvedCount}/${result.totalRequested}'
              '${result.failedCount > 0 ? ' (${result.failedCount} failed)' : ''}'
              '${result.droppedCount > 0 ? ' (${result.droppedCount} skipped)' : ''}',
            ),
          ),
        );
      } else {
        await provider.batchRejectOrders(
          orders: orders,
          userDocRef: widget.userDocRef,
        );
        if (!mounted) return;
        messenger.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Rejected ${orders.length} futures proposal${orders.length == 1 ? '' : 's'}.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isBatchProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final provider = Provider.of<FuturesAutoTradingProvider>(context);
    final pendingAll = _sorted(provider.pendingOrders);
    final pendingFiltered = pendingAll.where((order) {
      if (_actionFilter == 'ALL') return true;
      final action =
          (order['action'] ?? order['side'] ?? '').toString().toUpperCase();
      return action == _actionFilter;
    }).toList();
    final history = _sorted(provider.autoTradeHistory);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            const Flexible(
              child: Text(
                'Futures Audit Log',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: provider.config.paperTradingMode
                    ? Colors.blue.withValues(alpha: 0.15)
                    : Colors.green.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                provider.config.paperTradingMode ? 'PAPER' : 'LIVE',
                style: TextStyle(
                  color: provider.config.paperTradingMode
                      ? Colors.blue
                      : Colors.green,
                  fontWeight: FontWeight.bold,
                  fontSize: 10,
                ),
              ),
            ),
          ],
        ),
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Pending'),
                  if (pendingAll.isNotEmpty) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.tertiaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${pendingAll.length}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onTertiaryContainer,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Tab(text: 'History'),
            Tab(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Skipped'),
                  Builder(builder: (context) {
                    final isDemoMode = widget.service is DemoService;
                    final activeMode = provider.config.paperTradingMode;
                    final skippedCount = isDemoMode
                        ? AutoTradeGateAuditService.futuresDemoDecisions()
                            .where((d) => !d.passed)
                            .length
                        : provider.gateDecisions
                            .where((d) =>
                                !d.passed &&
                                (d.isPaperMode == null ||
                                    d.isPaperMode == activeMode))
                            .length;
                    if (skippedCount == 0) return const SizedBox.shrink();
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.secondaryContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$skippedCount',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: colorScheme.onSecondaryContainer,
                            ),
                          ),
                        ),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildPendingTab(
            context,
            provider,
            pendingFiltered,
          ),
          _buildHistoryTab(context, provider, history),
          AutoTradeGateAuditTab(
            decisions: widget.service is DemoService
                ? const []
                : provider.gateDecisions,
            sampleDecisions: AutoTradeGateAuditService.futuresDemoDecisions(),
            searchHint: 'Filter by contract (e.g. /ESH27, CYCLE)',
            useSampleDataWhenEmpty: widget.service is DemoService,
            paperModeFilter: provider.config.paperTradingMode,
            hideBalances: !Provider.of<AccountStore>(context).showBalances,
            onClear: provider.clearGateDecisions,
            onRefresh: () => provider.loadGateDecisions(force: true),
            onAdjustGate: (category) {
              if (Navigator.canPop(context)) {
                Navigator.pop(context, category);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPendingTab(
    BuildContext context,
    FuturesAutoTradingProvider provider,
    List<Map<String, dynamic>> orders,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (provider.emergencyStopActivated)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Emergency stop is active. Pending orders cannot be approved.',
              style: TextStyle(
                color: colorScheme.onErrorContainer,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final filter in const ['ALL', 'BUY', 'SELL'])
              ChoiceChip(
                label: Text(filter),
                selected: _actionFilter == filter,
                onSelected: (_) => setState(() => _actionFilter = filter),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
        if (orders.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isBatchProcessing
                      ? null
                      : () => _batchAction(provider, orders, approve: false),
                  icon: const Icon(Icons.close, size: 16),
                  label: Text('Reject All (${orders.length})'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  onPressed:
                      (_isBatchProcessing || provider.emergencyStopActivated)
                          ? null
                          : () => _batchAction(provider, orders, approve: true),
                  icon: const Icon(Icons.done_all, size: 16),
                  label: Text('Approve All (${orders.length})'),
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.green,
                    foregroundColor: Colors.white,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (orders.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 48),
            child: Column(
              children: [
                Icon(
                  Icons.check_circle_outline,
                  size: 48,
                  color: colorScheme.outline,
                ),
                const SizedBox(height: 12),
                Text(
                  'No pending futures proposals',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'New proposals waiting for review will appear here.',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.outline,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        else
          ...orders.map(
            (order) => FuturesPendingOrderCard(
              order: order,
              defaultPaperMode: provider.config.paperTradingMode,
              emergencyStopActive: provider.emergencyStopActivated,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => FuturesProposalDetailWidget(
                    order: order,
                    userDocRef: widget.userDocRef,
                    service: widget.service,
                    isPending: true,
                    defaultPaperMode: provider.config.paperTradingMode,
                  ),
                ),
              ),
              onReject: _isBatchProcessing
                  ? null
                  : () => provider.rejectPendingOrder(order, widget.userDocRef),
              onApprove: (_isBatchProcessing || widget.service == null)
                  ? null
                  : () => provider.approvePendingOrder(
                        order: order,
                        context: context,
                        brokerageService: widget.service!,
                        userDocRef: widget.userDocRef,
                      ),
            ),
          ),
      ],
    );
  }

  Widget _buildHistoryTab(
    BuildContext context,
    FuturesAutoTradingProvider provider,
    List<Map<String, dynamic>> history,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    if (history.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history, size: 48, color: colorScheme.outline),
              const SizedBox(height: 12),
              Text(
                'No futures trade history yet',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: history.length,
      itemBuilder: (context, index) {
        final item = history[index];
        return FuturesPendingOrderCard(
          order: item,
          defaultPaperMode: provider.config.paperTradingMode,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FuturesProposalDetailWidget(
                order: item,
                userDocRef: widget.userDocRef,
                service: widget.service,
                isPending: false,
                defaultPaperMode: provider.config.paperTradingMode,
              ),
            ),
          ),
        );
      },
    );
  }
}
