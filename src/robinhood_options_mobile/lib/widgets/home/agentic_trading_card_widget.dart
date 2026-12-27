import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/widgets/agentic_trading_settings_widget.dart';
import 'package:robinhood_options_mobile/widgets/automated_trading_approvals_widget.dart';
import 'package:robinhood_options_mobile/widgets/backtesting_widget.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';

class AgenticTradingCardWidget extends StatelessWidget {
  final User? user;
  final DocumentReference<User>? userDocRef;
  final BrokerageUser? brokerageUser;
  final IBrokerageService? service;
  final FirebaseAnalytics? analytics;
  final EdgeInsetsGeometry outerPadding;
  final bool disabled;
  final String? disabledReason;

  const AgenticTradingCardWidget({
    super.key,
    this.user,
    this.userDocRef,
    this.brokerageUser,
    this.service,
    this.analytics,
    this.outerPadding =
        const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
    this.disabled = false,
    this.disabledReason,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Consumer<AgenticTradingProvider>(
      builder: (context, provider, child) {
        final config = provider.config;
        final isEnabled = !disabled && config.autoTradeEnabled;
        final isPaper = config.paperTradingMode;

        final history = provider.autoTradeHistory;
        final today = DateTime.now();
        final todayHistory = history.where((t) {
          final timestamp = t['timestamp'];
          if (timestamp == null) return false;
          final date = timestamp is Timestamp
              ? timestamp.toDate()
              : DateTime.parse(timestamp.toString());
          return date.year == today.year &&
              date.month == today.month &&
              date.day == today.day;
        }).toList();

        double totalPnl = 0;
        for (var trade in history) {
          totalPnl += (trade['pnl'] ?? 0).toDouble();
        }

        void showDisabledNotice() {
          if (disabledReason != null) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(disabledReason!),
                duration: const Duration(seconds: 3),
              ),
            );
          }
        }

        return Padding(
          padding: outerPadding,
          child: Card(
            elevation: 0,
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(
                color: disabled
                    ? colorScheme.outlineVariant.withValues(alpha: 0.5)
                    : (isEnabled
                        ? Colors.blue.withValues(alpha: 0.5)
                        : colorScheme.outlineVariant),
                width: isEnabled ? 1.5 : 1,
              ),
            ),
            child: Column(
              children: [
                InkWell(
                  onTap: disabled
                      ? showDisabledNotice
                      : (user == null || userDocRef == null)
                          ? null
                          : () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      AgenticTradingSettingsWidget(
                                    user: user!,
                                    userDocRef: userDocRef!,
                                    service: service!,
                                  ),
                                ),
                              );
                            },
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(20)),
                  child: Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: disabled
                                    ? colorScheme.surfaceContainerHighest
                                        .withValues(alpha: 0.5)
                                    : (isEnabled ? Colors.blue : Colors.grey)
                                        .withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.auto_graph,
                                color: disabled
                                    ? colorScheme.outline
                                    : (isEnabled ? Colors.blue : Colors.grey),
                                size: 24,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Stocks Auto-Trading', //Agentic Trading
                                    style:
                                        theme.textTheme.titleMedium?.copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: disabled
                                          ? colorScheme.onSurface
                                              .withValues(alpha: 0.5)
                                          : null,
                                    ),
                                  ),
                                  Text(
                                    disabled
                                        ? (disabledReason ??
                                            'Not applicable to paper trading')
                                        : (isEnabled
                                            ? (isPaper
                                                ? 'Live Paper Trading'
                                                : 'Live Real Trading')
                                            : 'Inactive'),
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: disabled
                                          ? colorScheme.outline
                                          : (isEnabled
                                              ? (isPaper
                                                  ? Colors.blue
                                                  : Colors.green)
                                              : colorScheme.onSurfaceVariant),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (disabled)
                              Icon(Icons.block,
                                  size: 16, color: colorScheme.outline)
                            else if (provider.isAutoTrading)
                              const _AutoTradingIndicator()
                            else
                              IconButton(
                                icon: const Icon(Icons.settings_outlined),
                                onPressed: (user == null || userDocRef == null)
                                    ? null
                                    : () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (context) =>
                                                AgenticTradingSettingsWidget(
                                              user: user!,
                                              userDocRef: userDocRef!,
                                              service: service!,
                                            ),
                                          ),
                                        );
                                      },
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        if (!disabled && provider.pendingOrders.isNotEmpty) ...[
                          Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: Colors.amber.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.amber.withValues(alpha: 0.45),
                                width: 1.2,
                              ),
                            ),
                            child: InkWell(
                              onTap: (user == null || userDocRef == null)
                                  ? null
                                  : () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              AutomatedTradingApprovalsWidget(
                                            user: user,
                                            userDocRef: userDocRef,
                                            service: service,
                                            brokerageUser: brokerageUser,
                                            analytics: analytics,
                                          ),
                                        ),
                                      );
                                    },
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 10),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color:
                                            Colors.amber.withValues(alpha: 0.2),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.pending_actions,
                                        size: 18,
                                        color: Colors.amber,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${provider.pendingOrders.length} Pending Approval${provider.pendingOrders.length == 1 ? '' : 's'}',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                            ),
                                          ),
                                          Text(
                                            'Trade proposals awaiting your review',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    FilledButton.tonal(
                                      onPressed:
                                          (user == null || userDocRef == null)
                                              ? null
                                              : () {
                                                  Navigator.push(
                                                    context,
                                                    MaterialPageRoute(
                                                      builder: (context) =>
                                                          AutomatedTradingApprovalsWidget(
                                                        user: user,
                                                        userDocRef: userDocRef,
                                                        service: service,
                                                        brokerageUser:
                                                            brokerageUser,
                                                        analytics: analytics,
                                                      ),
                                                    ),
                                                  );
                                                },
                                      style: FilledButton.styleFrom(
                                        visualDensity: VisualDensity.compact,
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 12, vertical: 6),
                                      ),
                                      child: const Text('Review',
                                          style: TextStyle(fontSize: 12)),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                        Opacity(
                          opacity: disabled ? 0.5 : 1.0,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  _buildStat(
                                    context,
                                    'Trades Today',
                                    todayHistory.length.toString(),
                                    Icons.swap_horiz,
                                  ),
                                  _buildStat(
                                    context,
                                    'Total P&L',
                                    NumberFormat.simpleCurrency()
                                        .format(totalPnl),
                                    Icons.insights,
                                    color: totalPnl >= 0
                                        ? Colors.green
                                        : Colors.red,
                                  ),
                                  _buildStat(
                                    context,
                                    'Symbols',
                                    config.strategyConfig.symbolFilter.length
                                        .toString(),
                                    Icons.list,
                                  ),
                                ],
                              ),
                              if (provider.activityLog.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: colorScheme.surface
                                        .withValues(alpha: 0.5),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    provider.activityLog.first,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(height: 1),
                InkWell(
                  onTap: disabled
                      ? showDisabledNotice
                      : (user == null || userDocRef == null)
                          ? null
                          : () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => BacktestingWidget(
                                    user: user,
                                    userDocRef: userDocRef,
                                    brokerageUser: brokerageUser,
                                    service: service,
                                  ),
                                ),
                              );
                            },
                  borderRadius:
                      const BorderRadius.vertical(bottom: Radius.circular(20)),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.history,
                                size: 18,
                                color: disabled
                                    ? colorScheme.outline
                                    : colorScheme.primary),
                            const SizedBox(width: 8),
                            Text(
                              'Strategy Backtesting',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: disabled
                                    ? colorScheme.outline
                                    : colorScheme.primary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        Icon(
                          disabled ? Icons.block : Icons.chevron_right,
                          size: 18,
                          color: disabled
                              ? colorScheme.outline
                              : colorScheme.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStat(
      BuildContext context, String label, String value, IconData icon,
      {Color? color}) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 4),
            Text(
              value,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
        Text(
          label,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 10,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _AutoTradingIndicator extends StatefulWidget {
  const _AutoTradingIndicator();

  @override
  State<_AutoTradingIndicator> createState() => _AutoTradingIndicatorState();
}

class _AutoTradingIndicatorState extends State<_AutoTradingIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    )..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.4, end: 1.0).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _animation,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.blue.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.blue.withValues(alpha: 0.5)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sensors, size: 14, color: Colors.blue),
            SizedBox(width: 4),
            Text(
              'LIVE',
              style: TextStyle(
                color: Colors.blue,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
