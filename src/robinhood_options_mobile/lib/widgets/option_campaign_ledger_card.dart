import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:robinhood_options_mobile/model/option_campaign_ledger_models.dart';
import 'package:robinhood_options_mobile/services/option_campaign_ledger_service.dart';

/// Responsive (320px-safe) summary card for options wheel & roll campaigns.
class OptionCampaignLedgerCard extends StatelessWidget {
  final List<OptionCampaign> campaigns;

  /// Optional unfiltered list (including directional long options) enabling
  /// the `Wheel Only` / `All Options` toggle inside the sheet.
  final List<OptionCampaign>? allCampaigns;

  /// Optional live spot prices by uppercase ticker for `vs. BE` cushion hints.
  final Map<String, double>? spotPrices;

  /// Optional callback invoked when the user taps a ticker action button.
  final ValueChanged<OptionCampaign>? onOpenTicker;
  final bool showBalances;
  final VoidCallback? onTap;

  const OptionCampaignLedgerCard({
    super.key,
    required this.campaigns,
    this.allCampaigns,
    this.spotPrices,
    this.onOpenTicker,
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
                      allCampaigns: allCampaigns,
                      spotPrices: spotPrices,
                      onOpenTicker: onOpenTicker,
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
  final List<OptionCampaign>? allCampaigns;
  final Map<String, double>? spotPrices;
  final ValueChanged<OptionCampaign>? onOpenTicker;
  final bool showBalances;

  const OptionCampaignLedgerSheet({
    super.key,
    required this.campaigns,
    this.allCampaigns,
    this.spotPrices,
    this.onOpenTicker,
    this.showBalances = true,
  });

  static Future<void> show(
    BuildContext context, {
    required List<OptionCampaign> campaigns,
    List<OptionCampaign>? allCampaigns,
    Map<String, double>? spotPrices,
    ValueChanged<OptionCampaign>? onOpenTicker,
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
          allCampaigns: allCampaigns,
          spotPrices: spotPrices,
          onOpenTicker: onOpenTicker,
          showBalances: showBalances,
        ),
      ),
    );
  }

  @override
  State<OptionCampaignLedgerSheet> createState() =>
      _OptionCampaignLedgerSheetState();
}

enum _CampaignSort { newest, highestYield, highestOpenRisk }

