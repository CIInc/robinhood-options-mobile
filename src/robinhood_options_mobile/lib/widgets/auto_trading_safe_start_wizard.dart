import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/portfolio_store.dart';
import 'package:robinhood_options_mobile/model/strategy_archetype.dart';
import 'package:robinhood_options_mobile/model/trade_signals_provider.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_background_service.dart';
import 'package:robinhood_options_mobile/services/auto_trading_readiness_service.dart';

class SafeStartWizardResult {
  final bool confirmed;
  final bool paperTradingMode;
  final PaperQuoteSource paperQuoteSource;
  final StrategyArchetype? selectedArchetype;
  final double capitalBudgetPercent;
  final DryRunSimulationResult? dryRunResult;

  const SafeStartWizardResult({
    required this.confirmed,
    required this.paperTradingMode,
    required this.paperQuoteSource,
    this.selectedArchetype,
    required this.capitalBudgetPercent,
    this.dryRunResult,
  });
}

class AutoTradingSafeStartWizard extends StatefulWidget {
  final AgenticTradingConfig initialConfig;
  final String? selectedTemplateId;
  final bool isAgenticTradingEnabled;
  final bool hasExternalService;
  final bool healthCheckOnly;
  final Future<PreFlightReadinessReport> Function(AgenticTradingConfig config)?
      runChecksOverride;
  final Future<DryRunSimulationResult> Function(AgenticTradingConfig config)?
      runDryRunOverride;
  final Future<bool> Function()? openBackgroundSettingsOverride;
  final VoidCallback? onLinkBrokerageRequested;

  const AutoTradingSafeStartWizard({
    super.key,
    required this.initialConfig,
    this.selectedTemplateId,
    this.isAgenticTradingEnabled = true,
    this.hasExternalService = false,
    this.healthCheckOnly = false,
    this.runChecksOverride,
    this.runDryRunOverride,
    this.openBackgroundSettingsOverride,
    this.onLinkBrokerageRequested,
  });

  static Future<SafeStartWizardResult?> show(
    BuildContext context, {
    required AgenticTradingConfig initialConfig,
    String? selectedTemplateId,
    bool isAgenticTradingEnabled = true,
    bool hasExternalService = false,
    bool healthCheckOnly = false,
    Future<PreFlightReadinessReport> Function(AgenticTradingConfig config)?
        runChecksOverride,
    Future<DryRunSimulationResult> Function(AgenticTradingConfig config)?
        runDryRunOverride,
    Future<bool> Function()? openBackgroundSettingsOverride,
    VoidCallback? onLinkBrokerageRequested,
  }) {
    return showModalBottomSheet<SafeStartWizardResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (context) => AutoTradingSafeStartWizard(
        initialConfig: initialConfig,
        selectedTemplateId: selectedTemplateId,
        isAgenticTradingEnabled: isAgenticTradingEnabled,
        hasExternalService: hasExternalService,
        healthCheckOnly: healthCheckOnly,
        runChecksOverride: runChecksOverride,
        runDryRunOverride: runDryRunOverride,
        openBackgroundSettingsOverride: openBackgroundSettingsOverride,
        onLinkBrokerageRequested: onLinkBrokerageRequested,
      ),
    );
  }

  @override
  State<AutoTradingSafeStartWizard> createState() =>
      _AutoTradingSafeStartWizardState();
}

