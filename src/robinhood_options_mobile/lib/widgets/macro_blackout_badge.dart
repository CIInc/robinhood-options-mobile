import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/macro_event_blackout_service.dart';

/// Displays a Tier-1 Macro Catalyst Blackout / Countdown Hazard badge or
/// expanded banner with Eastern Time timestamp, countdown, and provenance.
class MacroBlackoutBadge extends StatelessWidget {
  final MacroBlackoutResult result;
  final bool expanded;

  const MacroBlackoutBadge({
    super.key,
    required this.result,
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    final event = result.highlightEvent;
    if (event == null || (!result.isBlackoutActive && !result.isApproaching)) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final isBlocked = result.isBlackoutActive;
    final accentColor = isBlocked ? Colors.red : Colors.amber;
    final titleText = isBlocked
        ? 'Macro Blackout Active: ${event.type.code}'
        : 'Upcoming Catalyst: ${event.type.code}';
    final countdown = result.countdownLabel;
    final detail = [
      event.easternTimeLabel,
      if (countdown.isNotEmpty) countdown,
    ].join(' · ');

    if (expanded) {
      return Semantics(
        container: true,
        label:
            '$titleText. ${event.label}. $detail. Source: ${result.provenanceLabel}.',
        child: ExcludeSemantics(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: accentColor.shade700.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  isBlocked ? Icons.shield_outlined : Icons.schedule_rounded,
                  size: 18,
                  color: accentColor.shade800,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            titleText,
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: accentColor.shade900,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              result.isStaleFallback
                                  ? 'Stale Fallback'
                                  : result.provenanceLabel,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${event.label} · $detail',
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
        ),
      );
    }

    return Semantics(
      container: true,
      label: '$titleText ($detail)',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: accentColor.shade700.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isBlocked ? Icons.shield_outlined : Icons.schedule_rounded,
                size: 12,
                color: accentColor.shade800,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  '$titleText ($detail)',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: accentColor.shade900,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
