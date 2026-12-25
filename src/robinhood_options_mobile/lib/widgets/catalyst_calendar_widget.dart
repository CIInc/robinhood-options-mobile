import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/services/catalyst_calendar_service.dart';

/// Callback invoked when the user taps `Roll Ahead of Ex-Div` or
/// `Defense Playbook` on a catalyst event.
typedef CatalystActionCallback = void Function(CatalystCalendarEvent event);

/// Unified Ex-Dividend, Earnings Blackout & Short-Option Assignment Calendar
/// screen showing a chronological, filterable on-device catalyst timeline.
class CatalystCalendarWidget extends StatefulWidget {
  final List<CatalystCalendarEvent> events;
  final List<CatalystCalendarEvent>? allExpirationEvents;
  final bool? showBalances;
  final bool disableNavigation;
  final CatalystActionCallback? onEventAction;
  final String title;

  const CatalystCalendarWidget({
    super.key,
    required this.events,
    this.allExpirationEvents,
    this.showBalances,
    this.disableNavigation = false,
    this.onEventAction,
    this.title = 'Catalyst Calendar',
  });

  @override
  State<CatalystCalendarWidget> createState() => _CatalystCalendarWidgetState();
}

class _CatalystCalendarWidgetState extends State<CatalystCalendarWidget> {
  CatalystEventKind? _selectedFilter;
  bool _showAllExpirations = false;

  @override
  void initState() {
    super.initState();
    // Automatically show all expirations when there are no urgent <= 3 DTE
    // catalysts so users with longer-dated positions see them immediately.
    if (widget.events.isEmpty &&
        widget.allExpirationEvents != null &&
        widget.allExpirationEvents!.isNotEmpty) {
      _showAllExpirations = true;
    }
  }

  bool _resolveShowBalances(BuildContext context) {
    if (widget.showBalances != null) return widget.showBalances!;
    final accountStore = Provider.of<AccountStore?>(context);
    return accountStore?.showBalances ?? true;
  }

  bool _isAggregateBlocked(BuildContext context) {
    if (widget.disableNavigation) return true;
    final userStore = Provider.of<BrokerageUserStore?>(context, listen: false);
    return userStore?.aggregateAllAccounts ?? false;
  }

  void _handleAction(BuildContext context, CatalystCalendarEvent event) {
    if (_isAggregateBlocked(context)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Switch to a single brokerage account to roll or defend positions.',
          ),
        ),
      );
      return;
    }
    widget.onEventAction?.call(event);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showBalances = _resolveShowBalances(context);
    final activeEvents =
        (_showAllExpirations && widget.allExpirationEvents != null)
            ? widget.allExpirationEvents!
            : widget.events;
    final filtered =
        CatalystCalendarService.filterByKind(activeEvents, _selectedFilter);

    final grouped = <DateTime, List<CatalystCalendarEvent>>{};
    for (final event in filtered) {
      final day = DateTime(event.date.year, event.date.month, event.date.day);
      grouped.putIfAbsent(day, () => []).add(event);
    }
    final sortedDays = grouped.keys.toList()..sort();

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                _filterChip(context, 'All', null),
                const SizedBox(width: 8),
                _filterChip(context, 'Ex-Div', CatalystEventKind.exDividend),
                const SizedBox(width: 8),
                _filterChip(
                    context, 'Earnings', CatalystEventKind.earningsBlackout),
                const SizedBox(width: 8),
                _filterChip(
                  context,
                  'Assignment',
                  CatalystEventKind.shortOptionAssignment,
                ),
                if (widget.allExpirationEvents != null) ...[
                  const SizedBox(width: 8),
                  FilterChip(
                    label: const Text('All Expirations'),
                    selected: _showAllExpirations,
                    showCheckmark: false,
                    selectedColor: theme.colorScheme.secondaryContainer,
                    labelStyle: TextStyle(
                      color: _showAllExpirations
                          ? theme.colorScheme.onSecondaryContainer
                          : theme.colorScheme.onSurface,
                      fontWeight: _showAllExpirations
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                    onSelected: (selected) {
                      setState(() {
                        _showAllExpirations = selected;
                      });
                    },
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.event_available_outlined,
                            size: 48,
                            color: theme.colorScheme.primary
                                .withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No upcoming catalysts',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Ex-dividend dates, earnings blackouts, and <= 3 DTE '
                            'short-option expirations will appear here.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: sortedDays.length,
                    itemBuilder: (context, index) {
                      final day = sortedDays[index];
                      final dayEvents = grouped[day]!;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 12, bottom: 8),
                            child: Row(
                              children: [
                                Text(
                                  DateFormat.MMMEd().format(day),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Divider(
                                    color: theme.colorScheme.outlineVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ...dayEvents.map(
                            (event) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: _CatalystEventCard(
                                event: event,
                                showBalances: showBalances,
                                onAction: event.actionLabel != null
                                    ? () => _handleAction(context, event)
                                    : null,
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(
    BuildContext context,
    String label,
    CatalystEventKind? kind,
  ) {
    final isSelected = _selectedFilter == kind;
    final theme = Theme.of(context);
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      showCheckmark: false,
      selectedColor: theme.colorScheme.primaryContainer,
      labelStyle: TextStyle(
        color: isSelected
            ? theme.colorScheme.onPrimaryContainer
            : theme.colorScheme.onSurface,
        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
      ),
      onSelected: (_) {
        setState(() {
          _selectedFilter = kind;
        });
      },
    );
  }
}

class _CatalystEventCard extends StatelessWidget {
  final CatalystCalendarEvent event;
  final bool showBalances;
  final VoidCallback? onAction;

  const _CatalystEventCard({
    required this.event,
    required this.showBalances,
    this.onAction,
  });

  Color _accentColor(ThemeData theme) {
    switch (event.severity) {
      case CatalystSeverity.critical:
        return theme.colorScheme.error;
      case CatalystSeverity.warning:
        return Colors.orange;
      case CatalystSeverity.info:
        return theme.colorScheme.primary;
    }
  }

  IconData _icon() {
    switch (event.kind) {
      case CatalystEventKind.exDividend:
        return Icons.payments_outlined;
      case CatalystEventKind.earningsBlackout:
        return Icons.event_busy_outlined;
      case CatalystEventKind.shortOptionAssignment:
        return Icons.assignment_late_outlined;
      case CatalystEventKind.pinCliff:
        return Icons.warning_amber_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = _accentColor(theme);
    final impactText = event.formattedImpact(showBalances: showBalances);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              label: event.semanticsLabel(showBalances: showBalances),
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(_icon(), size: 18, color: accent),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              event.title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              event.subtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _badge(theme, event.kindLabel, accent),
                      _badge(
                        theme,
                        event.countdownLabel,
                        theme.colorScheme.onSurfaceVariant,
                      ),
                      if (impactText != null)
                        _badge(
                          theme,
                          impactText,
                          showBalances
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (event.actionLabel != null && onAction != null) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: onAction,
                  icon: const Icon(Icons.shield_outlined, size: 16),
                  label: Text(
                    event.actionLabel!,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _badge(ThemeData theme, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