class _OptionCampaignLedgerSheetState extends State<OptionCampaignLedgerSheet> {
  OptionCampaignStatus? _statusFilter;
  bool _wheelOnly = true;
  _CampaignSort _sort = _CampaignSort.newest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final currency = NumberFormat.simpleCurrency(decimalDigits: 2);
    final source = (_wheelOnly || widget.allCampaigns == null)
        ? widget.campaigns
        : widget.allCampaigns!;
    final filtered = (_statusFilter == null
            ? source
            : source.where((c) => c.status == _statusFilter))
        .toList();
    switch (_sort) {
      case _CampaignSort.newest:
        break;
      case _CampaignSort.highestYield:
        filtered.sort((a, b) {
          final ay = a.safeAnnualizedYield ?? a.cumulativeReturnPct ?? -1e9;
          final by = b.safeAnnualizedYield ?? b.cumulativeReturnPct ?? -1e9;
          return by.compareTo(ay);
        });
      case _CampaignSort.highestOpenRisk:
        filtered.sort((a, b) => b.openCycleRisk.compareTo(a.openCycleRisk));
    }
    final summary = OptionCampaignLedgerService.buildSummary(source);
    final wholeCurrency = NumberFormat.simpleCurrency(decimalDigits: 0);

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Options Campaign Ledger',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    PopupMenuButton<_CampaignSort>(
                      tooltip: 'Sort campaigns',
                      icon: const Icon(Icons.sort_rounded, size: 20),
                      initialValue: _sort,
                      onSelected: (value) => setState(() => _sort = value),
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: _CampaignSort.newest,
                          child: Text('Newest'),
                        ),
                        PopupMenuItem(
                          value: _CampaignSort.highestYield,
                          child: Text('Highest Yield'),
                        ),
                        PopupMenuItem(
                          value: _CampaignSort.highestOpenRisk,
                          child: Text('Highest Open Risk'),
                        ),
                      ],
                    ),
                    IconButton(
                      tooltip: 'Export CSV (Analytical Only)',
                      icon: const Icon(Icons.ios_share_rounded, size: 19),
                      onPressed: filtered.isEmpty
                          ? null
                          : () async {
                              final csv =
                                  OptionCampaignLedgerService.exportToCsv(
                                filtered,
                              );
                              try {
                                await SharePlus.instance.share(
                                  ShareParams(
                                    text: csv,
                                    subject:
                                        'Options Campaign Ledger (Analytical Only)',
                                  ),
                                );
                              } catch (_) {
                                await Clipboard.setData(
                                  ClipboardData(text: csv),
                                );
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Copied campaign CSV (analytical only, not IRS Form 8949).',
                                    ),
                                  ),
                                );
                              }
                            },
                    ),
                  ],
                ),
                const SizedBox(height: 4),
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
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    _MetricPill(
                      label: 'Open Risk',
                      value: widget.showBalances
                          ? wholeCurrency.format(summary.totalOpenCycleRisk)
                          : '••••',
                    ),
                    _MetricPill(
                      label: 'Net Premium',
                      value: widget.showBalances
                          ? _fmtSignedCurrency(
                              summary.totalNetPremium,
                              wholeCurrency,
                            )
                          : '••••',
                    ),
                    _MetricPill(
                      label: 'Closed P&L',
                      value: widget.showBalances
                          ? _fmtSignedCurrency(
                              summary.totalRealizedPnl,
                              wholeCurrency,
                            )
                          : '••••',
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: const Text('All'),
                        selected: _statusFilter == null,
                        onSelected: (_) => setState(() => _statusFilter = null),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: const Text('Open'),
                        selected: _statusFilter == OptionCampaignStatus.open,
                        onSelected: (_) => setState(
                          () => _statusFilter = OptionCampaignStatus.open,
                        ),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        visualDensity: VisualDensity.compact,
                        label: const Text('Closed'),
                        selected: _statusFilter == OptionCampaignStatus.closed,
                        onSelected: (_) => setState(
                          () => _statusFilter = OptionCampaignStatus.closed,
                        ),
                      ),
                      if (widget.allCampaigns != null) ...[
                        const SizedBox(width: 6),
                        FilterChip(
                          visualDensity: VisualDensity.compact,
                          label: const Text('Wheel Only'),
                          selected: _wheelOnly,
                          onSelected: (selected) =>
                              setState(() => _wheelOnly = selected),
                        ),
                      ],
                    ],
                  ),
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
                        spotPrice: widget.spotPrices?[campaign.symbol],
                        onOpenTicker: widget.onOpenTicker,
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
  final double? spotPrice;
  final ValueChanged<OptionCampaign>? onOpenTicker;
  final NumberFormat currency;

  const _CampaignExpansionCard({
    required this.campaign,
    required this.showBalances,
    this.spotPrice,
    this.onOpenTicker,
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
    final yieldText = _fmtCampaignYield(campaign);
    final dte = campaign.nearestOpenShortLegDte;
    final cushion = (spotPrice != null && be != null && showBalances)
        ? spotPrice! - be
        : null;
    final timelineRows = _collapseFractionalBuys(campaign.events, dateFmt);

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
        title: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              campaign.symbol,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: campaign.isOpen
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                campaign.phase.label.toUpperCase(),
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (campaign.isOpen && dte != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${dte}d DTE',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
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
              _MetricPill(
                  label: 'Days', value: '${campaign.wheelDurationDays}d'),
              if (!campaign.isOpen) ...[
                _MetricPill(
                  label: 'Stock P&L',
                  value: showBalances
                      ? _fmtSignedCurrency(
                          campaign.realizedCampaignPnl -
                              campaign.totalCreditsCollected,
                          currency,
                        )
                      : '••••',
                ),
                _MetricPill(
                  label: 'Realized',
                  value: showBalances
                      ? _fmtSignedCurrency(
                          campaign.realizedCampaignPnl,
                          currency,
                        )
                      : '••••',
                ),
              ],
              if (cushion != null)
                _MetricPill(
                  label: 'vs. BE',
                  value: _fmtSignedCurrency(cushion, currency),
                ),
            ],
          ),
          if (onOpenTicker != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => onOpenTicker!(campaign),
                icon: const Icon(Icons.open_in_new_rounded, size: 15),
                label: Text('Open ${campaign.symbol}'),
              ),
            ),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 6),
          for (final row in timelineRows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${row.dateLabel} · '
                      '${showBalances ? row.event.label : _maskEventLabel(row.event.label)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    showBalances
                        ? _fmtSignedCurrency(row.event.cashFlow, currency)
                        : '••••',
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: !showBalances || row.event.cashFlow == 0
                          ? theme.colorScheme.onSurfaceVariant
                          : (row.event.isCredit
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

class _TimelineRow {
  final String dateLabel;
  final OptionCampaignEvent event;

  const _TimelineRow(this.dateLabel, this.event);
}

List<_TimelineRow> _collapseFractionalBuys(
  List<OptionCampaignEvent> events,
  DateFormat dateFmt,
) {
  final result = <_TimelineRow>[];
  final pendingFractional = <OptionCampaignEvent>[];
  final monthFmt = DateFormat("MMM ''yy");

  void flushPending() {
    if (pendingFractional.isEmpty) return;
    if (pendingFractional.length == 1) {
      final only = pendingFractional.first;
      result.add(_TimelineRow(dateFmt.format(only.timestamp), only));
    } else {
      final first = pendingFractional.first;
      final last = pendingFractional.last;
      final firstMonth = monthFmt.format(first.timestamp);
      final lastMonth = monthFmt.format(last.timestamp);
      final dateLabel =
          firstMonth == lastMonth ? firstMonth : '$firstMonth–$lastMonth';
      final totalShares = pendingFractional.fold(
        0.0,
        (sum, e) => sum + e.shareDelta,
      );
      final totalCash = pendingFractional.fold(
        0.0,
        (sum, e) => sum + e.cashFlow,
      );
      result.add(
        _TimelineRow(
          dateLabel,
          OptionCampaignEvent(
            id: 'grp_${first.id}',
            timestamp: last.timestamp,
            type: OptionCampaignEventType.stockBuy,
            label: '${pendingFractional.length} frac. buys '
                '(+${totalShares.toStringAsFixed(2)} sh)',
            cashFlow: totalCash,
            shareDelta: totalShares,
            quantity: totalShares,
          ),
        ),
      );
    }
    pendingFractional.clear();
  }

  for (final event in events) {
    final isSmallFractionalBuy =
        event.type == OptionCampaignEventType.stockBuy &&
            event.quantity > 0 &&
            event.quantity < 100 &&
            (event.quantity - event.quantity.roundToDouble()).abs() > 0.0001;
    if (isSmallFractionalBuy) {
      pendingFractional.add(event);
    } else {
      flushPending();
      result.add(_TimelineRow(dateFmt.format(event.timestamp), event));
    }
  }
  flushPending();
  return result;
}

String _fmtCampaignYield(OptionCampaign campaign) {
  if (campaign.isShortDuration) {
    final cum = campaign.cumulativeReturnPct;
    return cum != null ? '${cum.toStringAsFixed(1)}% (<7d)' : '—';
  }
  final ann = campaign.safeAnnualizedYield;
  return ann != null ? '${ann.toStringAsFixed(1)}%' : '—';
}

String _maskEventLabel(String label) {
  return label.replaceAll(RegExp(r'\$\d+(?:,\d{3})*(?:\.\d+)?'), '••••');
}

String _fmtSignedCurrency(double value, NumberFormat formatter) {
  if (value > 0) return '+${formatter.format(value)}';
  if (value < 0) return '-${formatter.format(value.abs())}';
  return formatter.format(0);
}
