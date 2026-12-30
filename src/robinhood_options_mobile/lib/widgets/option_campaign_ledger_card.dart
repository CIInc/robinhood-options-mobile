import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/option_campaign_ledger_models.dart';
import 'package:robinhood_options_mobile/services/option_campaign_ledger_service.dart';

/// Responsive (320px-safe) summary card for options wheel & roll campaigns.
class OptionCampaignLedgerCard extends StatelessWidget {
  final List<OptionCampaign> campaigns;
  final bool showBalances;
  final VoidCallback? onTap;

  const OptionCampaignLedgerCard({
    super.key,
    required this.campaigns,
    this.showBalances = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (campaigns.isEmpty) return const SizedBox.shrink();

    final summary = OptionCampaignLedgerService.buildSummary(campaigns);
    final theme = Theme.of(context);
    final currency = NumberFormat.simpleCurrency(decimalDigits: 0);
    final signedPrem = _fmtSignedCurrency(summary.totalNetPremium, currency);
    final yieldText = summary.weightedAnnualizedYield != null
        ? '${summary.weightedAnnualizedYield!.toStringAsFixed(1)}% ann.'
        : '—';
    final premText = showBalances ? signedPrem : '••••';
    final riskText =
        showBalances ? currency.format(summary.totalOpenCycleRisk) : '••••';

    final semanticsText = showBalances
        ? 'Options Campaign Ledger. ${summary.openCount} open, '
            '${summary.closedCount} closed campaigns. '
            'Net premium $signedPrem. Open cycle risk $riskText. '
            'Analytical adjusted breakeven, not IRS Form 8949 tax basis.'
        : 'Options Campaign Ledger. ${summary.openCount} open, '
            '${summary.closedCount} closed campaigns. '
            'Balances hidden. Analytical adjusted breakeven, '
            'not IRS Form 8949 tax basis.';

    return Semantics(
      button: true,
      label: semanticsText,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: theme.colorScheme.primary.withValues(alpha: 0.35),
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap ??
                () => OptionCampaignLedgerSheet.show(
                      context,
                      campaigns: campaigns,
                      showBalances: showBalances,
                    ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.autorenew_rounded,
                        size: 19,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Wheel & Roll Campaign Ledger',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      _MetricPill(
                        label: 'Cycles',
                        value:
                            '${summary.openCount} open · ${summary.closedCount} closed',
                      ),
                      _MetricPill(
                        label: 'Net Premium',
                        value: premText,
                      ),
                      _MetricPill(
                        label: 'Open Risk',
                        value: riskText,
                      ),
                      _MetricPill(
                        label: 'Yield',
                        value: yieldText,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Analytical adjusted breakeven · not IRS Form 8949 tax basis',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 10.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact per-ticker campaign banner embedded in `OptionDefensePlaybookWidget`.
class OptionCampaignTickerBanner extends StatelessWidget {
  final OptionCampaign campaign;
  final bool showBalances;

  const OptionCampaignTickerBanner({
    super.key,
    required this.campaign,
    this.showBalances = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = NumberFormat.simpleCurrency(decimalDigits: 2);
    final breakeven = campaign.effectiveAdjustedBreakeven;
    final beText = breakeven != null
        ? (showBalances ? currency.format(breakeven) : '••••')
        : '—';
    final premText = showBalances
        ? _fmtSignedCurrency(campaign.totalCreditsCollected, currency)
        : '••••';
    final yieldText = campaign.annualizedCampaignYield != null
        ? '${campaign.annualizedCampaignYield!.toStringAsFixed(1)}%'
        : '—';

    return Semantics(
      label: showBalances
          ? '${campaign.symbol} campaign adjusted breakeven $beText, '
              'credits collected $premText, annualized yield $yieldText. '
              'Not IRS Form 8949 tax cost basis.'
          : '${campaign.symbol} campaign ledger. Balances hidden. '
              'Not IRS Form 8949 tax cost basis.',
      excludeSemantics: true,
      child: Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: theme.colorScheme.primary.withValues(alpha: 0.35),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.autorenew_rounded,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${campaign.symbol} Campaign Ledger',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _MetricPill(label: 'Adj. Breakeven', value: beText),
                  _MetricPill(label: 'Net Credits', value: premText),
                  _MetricPill(label: 'Ann. Yield', value: yieldText),
                  _MetricPill(label: 'Rolls', value: '${campaign.rollCount}'),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Analytical adjusted breakeven (not IRS Form 8949 tax basis)',
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 10.5,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Modal bottom sheet displaying open and closed wheel campaigns with
/// expandable event timelines.
class OptionCampaignLedgerSheet extends StatefulWidget {
  final List<OptionCampaign> campaigns;
  final bool showBalances;

  const OptionCampaignLedgerSheet({
    super.key,
    required this.campaigns,
    this.showBalances = true,
  });

  static Future<void> show(
    BuildContext context, {
    required List<OptionCampaign> campaigns,
    bool showBalances = true,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.85,
        child: OptionCampaignLedgerSheet(
          campaigns: campaigns,
          showBalances: showBalances,
        ),
      ),
    );
  }

  @override
  State<OptionCampaignLedgerSheet> createState() =>
      _OptionCampaignLedgerSheetState();
}

class _OptionCampaignLedgerSheetState extends State<OptionCampaignLedgerSheet> {
  OptionCampaignStatus? _statusFilter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = NumberFormat.simpleCurrency(decimalDigits: 2);
    final filtered = _statusFilter == null
        ? widget.campaigns
        : widget.campaigns.where((c) => c.status == _statusFilter).toList();

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Options Campaign Ledger',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    OptionCampaignLedgerService.taxBasisDisclaimer,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _statusFilter == null,
                      onSelected: (_) => setState(() => _statusFilter = null),
                    ),
                    ChoiceChip(
                      label: const Text('Open'),
                      selected: _statusFilter == OptionCampaignStatus.open,
                      onSelected: (_) => setState(
                        () => _statusFilter = OptionCampaignStatus.open,
                      ),
                    ),
                    ChoiceChip(
                      label: const Text('Closed'),
                      selected: _statusFilter == OptionCampaignStatus.closed,
                      onSelected: (_) => setState(
                        () => _statusFilter = OptionCampaignStatus.closed,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No matching campaigns',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final campaign = filtered[index];
                      return _CampaignExpansionCard(
                        campaign: campaign,
                        showBalances: widget.showBalances,
                        currency: currency,
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _CampaignExpansionCard extends StatelessWidget {
  final OptionCampaign campaign;
  final bool showBalances;
  final NumberFormat currency;

  const _CampaignExpansionCard({
    required this.campaign,
    required this.showBalances,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dateFmt = DateFormat.yMMMd();
    final be = campaign.effectiveAdjustedBreakeven;
    final beText =
        be != null ? (showBalances ? currency.format(be) : '••••') : '—';
    final premText = showBalances
        ? _fmtSignedCurrency(campaign.netOptionPremium, currency)
        : '••••';
    final divText =
        showBalances ? currency.format(campaign.netDividendCredits) : '••••';
    final riskText =
        showBalances ? currency.format(campaign.openCycleRisk) : '••••';
    final yieldText = campaign.annualizedCampaignYield != null
        ? '${campaign.annualizedCampaignYield!.toStringAsFixed(1)}%'
        : '—';

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.dividerColor.withValues(alpha: 0.4)),
      ),
      child: ExpansionTile(
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        title: Row(
          children: [
            Flexible(
              child: Text(
                campaign.symbol,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: campaign.isOpen
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                campaign.isOpen ? 'OPEN' : 'CLOSED',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _MetricPill(label: 'Adj. BE', value: beText),
              _MetricPill(label: 'Options', value: premText),
              _MetricPill(label: 'Yield', value: yieldText),
            ],
          ),
        ),
        children: [
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _MetricPill(label: 'Dividends', value: divText),
              _MetricPill(label: 'Open Risk', value: riskText),
              _MetricPill(label: 'Rolls', value: '${campaign.rollCount}'),
              _MetricPill(label: 'Days', value: '${campaign.durationDays}d'),
            ],
          ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 6),
          for (final event in campaign.events)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${dateFmt.format(event.timestamp)} · '
                      '${showBalances ? event.label : _maskEventLabel(event.label)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    showBalances
                        ? _fmtSignedCurrency(event.cashFlow, currency)
                        : '••••',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: !showBalances || event.cashFlow == 0
                          ? theme.colorScheme.onSurfaceVariant
                          : (event.isCredit
                              ? Colors.green.shade600
                              : theme.colorScheme.error),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  final String label;
  final String value;

  const _MetricPill({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

String _maskEventLabel(String label) {
  return label.replaceAll(RegExp(r'\$\d+(?:,\d{3})*(?:\.\d+)?'), '••••');
}

String _fmtSignedCurrency(double value, NumberFormat formatter) {
  if (value > 0) return '+${formatter.format(value)}';
  if (value < 0) return '-${formatter.format(value.abs())}';
  return formatter.format(0);
}
