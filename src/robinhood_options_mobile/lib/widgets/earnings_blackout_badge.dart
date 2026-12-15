import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/services/earnings_blackout_service.dart';

/// Displays an "Earnings Blackout Active" badge or detail banner with the
/// upcoming earnings date and session (`Before Open` / `After Close`).
class EarningsBlackoutBadge extends StatelessWidget {
  final EarningsBlackoutResult blackout;
  final bool expanded;

  const EarningsBlackoutBadge({
    super.key,
    required this.blackout,
    this.expanded = false,
  });

  @override
  Widget build(BuildContext context) {
    if (!blackout.isBlackoutActive) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final dateText = blackout.nextEarningsDate != null
        ? DateFormat('MMM d').format(blackout.nextEarningsDate!)
        : null;
    final detail = [
      if (dateText != null) dateText,
      if (blackout.sessionLabel != 'TBD') blackout.sessionLabel,
    ].join(' · ');

    if (expanded) {
      return Semantics(
        container: true,
        label:
            'Earnings Blackout Active. ${detail.isNotEmpty ? "$detail. " : ""}${blackout.rejectionReason ?? ""}',
        child: ExcludeSemantics(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.amber.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: Colors.amber.shade700.withValues(alpha: 0.4),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.event_busy_rounded,
                  size: 18,
                  color: Colors.amber.shade800,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Earnings Blackout Active',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Colors.amber.shade900,
                        ),
                      ),
                      if (detail.isNotEmpty || blackout.rejectionReason != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            [
                              if (detail.isNotEmpty) detail,
                              if (blackout.rejectionReason != null)
                                blackout.rejectionReason!,
                            ].join(' — '),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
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
      label: 'Earnings Blackout Active${detail.isNotEmpty ? ": $detail" : ""}',
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.amber.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: Colors.amber.shade700.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.event_busy_rounded,
                size: 12,
                color: Colors.amber.shade800,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  detail.isNotEmpty
                      ? 'Earnings Blackout Active ($detail)'
                      : 'Earnings Blackout Active',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: Colors.amber.shade900,
                  ),
                  maxLines: 1,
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
