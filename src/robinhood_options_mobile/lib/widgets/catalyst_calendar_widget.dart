import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/services/catalyst_calendar_service.dart';

Color _catalystKindColor(ThemeData theme, CatalystEventKind kind) {
  final isDark = theme.brightness == Brightness.dark;
  switch (kind) {
    case CatalystEventKind.exDividend:
      return isDark ? Colors.green.shade400 : Colors.green.shade700;
    case CatalystEventKind.dividendPayable:
      return isDark ? Colors.teal.shade300 : Colors.teal.shade700;
    case CatalystEventKind.earningsBlackout:
      return isDark ? Colors.amber.shade400 : Colors.amber.shade800;
    case CatalystEventKind.shortOptionAssignment:
      return theme.colorScheme.error;
    case CatalystEventKind.pinCliff:
      return isDark ? Colors.deepOrange.shade300 : Colors.deepOrange.shade700;
    case CatalystEventKind.futuresExpiration:
      return isDark ? Colors.purple.shade300 : Colors.purple.shade700;
    case CatalystEventKind.macroCatalyst:
      return isDark ? Colors.lightBlue.shade300 : Colors.blue.shade700;
  }
}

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
  final CatalystActionCallback? onEventTap;
  final String title;

  const CatalystCalendarWidget({
    super.key,
    required this.events,
    this.allExpirationEvents,
    this.showBalances,
    this.disableNavigation = false,
    this.onEventAction,
    this.onEventTap,
    this.title = 'Catalyst Calendar',
  });

  @override
  State<CatalystCalendarWidget> createState() => _CatalystCalendarWidgetState();
}

class _CatalystCalendarWidgetState extends State<CatalystCalendarWidget> {
  CatalystEventKind? _selectedFilter;
  bool _showAllExpirations = false;
  bool _showCalendarView = true;
  DateTime? _visibleMonth;
  DateTime? _selectedDay;

  @override
  void initState() {
    super.initState();
    // Automatically show all expirations when there are no urgent <= 3 DTE
    // position catalysts (ignoring deterministic macro dates) so users with
    // longer-dated positions see them immediately.
    final hasPositionCatalysts =
        widget.events.any((e) => e.kind != CatalystEventKind.macroCatalyst);
    if (!hasPositionCatalysts &&
        widget.allExpirationEvents != null &&
        widget.allExpirationEvents!.isNotEmpty) {
      _showAllExpirations = true;
    }
    final initialEvents =
        (_showAllExpirations && widget.allExpirationEvents != null)
            ? widget.allExpirationEvents!
            : widget.events;
    final anchor =
        initialEvents.isNotEmpty ? initialEvents.first.date : DateTime.now();
    _visibleMonth = DateTime(anchor.year, anchor.month, 1);
  }

  DateTime _currentMonth(List<CatalystCalendarEvent> activeEvents) {
    if (_visibleMonth != null) return _visibleMonth!;
    final anchor =
        activeEvents.isNotEmpty ? activeEvents.first.date : DateTime.now();
    return DateTime(anchor.year, anchor.month, 1);
  }

