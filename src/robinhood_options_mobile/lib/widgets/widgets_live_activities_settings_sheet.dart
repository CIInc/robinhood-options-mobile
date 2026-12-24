import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/live_activity_models.dart';
import 'package:robinhood_options_mobile/services/home_widget_service.dart';
import 'package:robinhood_options_mobile/services/live_activity_service.dart';

/// Compact diagnostics and controls sheet for Home Screen Widgets and
/// iOS Live Activities / Dynamic Island sessions.
class WidgetsLiveActivitiesSettingsSheet extends StatefulWidget {
  final bool showBalances;
  final Future<void> Function()? onRefreshWidgets;

  const WidgetsLiveActivitiesSettingsSheet({
    super.key,
    required this.showBalances,
    this.onRefreshWidgets,
  });

  static Future<void> show(
    BuildContext context, {
    required bool showBalances,
    Future<void> Function()? onRefreshWidgets,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => WidgetsLiveActivitiesSettingsSheet(
        showBalances: showBalances,
        onRefreshWidgets: onRefreshWidgets,
      ),
    );
  }

  @override
  State<WidgetsLiveActivitiesSettingsSheet> createState() =>
      _WidgetsLiveActivitiesSettingsSheetState();
}

class _WidgetsLiveActivitiesSettingsSheetState
    extends State<WidgetsLiveActivitiesSettingsSheet> {
  DateTime? _snoozeUntil;
  bool _loading = true;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _loadSnooze();
  }

  Future<void> _loadSnooze() async {
    try {
      final until = await HomeWidgetService.readTrailingStopSnoozeUntil();
      if (!mounted) return;
      setState(() {
        _snoozeUntil = until;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _snoozeUntil = null;
        _loading = false;
      });
    }
  }

  Future<void> _clearSnooze() async {
    await HomeWidgetService.clearTrailingStopSnooze();
    if (!mounted) return;
    setState(() => _snoozeUntil = null);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Trailing-stop alert snooze cleared')),
    );
  }

  Future<void> _refreshWidgets() async {
    setState(() => _refreshing = true);
    try {
      await HomeWidgetService.syncMarketStatus();
      await HomeWidgetService.syncPrivacyMode(
          showBalances: widget.showBalances);
      await widget.onRefreshWidgets?.call();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Home widgets refreshed')),
      );
    } finally {
      if (mounted) {
        setState(() => _refreshing = false);
      }
    }
  }

  String _kindLabel(LiveActivitySessionKind kind) {
    return switch (kind) {
      LiveActivitySessionKind.manualOption => 'Option',
      LiveActivitySessionKind.autoTradeAtrStop => 'ATR Stop',
      LiveActivitySessionKind.zeroDteCountdown => '0DTE',
      LiveActivitySessionKind.pendingApproval => 'Approval',
      LiveActivitySessionKind.comboSpread => 'Spread',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final marketStatus = HomeWidgetService.computeMarketStatus();
    final privacyLabel =
        widget.showBalances ? 'Visible (Full Dollars)' : 'Hidden (%-Only)';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        child: ValueListenableBuilder<Map<String, OptionLiveActivitySession>>(
          valueListenable: LiveActivityService.instance.activeSessionsNotifier,
          builder: (context, sessionsMap, _) {
            final sessions = sessionsMap.values.toList();
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Widgets & Live Activities',
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(
                      avatar: Icon(
                        widget.showBalances
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 16,
                      ),
                      label: Text('Privacy: $privacyLabel'),
                    ),
                    Chip(
                      avatar: const Icon(Icons.schedule, size: 16),
                      label: Text('Market: ${marketStatus.label}'),
                    ),
                  ],
                ),
                if (!_loading && _snoozeUntil != null) ...[
                  const SizedBox(height: 10),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.snooze),
                    title: const Text('Trailing-stop alerts snoozed'),
                    subtitle: Text(
                      'Until ${TimeOfDay.fromDateTime(_snoozeUntil!.toLocal()).format(context)}',
                    ),
                    trailing: TextButton(
                      onPressed: _clearSnooze,
                      child: const Text('Clear Snooze'),
                    ),
                  ),
                ],
                const Divider(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Active Live Activities (${sessions.length})',
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    if (sessions.isNotEmpty)
                      TextButton(
                        onPressed: () async {
                          await LiveActivityService.instance.endAllActivities();
                        },
                        child: const Text('End All'),
                      ),
                  ],
                ),
                if (sessions.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'No active Lock Screen or Dynamic Island sessions.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: sessions.length,
                      itemBuilder: (context, index) {
                        final session = sessions[index];
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            '${session.symbol} · ${_kindLabel(session.sessionKind)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: Text(
                            session.statusText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: TextButton(
                            onPressed: () async {
                              await LiveActivityService.instance
                                  .endOptionPositionActivity(
                                      session.positionId);
                            },
                            child: const Text('End'),
                          ),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _refreshing ? null : _refreshWidgets,
                  icon: _refreshing
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh),
                  label: const Text('Refresh All Widgets'),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
