import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/trade_signal_notification.dart';
import 'package:robinhood_options_mobile/model/trade_signal_notification_settings.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/notification_exposure_context_service.dart';

/// Persists updated [TradeSignalNotificationSettings] to Firestore and keeps
/// the in-memory [User] model synchronized.
Future<void> saveTradeSignalNotificationSettings({
  required User user,
  required DocumentReference<User> userDocRef,
  required TradeSignalNotificationSettings settings,
}) async {
  final previous = user.tradeSignalNotificationSettings;
  user.tradeSignalNotificationSettings = settings;
  try {
    await userDocRef.update({
      'tradeSignalNotificationSettings': settings.toJson(),
    });
  } catch (_) {
    user.tradeSignalNotificationSettings = previous;
    rethrow;
  }
}

/// Formats a compact summary of the active notification preferences for inline
/// display inside the notification inbox.
String summarizeNotificationSettings(
  TradeSignalNotificationSettings? settings,
) {
  final effective = settings ?? TradeSignalNotificationSettings();
  if (!effective.enabled) {
    return 'Alerts Paused';
  }
  final parts = <String>['Alerts On'];
  final types = effective.signalTypes.isEmpty
      ? ['BUY', 'SELL']
      : effective.signalTypes.map((e) => e.toUpperCase()).toList();
  if (effective.includeHold && !types.contains('HOLD')) {
    types.add('HOLD');
  }
  parts.add(types.join('/'));
  if (effective.minConfidence != null && effective.minConfidence! > 0) {
    parts.add('${(effective.minConfidence! * 100).round()}%+');
  }
  return parts.join(' · ');
}

/// Lightweight bottom sheet letting users adjust core trade-signal notification
/// preferences directly from the inbox without navigating away.
class NotificationQuickControlsSheet extends StatefulWidget {
  final User user;
  final DocumentReference<User> userDocRef;
  final VoidCallback? onOpenFullSettings;
  final ValueChanged<TradeSignalNotificationSettings>? onSettingsChanged;

  const NotificationQuickControlsSheet({
    super.key,
    required this.user,
    required this.userDocRef,
    this.onOpenFullSettings,
    this.onSettingsChanged,
  });

  @override
  State<NotificationQuickControlsSheet> createState() =>
      _NotificationQuickControlsSheetState();
}

