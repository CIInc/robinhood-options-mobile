import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/futures_auto_trading_provider.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/widgets/futures_approvals_widget.dart';
import 'package:robinhood_options_mobile/widgets/futures_trading_settings_widget.dart';

class FuturesAutoTradingCardWidget extends StatelessWidget {
  final User? user;
  final DocumentReference<User>? userDocRef;
  final IBrokerageService? service;
  final FirebaseAnalytics? analytics;
  final EdgeInsetsGeometry outerPadding;
  final bool disabled;
  final String? disabledReason;

  const FuturesAutoTradingCardWidget({
    super.key,
    this.user,
    this.userDocRef,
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

    return Consumer<FuturesAutoTradingProvider>(
      builder: (context, provider, child) {
        final config = provider.config;
        final isEnabled = !disabled && config.autoTradeEnabled;
        final isPaper = config.paperTradingMode;
        final statusColor = isEnabled ? Colors.green : Colors.orange;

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
                        ? statusColor.withValues(alpha: 0.5)
                        : colorScheme.outlineVariant),
                width: isEnabled ? 1.5 : 1,
              ),
            ),
            child: InkWell(
              onTap: disabled
                  ? showDisabledNotice
                  : (user == null || userDocRef == null)
                      ? null
                      : () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) =>
                                  FuturesTradingSettingsWidget(
                                user: user!,
                                userDocRef: userDocRef!,
                                service: service,
                              ),
                            ),
                          );
                        },
              borderRadius: BorderRadius.circular(20),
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
                                : statusColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            disabled
                                ? Icons.sensors_off
                                : (isEnabled
                                    ? Icons.sensors
                                    : Icons.sensors_off),
                            color: disabled ? colorScheme.outline : statusColor,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Futures Auto-Trading',
                                style: theme.textTheme.titleMedium?.copyWith(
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
                                            FuturesTradingSettingsWidget(
                                          user: user!,
                                          userDocRef: userDocRef!,
                                          service: service,
                                        ),
                                      ),
                                    );
                                  },
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Opacity(
                      opacity: disabled ? 0.5 : 1.0,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
                                NumberFormat.simpleCurrency().format(totalPnl),
                                Icons.insights,
                                color:
                                    totalPnl >= 0 ? Colors.green : Colors.red,
                              ),
                              _buildStat(
                                context,
                                'Contracts',
                                config.strategyConfig.contractIds.length
                                    .toString(),
                                Icons.layers,
                              ),
                            ],
                          ),
                          if (provider.pendingOrders.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: (user == null || userDocRef == null)
                                  ? null
                                  : () {
                                      Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (context) =>
                                              FuturesApprovalsWidget(
                                            user: user,
                                            userDocRef: userDocRef,
                                            service: service,
                                          ),
                                        ),
                                      );
                                    },
                              child: Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: colorScheme.tertiaryContainer
                                      .withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.pending_actions,
                                      size: 16,
                                      color: colorScheme.tertiary,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '${provider.pendingOrders.length} pending ${provider.pendingOrders.length == 1 ? 'approval' : 'approvals'}',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color:
                                              colorScheme.onTertiaryContainer,
                                        ),
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right,
                                      size: 18,
                                      color: colorScheme.onTertiaryContainer,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          if (provider.activityLog.isNotEmpty) ...[
                            const SizedBox(height: 12),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color:
                                    colorScheme.surface.withValues(alpha: 0.5),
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
          color: Colors.green.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.green.withValues(alpha: 0.5)),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.sensors, size: 14, color: Colors.green),
            SizedBox(width: 4),
            Text(
              'LIVE',
              style: TextStyle(
                color: Colors.green,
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