  void _shiftMonth(int delta, List<CatalystCalendarEvent> activeEvents) {
    final current = _currentMonth(activeEvents);
    setState(() {
      _visibleMonth = DateTime(current.year, current.month + delta, 1);
      _selectedDay = null;
    });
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

  void _handleEventTap(BuildContext context, CatalystCalendarEvent event) {
    if (event.kind == CatalystEventKind.macroCatalyst) {
      _showMacroDetailSheet(context, event);
      return;
    }
    if (widget.onEventTap != null) {
      widget.onEventTap!(event);
      return;
    }
    if (event.actionLabel != null && widget.onEventAction != null) {
      _handleAction(context, event);
    }
  }

  bool _canTapEvent(CatalystCalendarEvent event) {
    if (event.kind == CatalystEventKind.macroCatalyst) return true;
    if (widget.onEventTap != null) return true;
    return event.actionLabel != null && widget.onEventAction != null;
  }

  void _showMacroDetailSheet(
    BuildContext context,
    CatalystCalendarEvent event,
  ) {
    final theme = Theme.of(context);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _catalystKindColor(theme, event.kind)
                          .withValues(alpha: 0.12),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.public_outlined,
                      size: 20,
                      color: _catalystKindColor(theme, event.kind),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          event.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${DateFormat.yMMMEd().format(event.date)} · ${event.countdownLabel}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                event.subtitle,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Text(
                'Tier-1 macro releases can widen options implied volatility and '
                'move index futures around the event window.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showBalances = _resolveShowBalances(context);
    final activeEvents = _showCalendarView
        ? (widget.allExpirationEvents ?? widget.events)
        : ((_showAllExpirations && widget.allExpirationEvents != null)
            ? widget.allExpirationEvents!
            : widget.events);
    final filtered =
        CatalystCalendarService.filterByKind(activeEvents, _selectedFilter);
    final visibleMonth = _currentMonth(activeEvents);

    final grouped = <DateTime, List<CatalystCalendarEvent>>{};
    for (final event in filtered) {
      final day = DateTime(event.date.year, event.date.month, event.date.day);
      grouped.putIfAbsent(day, () => []).add(event);
    }
    final List<DateTime> visibleDays;
    if (_showCalendarView) {
      if (_selectedDay != null) {
        visibleDays = grouped.containsKey(_selectedDay)
            ? <DateTime>[_selectedDay!]
            : <DateTime>[];
      } else {
        visibleDays = grouped.keys
            .where((d) =>
                d.year == visibleMonth.year && d.month == visibleMonth.month)
            .toList()
          ..sort();
      }
    } else {
      visibleDays = grouped.keys.toList()..sort();
    }

    CatalystCalendarEvent? nextPositionEvent;
    if (_showCalendarView && _selectedDay == null) {
      final monthHasPositionEvent = visibleDays.any(
        (d) =>
            grouped[d]!.any((e) => e.kind != CatalystEventKind.macroCatalyst),
      );
      if (!monthHasPositionEvent) {
        final nextMonthStart =
            DateTime(visibleMonth.year, visibleMonth.month + 1, 1);
        for (final event in filtered) {
          if (event.kind != CatalystEventKind.macroCatalyst &&
              !event.date.isBefore(nextMonthStart)) {
            nextPositionEvent = event;
            break;
          }
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          IconButton(
            tooltip: _showCalendarView ? 'List View' : 'Calendar View',
            icon: Icon(
              _showCalendarView
                  ? Icons.view_agenda_outlined
                  : Icons.calendar_view_month_outlined,
            ),
            onPressed: () {
              setState(() {
                _showCalendarView = !_showCalendarView;
                if (!_showCalendarView) {
                  _selectedDay = null;
                }
              });
            },
          ),
        ],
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
                const SizedBox(width: 8),
                _filterChip(context, 'Macro', CatalystEventKind.macroCatalyst),
                if (!_showCalendarView &&
                    widget.allExpirationEvents != null) ...[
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
                        _selectedDay = null;
                      });
                    },
                  ),
                ],
              ],
            ),
          ),
          if (_showCalendarView) ...[
            _buildMonthCalendar(context, grouped, activeEvents),
            if (_selectedDay != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Text(
                      DateFormat.MMMEd().format(_selectedDay!),
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => setState(() => _selectedDay = null),
                      child: const Text('Show all dates'),
                    ),
                  ],
                ),
              )
            else if (nextPositionEvent != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () {
                      final target = nextPositionEvent!.date;
                      setState(() {
                        _visibleMonth = DateTime(target.year, target.month, 1);
                        _selectedDay = null;
                      });
                    },
                    icon: const Icon(Icons.arrow_forward, size: 16),
                    iconAlignment: IconAlignment.end,
                    label: Text(
                      'Next position event: ${DateFormat.MMMd().format(nextPositionEvent.date)}',
                    ),
                  ),
                ),
              ),
          ],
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
                : visibleDays.isEmpty
                    ? Center(
                        child: Text(
                          'No catalysts on this date',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                        itemCount: visibleDays.length,
                        itemBuilder: (context, index) {
                          final day = visibleDays[index];
                          final dayEvents = grouped[day]!;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding:
                                    const EdgeInsets.only(top: 12, bottom: 8),
                                child: Row(
                                  children: [
                                    Text(
                                      DateFormat.MMMEd().format(day),
                                      style:
                                          theme.textTheme.titleSmall?.copyWith(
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
                                    onTap: _canTapEvent(event)
                                        ? () => _handleEventTap(context, event)
                                        : null,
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

  Widget _buildMonthCalendar(
    BuildContext context,
    Map<DateTime, List<CatalystCalendarEvent>> grouped,
    List<CatalystCalendarEvent> activeEvents,
  ) {
    final theme = Theme.of(context);
    final month = _currentMonth(activeEvents);
    final firstDay = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks = firstDay.weekday % 7; // Sunday = 0
    final totalCells = leadingBlanks + daysInMonth;
    final rowCount = (totalCells / 7).ceil();
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    const weekdays = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];

    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left, size: 20),
                  tooltip: 'Previous month',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _shiftMonth(-1, activeEvents),
                ),
                Expanded(
                  child: Text(
                    DateFormat.yMMMM().format(month),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right, size: 20),
                  tooltip: 'Next month',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _shiftMonth(1, activeEvents),
                ),
              ],
            ),
            Row(
              children: weekdays
                  .map(
                    (d) => Expanded(
                      child: Text(
                        d,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 4),
            for (var row = 0; row < rowCount; row++)
              Row(
                children: [
                  for (var col = 0; col < 7; col++)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final cellIndex = row * 7 + col;
                          final dayNum = cellIndex - leadingBlanks + 1;
                          if (dayNum < 1 || dayNum > daysInMonth) {
                            return const SizedBox(height: 36);
                          }
                          final dayDate = DateTime(
                            month.year,
                            month.month,
                            dayNum,
                          );
                          final dayEvents = grouped[dayDate] ?? const [];
                          final isSelected = _selectedDay == dayDate;
                          final isToday = dayDate == todayOnly;

                          return InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              setState(() {
                                _selectedDay = isSelected ? null : dayDate;
                              });
                            },
                            child: Container(
                              height: 36,
                              margin: const EdgeInsets.all(1),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? theme.colorScheme.primaryContainer
                                    : null,
                                borderRadius: BorderRadius.circular(8),
                                border: isToday && !isSelected
                                    ? Border.all(
                                        color: theme.colorScheme.primary,
                                        width: 1,
                                      )
                                    : null,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    '$dayNum',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight:
                                          isSelected || dayEvents.isNotEmpty
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                      color: isSelected
                                          ? theme.colorScheme.onPrimaryContainer
                                          : null,
                                    ),
                                  ),
                                  if (dayEvents.isNotEmpty)
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: dayEvents
                                          .map((e) => e.kind)
                                          .toSet()
                                          .take(3)
                                          .map(
                                            (kind) => Container(
                                              width: 5,
                                              height: 5,
                                              margin:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 1,
                                              ),
                                              decoration: BoxDecoration(
                                                color: _catalystKindColor(
                                                  theme,
                                                  kind,
                                                ),
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                          )
                                          .toList(),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
          ],
        ),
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
    final chipDotColor = kind != null ? _catalystKindColor(theme, kind) : null;
    return FilterChip(
      label: chipDotColor != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: chipDotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(label),
              ],
            )
          : Text(label),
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
  final VoidCallback? onTap;
  final VoidCallback? onAction;

  const _CatalystEventCard({
    required this.event,
    required this.showBalances,
    this.onTap,
    this.onAction,
  });

  Color _accentColor(ThemeData theme) {
    return _catalystKindColor(theme, event.kind);
  }

  IconData _icon() {
    switch (event.kind) {
      case CatalystEventKind.exDividend:
        return Icons.payments_outlined;
      case CatalystEventKind.dividendPayable:
        return Icons.account_balance_wallet_outlined;
      case CatalystEventKind.earningsBlackout:
        return Icons.event_busy_outlined;
      case CatalystEventKind.shortOptionAssignment:
        return Icons.assignment_late_outlined;
      case CatalystEventKind.pinCliff:
        return Icons.warning_amber_rounded;
      case CatalystEventKind.futuresExpiration:
        return Icons.candlestick_chart_outlined;
      case CatalystEventKind.macroCatalyst:
        return Icons.public_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = _accentColor(theme);
    final impactText = event.formattedImpact(showBalances: showBalances);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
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
                        if (onTap != null) ...[
                          const SizedBox(width: 4),
                          Icon(
                            Icons.chevron_right,
                            size: 18,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ],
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