class _NotificationQuickControlsSheetState
    extends State<NotificationQuickControlsSheet> {
  late TradeSignalNotificationSettings _settings;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.user.tradeSignalNotificationSettings;
    _settings = existing != null
        ? existing.copyWith(
            signalTypes: List<String>.from(existing.signalTypes),
            symbols: List<String>.from(existing.symbols),
            intervals: List<String>.from(existing.intervals),
          )
        : TradeSignalNotificationSettings();
  }

  Future<void> _updateSettings(TradeSignalNotificationSettings next) async {
    final previous = _settings;
    setState(() {
      _settings = next;
      _isSaving = true;
    });
    try {
      await saveTradeSignalNotificationSettings(
        user: widget.user,
        userDocRef: widget.userDocRef,
        settings: next,
      );
      widget.onSettingsChanged?.call(next);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _settings = previous;
      });
      widget.user.tradeSignalNotificationSettings = previous;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save notification preferences: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  void _toggleSignalType(String type) {
    final current = _settings.signalTypes.isEmpty
        ? <String>['BUY', 'SELL']
        : List<String>.from(_settings.signalTypes.map((e) => e.toUpperCase()));
    if (current.contains(type)) {
      if (current.length == 1) {
        return; // Keep at least one direction active
      }
      current.remove(type);
    } else {
      current.add(type);
    }
    _updateSettings(_settings.copyWith(signalTypes: current));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeTypes = _settings.signalTypes.isEmpty
        ? <String>['BUY', 'SELL']
        : _settings.signalTypes.map((e) => e.toUpperCase()).toList();
    final confidence = (_settings.minConfidence ?? 0.0).clamp(0.0, 1.0);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                const Icon(Icons.tune_rounded),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Quick Alert Controls',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (_isSaving)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Trade Signal Alerts'),
              subtitle: Text(
                _settings.enabled
                    ? 'Receive alerts matching the rules below'
                    : 'Paused — no push alerts will be sent',
              ),
              value: _settings.enabled,
              onChanged: (value) =>
                  _updateSettings(_settings.copyWith(enabled: value)),
            ),
            const Divider(),
            Text(
              'Signal Directions',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  label: const Text('BUY'),
                  selected: activeTypes.contains('BUY'),
                  onSelected: _settings.enabled
                      ? (_) => _toggleSignalType('BUY')
                      : null,
                ),
                FilterChip(
                  label: const Text('SELL'),
                  selected: activeTypes.contains('SELL'),
                  onSelected: _settings.enabled
                      ? (_) => _toggleSignalType('SELL')
                      : null,
                ),
                FilterChip(
                  label: const Text('HOLD'),
                  selected: _settings.includeHold,
                  onSelected: _settings.enabled
                      ? (selected) => _updateSettings(
                            _settings.copyWith(includeHold: selected),
                          )
                      : null,
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Minimum Confidence',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  confidence == 0 ? 'Any' : '${(confidence * 100).round()}%',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
            Slider(
              value: confidence,
              min: 0.0,
              max: 1.0,
              divisions: 10,
              label: confidence == 0 ? 'Any' : '${(confidence * 100).round()}%',
              onChanged: _settings.enabled
                  ? (val) {
                      setState(() {
                        _settings = _settings.copyWith(
                          minConfidence: val == 0 ? null : val,
                        );
                      });
                    }
                  : null,
              onChangeEnd: _settings.enabled
                  ? (val) => _updateSettings(
                        _settings.copyWith(
                          minConfidence: val == 0 ? null : val,
                        ),
                      )
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Quiet Hours'),
              subtitle: Text(
                '${_settings.quietHoursStartHour.toString().padLeft(2, '0')}:00 – '
                '${_settings.quietHoursEndHour.toString().padLeft(2, '0')}:00',
              ),
              value: _settings.quietHoursEnabled,
              onChanged: _settings.enabled
                  ? (value) => _updateSettings(
                        _settings.copyWith(quietHoursEnabled: value),
                      )
                  : null,
            ),
            const SizedBox(height: 8),
            Text(
              'Privacy note: Lock-screen push alerts never include your '
              'positions, quantities, or account balances.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (widget.onOpenFullSettings != null) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onOpenFullSettings!();
                  },
                  icon: const Icon(Icons.settings_outlined),
                  label: const Text('All Notification Settings'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// In-app bottom sheet showing signal details alongside privacy-safe
/// selected-account exposure context and direct shortcuts.
class NotificationSignalContextSheet extends StatelessWidget {
  final TradeSignalNotification notification;
  final NotificationExposureContext exposure;
  final VoidCallback onOpenInstrument;
  final VoidCallback? onOpenQuickControls;
  final VoidCallback? onToggleSymbolFilter;
  final bool isSymbolFiltered;

  const NotificationSignalContextSheet({
    super.key,
    required this.notification,
    required this.exposure,
    required this.onOpenInstrument,
    this.onOpenQuickControls,
    this.onToggleSymbolFilter,
    this.isSymbolFiltered = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = exposure.totalReturnPercent;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: theme.colorScheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${notification.symbol} · ${notification.signal}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Chip(
                  label: Text(
                    exposure.scopeLabel,
                    overflow: TextOverflow.ellipsis,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              notification.body,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: theme.colorScheme.outlineVariant,
                ),
              ),
              child: Semantics(
                label: exposure.semanticsLabel,
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          exposure.showBalances
                              ? Icons.account_balance_wallet_outlined
                              : Icons.visibility_off_outlined,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            exposure.isAggregateView
                                ? 'Aggregated Account Context'
                                : 'Selected Account Context',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (exposure.isGuest)
                      Text(
                        'Link a brokerage account or switch to Demo Mode to '
                        'see on-device position context for ${notification.symbol}.',
                        style: theme.textTheme.bodySmall,
                      )
                    else if (!exposure.hasExposure)
                      Text(
                        'No open equity or options exposure to '
                        '${notification.symbol} in ${exposure.scopeLabel}.',
                        style: theme.textTheme.bodySmall,
                      )
                    else ...[
                      if (!exposure.showBalances) ...[
                        _contextRow(
                          context,
                          'Exposure',
                          'Held (quantities & balances hidden)',
                        ),
                        if (pct != null)
                          _contextRow(
                            context,
                            'Unrealized %',
                            _formatPct(pct),
                            valueColor: pct > 0
                                ? Colors.green
                                : pct < 0
                                    ? Colors.red
                                    : null,
                          ),
                      ] else ...[
                        if (exposure.hasEquityExposure)
                          _contextRow(
                            context,
                            exposure.isShortEquity
                                ? 'Short Shares'
                                : 'Shares Held',
                            exposure.equityQuantity ==
                                    exposure.equityQuantity.roundToDouble()
                                ? '${exposure.equityQuantity.toInt()}'
                                : exposure.equityQuantity.toStringAsFixed(3),
                          ),
                        if (exposure.hasOptionExposure)
                          _contextRow(
                            context,
                            'Option Positions',
                            '${exposure.optionPositionCount}',
                          ),
                        _contextRow(
                          context,
                          'Unrealized P&L',
                          '${NotificationExposureContext.formatSignedCurrency(exposure.totalGainLoss)}'
                              '${pct != null ? ' (${_formatPct(pct)})' : ''}',
                          valueColor: exposure.totalGainLoss > 0
                              ? Colors.green
                              : exposure.totalGainLoss < 0
                                  ? Colors.red
                                  : null,
                        ),
                      ],
                    ],
                    const SizedBox(height: 8),
                    Text(
                      'On-device only — never sent in lock-screen push payloads.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () {
                    Navigator.of(context).pop();
                    onOpenInstrument();
                  },
                  icon: const Icon(Icons.show_chart),
                  label: Text('Open ${notification.symbol}'),
                ),
                if (onToggleSymbolFilter != null &&
                    notification.symbol.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      onToggleSymbolFilter!();
                    },
                    icon: Icon(
                      isSymbolFiltered
                          ? Icons.notifications_active_outlined
                          : Icons.filter_alt_outlined,
                    ),
                    label: Text(
                      isSymbolFiltered
                          ? 'Remove ${notification.symbol} Filter'
                          : 'Track ${notification.symbol}',
                    ),
                  ),
                if (onOpenQuickControls != null)
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).pop();
                      onOpenQuickControls!();
                    },
                    icon: const Icon(Icons.tune_rounded),
                    label: const Text('Alert Preferences'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _contextRow(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.bold,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }

  String _formatPct(double fraction) {
    final pct = fraction * 100;
    final formatted = pct.abs().toStringAsFixed(1);
    if (pct > 0) return '+$formatted%';
    if (pct < 0) return '-$formatted%';
    return '0.0%';
  }
}