class _AutoTradingSafeStartWizardState
    extends State<AutoTradingSafeStartWizard> {
  static final _currencyFormat = NumberFormat.simpleCurrency();

  late int _currentStep;
  late bool _paperTradingMode;
  late PaperQuoteSource _paperQuoteSource;
  late double _capitalBudgetPercent;
  StrategyArchetype? _selectedArchetype;
  bool _liveRiskAcknowledged = false;

  bool _isCheckingHealth = false;
  PreFlightReadinessReport? _readinessReport;

  bool _isRunningDryRun = false;
  DryRunSimulationResult? _dryRunResult;

  @override
  void initState() {
    super.initState();
    _currentStep = widget.healthCheckOnly ? 2 : 0;
    _paperTradingMode = widget.initialConfig.paperTradingMode;
    _paperQuoteSource = widget.initialConfig.paperQuoteSource;
    _capitalBudgetPercent =
        (widget.initialConfig.strategyConfig.totalCapitalBudgetPercent * 100)
            .clamp(5.0, 100.0);
    _selectedArchetype =
        StrategyArchetypes.curated.cast<StrategyArchetype?>().firstWhere(
              (a) =>
                  widget.selectedTemplateId == 'default_${a!.id}' ||
                  widget.selectedTemplateId == a.id,
              orElse: () => null,
            );
    if (widget.healthCheckOnly) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _runHealthChecks();
      });
    }
  }

  AgenticTradingConfig get _draftConfig {
    final baseStrategy =
        _selectedArchetype?.config ?? widget.initialConfig.strategyConfig;
    return widget.initialConfig.copyWith(
      paperTradingMode: _paperTradingMode,
      paperQuoteSource: _paperQuoteSource,
      tradingMode:
          _selectedArchetype?.tradingMode ?? widget.initialConfig.tradingMode,
      strategyConfig: baseStrategy.copyWith(
        totalCapitalBudgetPercent: _capitalBudgetPercent / 100.0,
      ),
    );
  }

  Future<void> _runHealthChecks() async {
    setState(() {
      _isCheckingHealth = true;
    });
    try {
      final draft = _draftConfig;
      final PreFlightReadinessReport report;
      if (widget.runChecksOverride != null) {
        report = await widget.runChecksOverride!(draft);
      } else {
        final brokerageUserStore =
            Provider.of<BrokerageUserStore>(context, listen: false);
        AccountStore? accountStore;
        PaperTradingStore? paperTradingStore;
        try {
          accountStore = Provider.of<AccountStore>(context, listen: false);
        } catch (_) {}
        try {
          paperTradingStore =
              Provider.of<PaperTradingStore>(context, listen: false);
        } catch (_) {}
        report = await AutoTradingReadinessService.runChecks(
          config: draft,
          brokerageUserStore: brokerageUserStore,
          accountStore: accountStore,
          paperTradingStore: paperTradingStore,
          isAgenticTradingEnabled: widget.isAgenticTradingEnabled,
          hasExternalService: widget.hasExternalService,
        );
      }
      if (!mounted) return;
      setState(() {
        _readinessReport = report;
        _isCheckingHealth = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCheckingHealth = false;
      });
    }
  }

  Future<void> _runDryRun() async {
    setState(() {
      _isRunningDryRun = true;
    });
    try {
      final draft = _draftConfig;
      final DryRunSimulationResult result;
      if (widget.runDryRunOverride != null) {
        result = await widget.runDryRunOverride!(draft);
      } else {
        final provider =
            Provider.of<AgenticTradingProvider>(context, listen: false);
        TradeSignalsProvider? signalsProvider;
        try {
          signalsProvider =
              Provider.of<TradeSignalsProvider>(context, listen: false);
        } catch (_) {}
        result = await provider.runDryRunCycle(
          tradeSignalsProvider: signalsProvider,
          configOverride: draft,
        );
      }
      if (!mounted) return;
      setState(() {
        _dryRunResult = result;
        _isRunningDryRun = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isRunningDryRun = false;
      });
    }
  }

  Future<void> _handleRemediation(PreFlightRemediationType type) async {
    switch (type) {
      case PreFlightRemediationType.openBackgroundSettings:
        if (widget.openBackgroundSettingsOverride != null) {
          await widget.openBackgroundSettingsOverride!();
        } else {
          await AgenticTradingBackgroundService
              .openPlatformBackgroundSettings();
        }
        if (mounted) await _runHealthChecks();
        break;
      case PreFlightRemediationType.switchQuoteSource:
        setState(() {
          _paperQuoteSource = PaperQuoteSource.selectedBrokerage;
        });
        await _runHealthChecks();
        break;
      case PreFlightRemediationType.enableIndicator:
        setState(() {
          _currentStep = 1;
        });
        break;
      case PreFlightRemediationType.linkBrokerage:
      case PreFlightRemediationType.fundAccount:
        if (widget.onLinkBrokerageRequested != null) {
          Navigator.pop(context);
          widget.onLinkBrokerageRequested!();
        } else {
          setState(() {
            _paperTradingMode = true;
          });
          await _runHealthChecks();
        }
        break;
    }
  }

  void _goToStep(int step) {
    setState(() {
      _currentStep = step;
    });
    if (step == 2 && _readinessReport == null && !_isCheckingHealth) {
      _runHealthChecks();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final maxHeight = MediaQuery.of(context).size.height * 0.88;

    return Container(
      constraints: BoxConstraints(maxHeight: maxHeight),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.verified_user_outlined,
                    color: colorScheme.primary,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.healthCheckOnly
                            ? 'Pre-Flight Health Check'
                            : 'Safe Start Readiness Wizard',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        widget.healthCheckOnly
                            ? 'Verify brokerage, cash, quote & background status'
                            : 'Step ${_currentStep + 1} of 4 • ${_stepTitle(_currentStep)}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          if (!widget.healthCheckOnly) _buildStepIndicator(colorScheme),
          const Divider(height: 1),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: _buildStepBody(context),
            ),
          ),
          const Divider(height: 1),
          _buildFooter(context),
        ],
      ),
    );
  }

  String _stepTitle(int step) {
    switch (step) {
      case 0:
        return 'Account & Execution Mode';
      case 1:
        return 'Strategy & Capital Budget';
      case 2:
        return 'Pre-Flight Health Check';
      case 3:
        return 'Dry-Run Simulation';
      default:
        return '';
    }
  }

  Widget _buildStepIndicator(ColorScheme colorScheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Row(
        children: List.generate(4, (index) {
          final isActive = index == _currentStep;
          final isCompleted = index < _currentStep;
          return Expanded(
            child: Container(
              height: 4,
              margin: EdgeInsets.only(right: index < 3 ? 6 : 0),
              decoration: BoxDecoration(
                color: isActive || isCompleted
                    ? colorScheme.primary
                    : colorScheme.outlineVariant.withValues(alpha: 0.4),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStepBody(BuildContext context) {
    switch (_currentStep) {
      case 0:
        return _buildStep1AccountAndMode(context);
      case 1:
        return _buildStep2StrategyAndBudget(context);
      case 2:
        return _buildStep3HealthCheck(context);
      case 3:
        return _buildStep4DryRun(context);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildStep1AccountAndMode(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final brokerageUserStore =
        Provider.of<BrokerageUserStore>(context, listen: false);
    final currentUser = brokerageUserStore.currentUser;
    final accountLabel = currentUser != null
        ? '${currentUser.source.name.toUpperCase()} (${currentUser.userName ?? 'Linked'})'
        : 'No Live Brokerage Linked';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Choose how orders will be executed:',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        _buildModeOptionCard(
          context,
          key: const ValueKey('safe-start-paper-mode-card'),
          selected: _paperTradingMode,
          icon: Icons.science_outlined,
          title: 'Paper Simulation',
          subtitle:
              'Practice with simulated fills and real market quotes. Ideal for validating new strategies.',
          badge: 'RECOMMENDED',
          badgeColor: Colors.teal,
          onTap: () => setState(() {
            _paperTradingMode = true;
            _readinessReport = null;
          }),
        ),
        const SizedBox(height: 10),
        _buildModeOptionCard(
          context,
          key: const ValueKey('safe-start-live-mode-card'),
          selected: !_paperTradingMode,
          icon: Icons.account_balance_outlined,
          title: 'Live Real-Money Trading',
          subtitle: 'Active account: $accountLabel',
          badge: 'REAL CAPITAL',
          badgeColor: colorScheme.error,
          onTap: () => setState(() {
            _paperTradingMode = false;
            _readinessReport = null;
          }),
        ),
        if (!_paperTradingMode) ...[
          const SizedBox(height: 14),
          Material(
            color: colorScheme.errorContainer.withValues(alpha: 0.35),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: colorScheme.error.withValues(alpha: 0.4),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: CheckboxListTile(
                key: const ValueKey('safe-start-live-ack-checkbox'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _liveRiskAcknowledged,
                onChanged: (val) =>
                    setState(() => _liveRiskAcknowledged = val ?? false),
                title: Text(
                  'I understand Live mode submits real-money brokerage orders and accept all financial risks.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildModeOptionCard(
    BuildContext context, {
    required Key key,
    required bool selected,
    required IconData icon,
    required String title,
    required String subtitle,
    required String badge,
    required Color badgeColor,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      label: '$title. $subtitle',
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected
                ? colorScheme.primaryContainer.withValues(alpha: 0.25)
                : colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? colorScheme.primary
                  : colorScheme.outline.withValues(alpha: 0.2),
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                icon,
                color: selected ? colorScheme.primary : colorScheme.onSurface,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            badge,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: badgeColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                selected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: selected
                    ? colorScheme.primary
                    : colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep2StrategyAndBudget(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    double? equity;
    bool showBalances = true;
    try {
      final accountStore = Provider.of<AccountStore>(context, listen: false);
      showBalances = accountStore.showBalances;
      if (_paperTradingMode) {
        final paperStore =
            Provider.of<PaperTradingStore>(context, listen: false);
        equity = paperStore.cashBalance;
      } else {
        final portfolioStore =
            Provider.of<PortfolioStore>(context, listen: false);
        if (portfolioStore.items.isNotEmpty) {
          equity = portfolioStore.items.first.equity ??
              portfolioStore.items.first.marketValue;
        } else if (accountStore.items.isNotEmpty) {
          equity = accountStore.items.first.portfolioCash;
        }
      }
    } catch (_) {}

    final dollarCapText = equity == null
        ? null
        : !showBalances
            ? '••••'
            : _currencyFormat.format(equity * (_capitalBudgetPercent / 100.0));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Active Strategy Archetype',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: StrategyArchetypes.curated.map((archetype) {
            final isSelected = _selectedArchetype?.id == archetype.id;
            final isLocked = archetype.tradingMode == TradingMode.reasoning &&
                !widget.isAgenticTradingEnabled;
            return ChoiceChip(
              label: Text(
                isLocked ? '${archetype.name} (Beta)' : archetype.name,
              ),
              selected: isSelected,
              onSelected: isLocked
                  ? null
                  : (_) => setState(() {
                        _selectedArchetype = archetype;
                        _readinessReport = null;
                      }),
            );
          }).toList(),
        ),
        if (_selectedArchetype == null) ...[
          const SizedBox(height: 6),
          Text(
            'Using your existing custom strategy configuration.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: 20),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Capital Budget Cap',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              dollarCapText == null
                  ? '${_capitalBudgetPercent.round()}%'
                  : '${_capitalBudgetPercent.round()}% • $dollarCapText',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
            ),
          ],
        ),
        Slider(
          key: const ValueKey('safe-start-budget-slider'),
          value: _capitalBudgetPercent,
          min: 5,
          max: 100,
          divisions: 19,
          label: '${_capitalBudgetPercent.round()}%',
          onChanged: (val) => setState(() => _capitalBudgetPercent = val),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [10, 25, 50, 75, 100].map((preset) {
              final selected = _capitalBudgetPercent.round() == preset;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text('$preset%'),
                  selected: selected,
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _capitalBudgetPercent = preset.toDouble());
                  },
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildStep3HealthCheck(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (_isCheckingHealth) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Column(
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 14),
            Text('Running pre-flight system checks...'),
          ],
        ),
      );
    }

    final report = _readinessReport;
    if (report == null) {
      return Center(
        child: FilledButton.icon(
          onPressed: _runHealthChecks,
          icon: const Icon(Icons.health_and_safety_outlined),
          label: const Text('Run Health Check'),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              '${report.passCount}/${report.checks.length} checks ready',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            TextButton.icon(
              key: const ValueKey('safe-start-recheck-button'),
              onPressed: _runHealthChecks,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Re-check'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ...report.checks.map((check) => _buildCheckRow(context, check)),
        if (report.hasBlockingFailures) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colorScheme.errorContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(Icons.error_outline, color: colorScheme.error, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Resolve blocking issues above before enabling automated trading.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCheckRow(BuildContext context, PreFlightCheckItem check) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final IconData icon;
    final Color color;
    switch (check.status) {
      case PreFlightCheckStatus.pass:
        icon = Icons.check_circle_outline;
        color = Colors.green;
        break;
      case PreFlightCheckStatus.warning:
        icon = Icons.warning_amber_rounded;
        color = Colors.amber.shade800;
        break;
      case PreFlightCheckStatus.fail:
        icon = Icons.cancel_outlined;
        color = colorScheme.error;
        break;
      case PreFlightCheckStatus.info:
        icon = Icons.info_outline;
        color = colorScheme.primary;
        break;
    }

    return Semantics(
      label: '${check.title}: ${check.subtitle}',
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: color, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        check.title,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        check.subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (check.remediationType != null &&
                check.remediationLabel != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton(
                  key: ValueKey('remediate-${check.id}'),
                  onPressed: () => _handleRemediation(check.remediationType!),
                  child: Text(check.remediationLabel!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStep4DryRun(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final result = _dryRunResult;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Test your configuration with a non-mutating dry-run simulation before going live.',
          style: theme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            key: const ValueKey('safe-start-dry-run-button'),
            onPressed: _isRunningDryRun ? null : _runDryRun,
            icon: _isRunningDryRun
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow_rounded),
            label: Text(
              _isRunningDryRun
                  ? 'Running Dry-Run Simulation...'
                  : 'Run Dry-Run Cycle',
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        if (result != null) ...[
          const SizedBox(height: 14),
          Container(
            key: const ValueKey('safe-start-dry-run-result'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: (result.success ? Colors.green : colorScheme.error)
                  .withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: (result.success ? Colors.green : colorScheme.error)
                    .withValues(alpha: 0.35),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      result.success
                          ? Icons.check_circle_outline
                          : Icons.warning_amber_rounded,
                      color: result.success ? Colors.green : colorScheme.error,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        result.success
                            ? 'Dry-Run Passed'
                            : 'Dry-Run Flagged Issues',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  result.summary,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Chip(
                      label: Text('Signals: ${result.signalsEvaluated}'),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text('Qualified: ${result.qualifiedSignals}'),
                      visualDensity: VisualDensity.compact,
                    ),
                    Chip(
                      label: Text(result.riskGuardStatus),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildFooter(BuildContext context) {
    if (widget.healthCheckOnly) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Done'),
          ),
        ),
      );
    }

    final canProceedStep0 = _paperTradingMode || _liveRiskAcknowledged;
    final hasBlockers = _readinessReport?.hasBlockingFailures ?? false;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      child: Row(
        children: [
          if (_currentStep > 0)
            TextButton(
              key: const ValueKey('safe-start-back-button'),
              onPressed: () => _goToStep(_currentStep - 1),
              child: const Text('Back'),
            )
          else
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          const Spacer(),
          if (_currentStep < 3)
            FilledButton(
              key: const ValueKey('safe-start-next-button'),
              onPressed: (_currentStep == 0 && !canProceedStep0) ||
                      (_currentStep == 2 && hasBlockers)
                  ? null
                  : () => _goToStep(_currentStep + 1),
              child: const Text('Next'),
            )
          else
            FilledButton.icon(
              key: const ValueKey('safe-start-enable-button'),
              onPressed: hasBlockers || !canProceedStep0
                  ? null
                  : () => Navigator.pop(
                        context,
                        SafeStartWizardResult(
                          confirmed: true,
                          paperTradingMode: _paperTradingMode,
                          paperQuoteSource: _paperQuoteSource,
                          selectedArchetype: _selectedArchetype,
                          capitalBudgetPercent: _capitalBudgetPercent,
                          dryRunResult: _dryRunResult,
                        ),
                      ),
              icon: const Icon(Icons.power_settings_new, size: 18),
              label: Text(
                _paperTradingMode
                    ? 'Enable Paper Auto-Trading'
                    : 'Enable Live Auto-Trading',
              ),
            ),
        ],
      ),
    );
  }
}
