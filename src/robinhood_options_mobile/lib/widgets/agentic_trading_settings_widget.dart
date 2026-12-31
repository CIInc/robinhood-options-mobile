import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/backtesting_provider.dart';
import 'package:robinhood_options_mobile/model/custom_indicator_config.dart';
import 'package:robinhood_options_mobile/model/trade_strategies.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/widgets/agentic_trading_performance_widget.dart';
import 'package:robinhood_options_mobile/widgets/backtesting_widget.dart';
import 'package:robinhood_options_mobile/widgets/custom_indicator_page.dart';
import 'package:robinhood_options_mobile/widgets/trading_strategies_page.dart';
import 'package:robinhood_options_mobile/widgets/shared/entry_strategies_widget.dart';
import 'package:robinhood_options_mobile/widgets/shared/exit_strategies_widget.dart';
import 'package:robinhood_options_mobile/widgets/shared/regime_gate_calibration_card.dart';
import 'package:robinhood_options_mobile/widgets/shared/single_leg_options_settings_card.dart';
import 'package:robinhood_options_mobile/widgets/shared/strategy_details_bottom_sheet.dart';
import 'package:robinhood_options_mobile/widgets/trade_signal_notification_settings_widget.dart';
import 'package:robinhood_options_mobile/services/auto_trade_gate_audit_service.dart';
import 'package:robinhood_options_mobile/services/demo_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/strategy_drift_monitor_service.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_background_service.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_run_journal.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:intl/intl.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/main.dart';
import 'package:robinhood_options_mobile/widgets/trade_signals_page.dart';
import 'package:robinhood_options_mobile/widgets/automated_trading_approvals_widget.dart';
import 'package:robinhood_options_mobile/widgets/strategy_archetype_card.dart';
import 'package:robinhood_options_mobile/widgets/strategy_archetype_detail_bottom_sheet.dart';
import 'package:robinhood_options_mobile/widgets/capital_budget_card.dart';
import 'package:robinhood_options_mobile/widgets/beta_labs_widget.dart';
import 'package:robinhood_options_mobile/services/feature_access_service.dart';
import 'package:robinhood_options_mobile/widgets/simplified_trading_controls_widget.dart';
import 'package:robinhood_options_mobile/widgets/position_sizing_simulator_widget.dart';
import 'package:robinhood_options_mobile/widgets/quant_pro_settings_view.dart';
import 'package:robinhood_options_mobile/widgets/auto_trading_safe_start_wizard.dart';
import 'package:robinhood_options_mobile/widgets/ai_strategy_copilot_sheet.dart';
import 'package:robinhood_options_mobile/widgets/shared/trade_execution_detail_sheet.dart';

class AgenticTradingSettingsWidget extends StatefulWidget {
  final User user;
  final DocumentReference<User> userDocRef;
  final IBrokerageService? service;
  final String? initialSection;
  final FeatureAccessService? featureAccessService;

  const AgenticTradingSettingsWidget({
    super.key,
    required this.user,
    required this.userDocRef,
    this.service,
    this.initialSection,
    this.featureAccessService,
  });

  @override
  State<AgenticTradingSettingsWidget> createState() =>
      _AgenticTradingSettingsWidgetState();
}

class _BackgroundActivityPanel extends StatefulWidget {
  const _BackgroundActivityPanel();

  @override
  State<_BackgroundActivityPanel> createState() =>
      _BackgroundActivityPanelState();
}

class _BackgroundActivityPanelState extends State<_BackgroundActivityPanel> {
  late Future<List<Map<String, dynamic>>> _entries;
  late Future<BackgroundExecutionReadiness> _readiness;

  @override
  void initState() {
    super.initState();
    _entries = AgenticTradingRunJournal.recent(limit: 8);
    _readiness = AgenticTradingBackgroundService.inspectPlatformReadiness();
  }

  void _refresh() {
    setState(() {
      _entries = AgenticTradingRunJournal.recent(limit: 8);
      _readiness = AgenticTradingBackgroundService.inspectPlatformReadiness();
    });
  }

  Future<void> _openBackgroundSettings() async {
    await AgenticTradingBackgroundService.openPlatformBackgroundSettings();
    if (!mounted) return;
    _refresh();
  }

  Widget _buildReadinessBanner(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return FutureBuilder<BackgroundExecutionReadiness>(
      future: _readiness,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: LinearProgressIndicator(),
          );
        }
        final readiness = snapshot.data;
        if (readiness == null) {
          return const SizedBox.shrink();
        }
        final isRestrictedPlatform = !readiness.isReady &&
            (readiness.platform == 'ios' || readiness.platform == 'android');
        final accentColor = readiness.isReady
            ? Colors.green
            : isRestrictedPlatform
                ? colorScheme.error
                : colorScheme.onSurfaceVariant;
        final bgColor = readiness.isReady
            ? Colors.green.withValues(alpha: 0.08)
            : isRestrictedPlatform
                ? colorScheme.errorContainer.withValues(alpha: 0.35)
                : colorScheme.surfaceContainerHighest.withValues(alpha: 0.35);
        final icon = readiness.isReady
            ? Icons.verified_user_outlined
            : isRestrictedPlatform
                ? Icons.warning_amber_rounded
                : Icons.info_outline;

        return Container(
          key: const ValueKey('background-platform-readiness-card'),
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: accentColor.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 18, color: accentColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      readiness.statusSummary,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                          ),
                    ),
                  ),
                ],
              ),
              for (final warning in readiness.warnings) ...[
                const SizedBox(height: 6),
                Text(
                  warning,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
              if (readiness.remediationHint != null) ...[
                const SizedBox(height: 6),
                Text(
                  readiness.remediationHint!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurface,
                        fontWeight: FontWeight.w500,
                      ),
                ),
              ],
              if (!readiness.isReady && readiness.canOpenSettings) ...[
                const SizedBox(height: 6),
                TextButton.icon(
                  key: const ValueKey('open-background-settings-button'),
                  onPressed: _openBackgroundSettings,
                  icon: const Icon(Icons.settings_outlined, size: 16),
                  label: const Text('Configure Background Settings'),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
        leading: const Icon(Icons.history),
        title: const Text('Background activity'),
        subtitle: const Text('On-device task and cycle records'),
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: IconButton(
              tooltip: 'Refresh background activity',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ),
          _buildReadinessBanner(context),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _entries,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const ListTile(
                  title: Text('Loading local diagnostics...'),
                );
              }
              if (snapshot.hasError) {
                return const ListTile(
                  title: Text('Could not read local diagnostics.'),
                );
              }
              final entries = snapshot.data ?? const [];
              if (entries.isEmpty) {
                return const ListTile(
                  title: Text('No local diagnostic events recorded.'),
                );
              }
              return Column(
                children: entries.map((entry) {
                  final timestamp =
                      DateTime.tryParse(entry['at'] as String? ?? '')
                          ?.toLocal();
                  final cycleId = entry['cycleId'] as String?;
                  final sources = entry['brokerageSources'];
                  final details = [
                    if (entry['trigger'] case final String trigger) trigger,
                    if (entry['phase'] case final String phase) phase,
                    if (entry['reason'] case final String reason) reason,
                    if (sources is List && sources.isNotEmpty)
                      'sources ${sources.join(', ')}',
                    if (cycleId != null) 'cycle ${cycleId.substring(0, 8)}',
                    if (timestamp != null)
                      DateFormat('MMM d, h:mm:ss a').format(timestamp),
                  ];
                  return ListTile(
                    dense: true,
                    title: Text(
                      _formatDiagnosticEvent(
                        entry['event'] as String? ?? 'unknown',
                      ),
                    ),
                    subtitle: Text(details.join(' • ')),
                  );
                }).toList(),
              );
            },
          ),
        ],
      );

  static String _formatDiagnosticEvent(String rawEvent) {
    final cleaned = rawEvent.replaceAll('_', ' ').trim();
    if (cleaned.isEmpty) return 'Unknown';
    return '${cleaned[0].toUpperCase()}${cleaned.substring(1)}';
  }
}

class _AgenticTradingSettingsWidgetState
    extends State<AgenticTradingSettingsWidget> {
  final _formKey = GlobalKey<FormState>();
  final GlobalKey _entryStrategiesKey = GlobalKey();
  final GlobalKey _riskManagementKey = GlobalKey();
  final GlobalKey _capitalBudgetKey = GlobalKey();
  final GlobalKey _executionHoursKey = GlobalKey();
  final GlobalKey _cooldownKey = GlobalKey();
  final GlobalKey _earningsBlackoutKey = GlobalKey();
  final GlobalKey _macroBlackoutKey = GlobalKey();
  final GlobalKey _sectorVelocityKey = GlobalKey();
  String? _highlightedSection;
  // Pending orders currently being approved or rejected, keyed by symbol and action.
  final Set<String> _busyOrders = {};
  late TextEditingController _tradeQuantityController;
  late TextEditingController _targetDollarAllocationController;
  late TextEditingController _maxPositionSizeController;
  late TextEditingController _maxPortfolioConcentrationController;
  late TextEditingController _totalCapitalBudgetPercentController;
  late TextEditingController _dailyTradeLimitController;
  late TextEditingController _autoTradeCooldownController;
  late TextEditingController _checkIntervalController;
  late TextEditingController _takeProfitPercentController;
  late TextEditingController _stopLossPercentController;
  late TextEditingController _maxSectorExposureController;
  late TextEditingController _maxCorrelationController;
  late TextEditingController _minVolatilityController;
  late TextEditingController _maxVolatilityController;
  late TextEditingController _maxDrawdownController;
  late TextEditingController _minSignalStrengthController;
  late TextEditingController _rsiExitThresholdController;
  late TextEditingController _signalStrengthExitThresholdController;
  late TextEditingController _gexExitThresholdController;
  late TextEditingController _timeBasedExitMinutesController;
  late TextEditingController _marketCloseExitMinutesController;
  late TextEditingController _riskPerTradeController;
  late TextEditingController _atrMultiplierController;
  late TextEditingController _rsiPeriodController;
  late TextEditingController _rocPeriodController;
  late TextEditingController _smaFastController;
  late TextEditingController _smaSlowController;
  late TextEditingController _marketIndexController;
  late TextEditingController _trailingStopPercentController;
  late TextEditingController _trailingPeakStopPercentController;
  late TextEditingController _atrStopMultiplierController;
  late TextEditingController _atrProfitMultiplierController;
  late TextEditingController _minDteStopDaysController;
  late TextEditingController _stalledSessionsStopLimitController;
  late TextEditingController _catastrophicStopPercentController;
  late TextEditingController _riskOffSizeReductionController;
  // late bool _enableDynamicPositionSizing;
  // late Map<String, bool> _enabledIndicators;
  // late List<ExitStage> _exitStages;
  // late List<CustomIndicatorConfig> _customIndicators;
  String? _selectedTemplateId;
  late List<String> _symbolFilter;
  String _interval = '1d';
  final TextEditingController _newSymbolController = TextEditingController();
  final CarouselController _templateScrollController = CarouselController();
  final ScrollController _intervalScrollController = ScrollController();
  final ScrollController _mainScrollController = ScrollController();
  bool _hasScrolledToTemplate = false;
  // final Map<String, bool> _switchValues = {};
  AgenticTradingProvider? _configProvider;
  late final FeatureAccessService _featureAccessService;

  bool get _isAgenticTradingEnabled => _featureAccessService.isFeatureEnabled(
        FeatureBundle.agenticTrading,
        userRole: widget.user.role,
        user: widget.user,
      );

  // Most edits call updateConfig directly; reopening this screen reloads from
  // widget.user, so it must track the provider or the edits revert.
  void _syncUserConfig() {
    widget.user.agenticTradingConfig = _configProvider?.config;
  }

  @override
  void initState() {
    super.initState();
    _featureAccessService =
        widget.featureAccessService ?? FeatureAccessService.instance;

    final provider =
        Provider.of<AgenticTradingProvider>(context, listen: false);
    _configProvider = provider..addListener(_syncUserConfig);
    unawaited(provider.refreshEmergencyStopState(widget.userDocRef));
    unawaited(provider.loadLatestMarketCloseExitStatus(widget.userDocRef));
    unawaited(provider.loadGateDecisions());
    // Other screens pass a possibly stale User; a loaded provider config is newer.
    final providerHasConfig = provider.hasLoadedConfig;
    final initialConfig =
        providerHasConfig ? provider.config : widget.user.agenticTradingConfig;

    final targetSection = widget.initialSection;
    final targetKey = switch (targetSection) {
      'entryStrategies' => _entryStrategiesKey,
      'riskManagement' => _riskManagementKey,
      'capitalBudget' => _capitalBudgetKey,
      'executionHours' => _executionHoursKey,
      'cooldown' => _cooldownKey,
      'earningsBlackout' => _earningsBlackoutKey,
      'macroBlackout' => _macroBlackoutKey,
      'sectorVelocity' => _sectorVelocityKey,
      _ => null,
    };
    if (targetKey != null && targetSection != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await provider.setUiMode(AgenticTradingUiMode.quantPro);
        await Future.delayed(const Duration(milliseconds: 300));
        if (!mounted) return;
        final ctx = targetKey.currentContext;
        if (ctx != null && ctx.mounted) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            alignment: 0.12,
          );
          setState(() => _highlightedSection = targetSection);
          unawaited(
            Future.delayed(const Duration(milliseconds: 1800), () {
              if (mounted && _highlightedSection == targetSection) {
                setState(() => _highlightedSection = null);
              }
            }),
          );
        }
      });
    }

    // Initialize BacktestingProvider to load saved templates
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final backtestingProvider =
          Provider.of<BacktestingProvider>(context, listen: false);
      backtestingProvider.initialize(widget.userDocRef);
    });

    // Load config after frame to ensure provider has latest user config
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final agenticTradingProvider =
          Provider.of<AgenticTradingProvider>(context, listen: false);
      if (!providerHasConfig && widget.user.agenticTradingConfig != null) {
        agenticTradingProvider
            .loadConfigFromUser(widget.user.agenticTradingConfig);
      }
    });

    // Initialize controllers from the newest known config
    final config = initialConfig;
    final strategy = config?.strategyConfig;

    _selectedTemplateId = config?.tradeStrategyTemplateId;

    _symbolFilter =
        strategy?.symbolFilter != null ? List.from(strategy!.symbolFilter) : [];
    _interval = strategy?.interval ?? '1d';

    _tradeQuantityController =
        TextEditingController(text: strategy?.tradeQuantity.toString() ?? '1');
    _targetDollarAllocationController = TextEditingController(
        text: strategy?.targetDollarAllocation.toString() ?? '500');
    _maxPositionSizeController = TextEditingController(
        text: strategy?.maxPositionSize.toString() ?? '100');

    double maxPortfolioConcentration =
        strategy?.maxPortfolioConcentration ?? 0.5;
    double maxConcentrationPercent = maxPortfolioConcentration * 100;
    _maxPortfolioConcentrationController = TextEditingController(
        text: maxConcentrationPercent % 1 == 0
            ? maxConcentrationPercent.toInt().toString()
            : maxConcentrationPercent.toString());

    double totalCapitalBudget = strategy?.totalCapitalBudgetPercent ?? 0.5;
    double totalCapitalBudgetPercent = totalCapitalBudget * 100;
    _totalCapitalBudgetPercentController = TextEditingController(
        text: totalCapitalBudgetPercent % 1 == 0
            ? totalCapitalBudgetPercent.toInt().toString()
            : totalCapitalBudgetPercent.toString());

    _dailyTradeLimitController = TextEditingController(
        text: strategy?.dailyTradeLimit.toString() ?? '5');
    _autoTradeCooldownController = TextEditingController(
        text: config?.autoTradeCooldownMinutes.toString() ?? '60');
    _checkIntervalController = TextEditingController(
        text: config?.checkIntervalMinutes.toString() ?? '5');
    _takeProfitPercentController = TextEditingController(
        text: strategy?.takeProfitPercent.toString() ?? '10.0');
    _stopLossPercentController = TextEditingController(
        text: strategy?.stopLossPercent.toString() ?? '5.0');
    _trailingStopPercentController = TextEditingController(
        text: strategy?.trailingStopPercent.toString() ?? '3.0');
    _trailingPeakStopPercentController = TextEditingController(
        text: strategy?.trailingPeakStopPercent.toString() ?? '15.0');
    _atrStopMultiplierController = TextEditingController(
        text: strategy?.atrStopMultiplier.toString() ?? '1.5');
    _atrProfitMultiplierController = TextEditingController(
        text: strategy?.atrProfitMultiplier.toString() ?? '3.0');
    _minDteStopDaysController =
        TextEditingController(text: strategy?.minDteStopDays.toString() ?? '7');
    _stalledSessionsStopLimitController = TextEditingController(
        text: strategy?.stalledSessionsStopLimit.toString() ?? '3');
    _catastrophicStopPercentController = TextEditingController(
        text: strategy?.catastrophicStopPercent.toString() ?? '30.0');

    double maxSectorExposure = strategy?.maxSectorExposure ?? 0.2;
    double sectorPercent = maxSectorExposure * 100;
    _maxSectorExposureController = TextEditingController(
        text: sectorPercent % 1 == 0
            ? sectorPercent.toInt().toString()
            : sectorPercent.toString());

    double maxCorrelation = strategy?.maxCorrelation ?? 0.7;
    double maxCorrelationPercent = maxCorrelation * 100;
    _maxCorrelationController = TextEditingController(
        text: maxCorrelationPercent % 1 == 0
            ? maxCorrelationPercent.toInt().toString()
            : maxCorrelationPercent.toString());

    double minVolatility = strategy?.minVolatility ?? 0.0;
    double minVolPercent = minVolatility * 100;
    _minVolatilityController = TextEditingController(
        text: minVolPercent % 1 == 0
            ? minVolPercent.toInt().toString()
            : minVolPercent.toString());

    double maxVolatility = strategy?.maxVolatility ?? 1.0;
    double maxVolPercent = maxVolatility * 100;
    _maxVolatilityController = TextEditingController(
        text: maxVolPercent % 1 == 0
            ? maxVolPercent.toInt().toString()
            : maxVolPercent.toString());

    double maxDrawdown = strategy?.maxDrawdown ?? 0.05;
    double drawdownPercent = maxDrawdown * 100;
    _maxDrawdownController = TextEditingController(
        text: drawdownPercent % 1 == 0
            ? drawdownPercent.toInt().toString()
            : drawdownPercent.toString());

    _minSignalStrengthController = TextEditingController(
        text: strategy?.minSignalStrength.toString() ?? '50.0');
    _rsiExitThresholdController = TextEditingController(
        text: strategy?.rsiExitThreshold.toString() ?? '80.0');
    _signalStrengthExitThresholdController = TextEditingController(
        text: strategy?.signalStrengthExitThreshold.toString() ?? '40.0');
    _gexExitThresholdController = TextEditingController(
        text: ((strategy?.gexExitThreshold ?? 0.0) / 1e6).toString());

    double riskOffSizeReduction = strategy?.riskOffSizeReduction ?? 0.5;
    double riskOffSizeReductionPercent = riskOffSizeReduction * 100;
    _riskOffSizeReductionController = TextEditingController(
        text: riskOffSizeReductionPercent % 1 == 0
            ? riskOffSizeReductionPercent.toInt().toString()
            : riskOffSizeReductionPercent.toString());
    _timeBasedExitMinutesController = TextEditingController(
        text: strategy?.timeBasedExitMinutes.toString() ?? '0');
    _marketCloseExitMinutesController = TextEditingController(
        text: strategy?.marketCloseExitMinutes.toString() ?? '15');

    double riskPerTrade = strategy?.riskPerTrade ?? 0.01;
    _riskPerTradeController =
        TextEditingController(text: (riskPerTrade * 100).toString());

    _atrMultiplierController = TextEditingController(
        text: strategy?.atrMultiplier.toString() ?? '2.0');
    _rsiPeriodController =
        TextEditingController(text: strategy?.rsiPeriod.toString() ?? '14');
    _rocPeriodController =
        TextEditingController(text: strategy?.rocPeriod.toString() ?? '9');
    _smaFastController =
        TextEditingController(text: strategy?.smaPeriodFast.toString() ?? '10');
    _smaSlowController =
        TextEditingController(text: strategy?.smaPeriodSlow.toString() ?? '30');
    _marketIndexController =
        TextEditingController(text: strategy?.marketIndexSymbol ?? 'SPY');
  }

  @override
  void dispose() {
    _configProvider?.removeListener(_syncUserConfig);
    _tradeQuantityController.dispose();
    _targetDollarAllocationController.dispose();
    _maxPositionSizeController.dispose();
    _maxPortfolioConcentrationController.dispose();
    _totalCapitalBudgetPercentController.dispose();
    _dailyTradeLimitController.dispose();
    _autoTradeCooldownController.dispose();
    _checkIntervalController.dispose();
    _takeProfitPercentController.dispose();
    _stopLossPercentController.dispose();
    _trailingStopPercentController.dispose();
    _trailingPeakStopPercentController.dispose();
    _atrStopMultiplierController.dispose();
    _atrProfitMultiplierController.dispose();
    _minDteStopDaysController.dispose();
    _stalledSessionsStopLimitController.dispose();
    _catastrophicStopPercentController.dispose();
    _maxSectorExposureController.dispose();
    _maxCorrelationController.dispose();
    _minVolatilityController.dispose();
    _timeBasedExitMinutesController.dispose();
    _marketCloseExitMinutesController.dispose();
    _maxVolatilityController.dispose();
    _maxDrawdownController.dispose();
    _minSignalStrengthController.dispose();
    _rsiExitThresholdController.dispose();
    _signalStrengthExitThresholdController.dispose();
    _gexExitThresholdController.dispose();
    _riskPerTradeController.dispose();
    _rocPeriodController.dispose();
    _atrMultiplierController.dispose();
    _rsiPeriodController.dispose();
    _smaFastController.dispose();
    _smaSlowController.dispose();
    _marketIndexController.dispose();
    _newSymbolController.dispose();
    _templateScrollController.dispose();
    _intervalScrollController.dispose();
    _mainScrollController.dispose();
    super.dispose();
  }

  Widget _buildNumberField({
    required TextEditingController controller,
    required String label,
    required String helperText,
    required IconData icon,
    bool isDecimal = false,
    double? min,
    double? max,
    String? suffixText,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return TextFormField(
      controller: controller,
      style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: colorScheme.onSurface),
      decoration: InputDecoration(
        labelText: label,
        labelStyle:
            TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
        helperText: helperText,
        helperMaxLines: 3,
        helperStyle: TextStyle(
            color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7)),
        prefixIcon: Icon(icon,
            size: 18, color: colorScheme.primary.withValues(alpha: 0.8)),
        suffixText: suffixText,
        suffixStyle: const TextStyle(fontWeight: FontWeight.bold),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: colorScheme.outline.withValues(alpha: 0.1),
            width: 1,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: colorScheme.primary,
            width: 1.5,
          ),
        ),
        filled: true,
        fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      keyboardType: TextInputType.numberWithOptions(decimal: isDecimal),
      onChanged: (_) => _saveSettings(),
      validator: (value) {
        if (value == null || value.isEmpty) {
          return 'Required';
        }
        final parsed = double.tryParse(value);
        if (parsed == null) {
          return 'Invalid number';
        }
        if (min != null && parsed < min) {
          return 'Min: ${isDecimal ? min : min.toInt()}';
        }
        if (max != null && parsed > max) {
          return 'Max: ${isDecimal ? max : max.toInt()}';
        }
        return null;
      },
    );
  }

  Widget _buildSwitchListTile(
    String key,
    String title,
    String description,
    AgenticTradingProvider provider, {
    bool defaultValue = true,
    Widget? extraContent,
    double? titleFontSize,
    double? subtitleFontSize = 13,
    EdgeInsetsGeometry? contentPadding,
    required ValueChanged<bool>? onChanged,
    required bool value,
    Color? activeColor,
    Color? activeTrackColor,
    Widget? titleWidget,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isEnabled = value;
    final effectiveActiveColor = activeColor ?? colorScheme.primary;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isEnabled
              ? effectiveActiveColor.withValues(alpha: 0.3)
              : colorScheme.outline.withValues(alpha: 0.1),
          width: isEnabled ? 1.5 : 1,
        ),
      ),
      color: isEnabled
          ? effectiveActiveColor.withValues(alpha: 0.05)
          : colorScheme.surface,
      child: Column(
        children: [
          SwitchListTile(
            key: ValueKey(key),
            title: titleWidget ??
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: titleFontSize ?? 15,
                    color: colorScheme.onSurface,
                  ),
                ),
            subtitle: description.isNotEmpty
                ? Text(
                    description,
                    style: TextStyle(
                      fontSize: subtitleFontSize,
                      color:
                          colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                    ),
                  )
                : null,
            value: isEnabled,
            onChanged: onChanged,
            activeThumbColor: effectiveActiveColor,
            activeTrackColor:
                activeTrackColor ?? effectiveActiveColor.withValues(alpha: 0.5),
            contentPadding: contentPadding ??
                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          if (isEnabled && extraContent != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                children: [
                  Divider(
                      height: 24,
                      color: colorScheme.outline.withValues(alpha: 0.1)),
                  SizedBox(
                    width: double.infinity,
                    child: extraContent,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final difference = now.difference(time);

    if (difference.inMinutes < 1) {
      return 'just now';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}d ago';
    } else {
      return DateFormat('MMM dd').format(time);
    }
  }

  Color _getMacroColor(String? status) {
    switch (status?.toUpperCase()) {
      case 'BULLISH':
        return Colors.green;
      case 'BEARISH':
        return Colors.red;
      case 'NEUTRAL':
        return Colors.orange;
      default:
        return Colors.grey;
    }
  }

  IconData _getMacroIcon(String? status) {
    switch (status?.toUpperCase()) {
      case 'BULLISH':
        return Icons.trending_up;
      case 'BEARISH':
        return Icons.trending_down;
      default:
        return Icons.trending_flat;
    }
  }

  Widget _buildGexMetric(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9,
            color: Colors.grey,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  Widget _buildMetricBadge(BuildContext context, String label, bool passed) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: passed
            ? Colors.green.withValues(alpha: 0.1)
            : colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
          color: passed
              ? Colors.green.withValues(alpha: 0.5)
              : colorScheme.error.withValues(alpha: 0.5),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: passed ? Colors.green : colorScheme.error,
          fontWeight: FontWeight.bold,
          fontSize: 10,
        ),
      ),
    );
  }

  Color _getConfidenceColor(double confidence) {
    if (confidence >= 80) return Colors.green;
    if (confidence >= 60) return Colors.blue;
    if (confidence >= 40) return Colors.orange;
    return Colors.red;
  }

  AgenticTradingConfig _createFullConfigFromSettings(
      AgenticTradingProvider provider,
      {AgenticTradingConfig? baseConfig}) {
    final configSource = baseConfig ?? provider.config;
    final strategySource = configSource.strategyConfig;

    final strategyConfig = TradeStrategyConfig(
      startDate: DateTime.now().subtract(const Duration(days: 30)),
      endDate: DateTime.now(),
      initialCapital: strategySource.initialCapital ?? 10000.0,
      interval: strategySource.interval,
      enabledIndicators:
          Map<String, bool>.from(strategySource.enabledIndicators),
      tradeQuantity: int.tryParse(_tradeQuantityController.text) ?? 1,
      targetDollarAllocation:
          double.tryParse(_targetDollarAllocationController.text) ?? 500.0,
      positionSizingMode: strategySource.positionSizingMode,
      positionLimitMode: strategySource.positionLimitMode,
      takeProfitPercent:
          double.tryParse(_takeProfitPercentController.text) ?? 10.0,
      stopLossPercent: double.tryParse(_stopLossPercentController.text) ?? 5.0,
      trailingStopEnabled: strategySource.trailingStopEnabled,
      trailingStopPercent:
          double.tryParse(_trailingStopPercentController.text) ?? 3.0,
      rsiPeriod: int.tryParse(_rsiPeriodController.text) ?? 14,
      rocPeriod: int.tryParse(_rocPeriodController.text) ?? 9,
      smaPeriodFast: int.tryParse(_smaFastController.text) ?? 10,
      smaPeriodSlow: int.tryParse(_smaSlowController.text) ?? 30,
      marketIndexSymbol: _marketIndexController.text,
      maxPositionSize: int.tryParse(_maxPositionSizeController.text) ?? 100,
      maxPortfolioConcentration:
          (double.tryParse(_maxPortfolioConcentrationController.text) ?? 50.0) /
              100.0,
      totalCapitalBudgetPercent:
          (double.tryParse(_totalCapitalBudgetPercentController.text) ?? 50.0) /
              100.0,
      dailyTradeLimit: int.tryParse(_dailyTradeLimitController.text) ?? 5,
      minSignalStrength: (strategySource.requireAllIndicatorsGreen)
          ? 100.0
          : (double.tryParse(_minSignalStrengthController.text) ?? 50.0),
      requireAllIndicatorsGreen: strategySource.requireAllIndicatorsGreen,
      timeBasedExitEnabled: strategySource.timeBasedExitEnabled,
      timeBasedExitMinutes:
          int.tryParse(_timeBasedExitMinutesController.text) ?? 30,
      marketCloseExitEnabled: strategySource.marketCloseExitEnabled,
      marketCloseExitMinutes:
          int.tryParse(_marketCloseExitMinutesController.text) ?? 15,
      enablePartialExits: strategySource.enablePartialExits,
      exitStages: List.from(strategySource.exitStages),
      enableDynamicPositionSizing: strategySource.enableDynamicPositionSizing,
      riskPerTrade:
          (double.tryParse(_riskPerTradeController.text) ?? 1.0) / 100.0,
      atrMultiplier: double.tryParse(_atrMultiplierController.text) ?? 2.0,
      customIndicators: List.from(strategySource.customIndicators),
      symbolFilter: List.from(strategySource.symbolFilter),
      enableSectorLimits: strategySource.enableSectorLimits,
      maxSectorExposure:
          (double.tryParse(_maxSectorExposureController.text) ?? 20.0) / 100.0,
      enableCorrelationChecks: strategySource.enableCorrelationChecks,
      maxCorrelation:
          (double.tryParse(_maxCorrelationController.text) ?? 70.0) / 100.0,
      enableVolatilityFilters: strategySource.enableVolatilityFilters,
      minVolatility:
          (double.tryParse(_minVolatilityController.text) ?? 0.0) / 100.0,
      maxVolatility:
          (double.tryParse(_maxVolatilityController.text) ?? 100.0) / 100.0,
      enableDrawdownProtection: strategySource.enableDrawdownProtection,
      maxDrawdown:
          (double.tryParse(_maxDrawdownController.text) ?? 10.0) / 100.0,
      reduceSizeOnRiskOff: strategySource.reduceSizeOnRiskOff,
      macroRiskOffPolicy: strategySource.macroRiskOffPolicy,
      riskOffSizeReduction:
          (double.tryParse(_riskOffSizeReductionController.text) ?? 50.0) /
              100.0,
      rsiExitEnabled: strategySource.rsiExitEnabled,
      rsiExitThreshold:
          double.tryParse(_rsiExitThresholdController.text) ?? 80.0,
      signalStrengthExitEnabled: strategySource.signalStrengthExitEnabled,
      signalStrengthExitThreshold:
          double.tryParse(_signalStrengthExitThresholdController.text) ?? 40.0,
      gexExitEnabled: strategySource.gexExitEnabled,
      gexExitThreshold:
          (double.tryParse(_gexExitThresholdController.text) ?? 0.0) * 1e6,
      enableGexStructuralStops: strategySource.enableGexStructuralStops,
      enableTrailingPeakStop: strategySource.enableTrailingPeakStop,
      trailingPeakStopPercent:
          double.tryParse(_trailingPeakStopPercentController.text) ?? 15.0,
      enableTimeThetaStop: strategySource.enableTimeThetaStop,
      minDteStopDays: int.tryParse(_minDteStopDaysController.text) ?? 7,
      stalledSessionsStopLimit:
          int.tryParse(_stalledSessionsStopLimitController.text) ?? 3,
      enableMacroRegimeStop: strategySource.enableMacroRegimeStop,
      enableCatastrophicStop: strategySource.enableCatastrophicStop,
      catastrophicStopPercent:
          double.tryParse(_catastrophicStopPercentController.text) ?? 30.0,
      dynamicAtrStopsEnabled: strategySource.dynamicAtrStopsEnabled,
      atrStopMultiplier:
          double.tryParse(_atrStopMultiplierController.text) ?? 1.5,
      atrProfitMultiplier:
          double.tryParse(_atrProfitMultiplierController.text) ?? 3.0,
      atrRatchetEnabled: strategySource.atrRatchetEnabled,
    );

    return AgenticTradingConfig(
      strategyConfig: strategyConfig,
      autoTradeEnabled: configSource.autoTradeEnabled,
      tradingMode: configSource.tradingMode,
      autoTradeCooldownMinutes:
          int.tryParse(_autoTradeCooldownController.text) ?? 60,
      checkIntervalMinutes: int.tryParse(_checkIntervalController.text) ?? 5,
      allowPreMarketTrading: configSource.allowPreMarketTrading,
      allowAfterHoursTrading: configSource.allowAfterHoursTrading,
      notifyOnBuy: configSource.notifyOnBuy,
      notifyOnTakeProfit: configSource.notifyOnTakeProfit,
      notifyOnStopLoss: configSource.notifyOnStopLoss,
      notifyOnEmergencyStop: configSource.notifyOnEmergencyStop,
      notifyOnMissedExit: configSource.notifyOnMissedExit,
      notifyDailySummary: configSource.notifyDailySummary,
      paperTradingMode: configSource.paperTradingMode,
      paperQuoteSource: configSource.paperQuoteSource,
      liveAccountPin: configSource.liveAccountPin,
      autoDemoteToPaperOnDrift: configSource.autoDemoteToPaperOnDrift,
      earningsBlackoutEnabled: configSource.earningsBlackoutEnabled,
      earningsBlackoutDays: configSource.earningsBlackoutDays,
      macroEventBlackoutEnabled: configSource.macroEventBlackoutEnabled,
      macroPreEventMinutes: configSource.macroPreEventMinutes,
      macroPostEventMinutes: configSource.macroPostEventMinutes,
      enableSectorBreadthFilter: configSource.enableSectorBreadthFilter,
      preEarningsIvHarvesterEnabled: configSource.preEarningsIvHarvesterEnabled,
      preEarningsIvEntryMinDays: configSource.preEarningsIvEntryMinDays,
      preEarningsIvEntryMaxDays: configSource.preEarningsIvEntryMaxDays,
      preEarningsIvExitHoursBefore: configSource.preEarningsIvExitHoursBefore,
      coveredCallHarvestingEnabled: configSource.coveredCallHarvestingEnabled,
      cashSecuredPutHarvestingEnabled:
          configSource.cashSecuredPutHarvestingEnabled,
      yieldTargetDeltaMin: configSource.yieldTargetDeltaMin,
      yieldTargetDeltaMax: configSource.yieldTargetDeltaMax,
      yieldMinDte: configSource.yieldMinDte,
      yieldMaxDte: configSource.yieldMaxDte,
      yieldMinAnnualizedPercent: configSource.yieldMinAnnualizedPercent,
      yieldAutoRollEnabled: configSource.yieldAutoRollEnabled,
      stocksAutoTradeEnabled: configSource.stocksAutoTradeEnabled,
      singleLegOptionsAutoEnabled: configSource.singleLegOptionsAutoEnabled,
      directionalOptionsEnabled: configSource.directionalOptionsEnabled,
      optionsTargetDeltaMin: configSource.optionsTargetDeltaMin,
      optionsTargetDeltaMax: configSource.optionsTargetDeltaMax,
      optionsMinDte: configSource.optionsMinDte,
      optionsMaxDte: configSource.optionsMaxDte,
      optionsMaxIvRank: configSource.optionsMaxIvRank,
      optionsMaxSpreadPercent: configSource.optionsMaxSpreadPercent,
      optionsMaxPremiumRisk: configSource.optionsMaxPremiumRisk,
      optionsCollarPercent: configSource.optionsCollarPercent,
      optionsTakeProfitPercent: configSource.optionsTakeProfitPercent,
      optionsStopLossPercent: configSource.optionsStopLossPercent,
      optionsMinExitDte: configSource.optionsMinExitDte,
      optionsPinProximityPercent: configSource.optionsPinProximityPercent,
      requireApproval: configSource.requireApproval,
      tradeStrategyTemplateId: _selectedTemplateId,
    );
  }

  void _saveSettings() async {
    // Only validate, don't show snackbar for auto-saves
    if (!(_formKey.currentState?.validate() ?? true)) {
      debugPrint('Auto-trade settings not saved: a field failed validation');
      return;
    }

    try {
      final agenticTradingProvider =
          Provider.of<AgenticTradingProvider>(context, listen: false);

      // Force paper trading mode if no brokerage service is linked
      if (widget.service == null) {
        // _switchValues['paperTradingMode'] = true; // Use provider directly
      }

      final newConfig = _createFullConfigFromSettings(agenticTradingProvider);

      await agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);

      // Update local user object to ensure persistence when navigating back/forth
      // if the parent widget holds the User object
      if (widget.user.agenticTradingConfig != null) {
        // Can't easily update fields in place, so recreate.
        // Note: Using setState isn't strictly required for *this* widget since we already have the state,
        // but it's good for consistency if we used widget.user in build.
        widget.user.agenticTradingConfig = newConfig;
      } else {
        widget.user.agenticTradingConfig = newConfig;
      }
    } catch (e) {
      debugPrint('Error auto-saving settings: $e');
    }
  }

  String _orderKey(Map<String, dynamic> order) =>
      '${order['symbol']}_${order['action']}';

  Future<void> _rejectOrder(
      AgenticTradingProvider provider, Map<String, dynamic> order) async {
    final key = _orderKey(order);
    if (!_busyOrders.add(key)) return;
    setState(() {});
    try {
      await provider.rejectOrder(order, userDocRef: widget.userDocRef);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(SnackBar(
          content: Text('Rejected ${order['action']} ${order['symbol']}'),
          behavior: SnackBarBehavior.floating,
        ));
    } finally {
      _busyOrders.remove(key);
      if (mounted) setState(() {});
    }
  }

  Future<void> _approveOrder(BuildContext context,
      AgenticTradingProvider provider, Map<String, dynamic> order) async {
    final key = _orderKey(order);
    if (!_busyOrders.add(key)) return;
    setState(() {});
    try {
      await _placeApprovedOrder(context, provider, order);
    } finally {
      _busyOrders.remove(key);
      if (mounted) setState(() {});
    }
  }

  Future<void> _placeApprovedOrder(BuildContext context,
      AgenticTradingProvider provider, Map<String, dynamic> order) async {
    final brokerageUserStore =
        Provider.of<BrokerageUserStore>(context, listen: false);
    final accountStore = Provider.of<AccountStore>(context, listen: false);
    final paperTradingStore =
        Provider.of<PaperTradingStore>(context, listen: false);
    final isPaperMode = provider.config.paperTradingMode;

    if (!isPaperMode && brokerageUserStore.items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to brokerage first')),
      );
      return;
    }
    final brokerageUser = brokerageUserStore.items.isNotEmpty
        ? brokerageUserStore.items[brokerageUserStore.currentUserIndex]
        : null;

    var account =
        accountStore.items.isNotEmpty ? accountStore.items.first : null;
    if (!isPaperMode && account == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No brokerage account found')),
      );
      return;
    }

    final symbol = (order['symbol'] as String).toUpperCase();
    final heldQuantity = isPaperMode
        ? paperTradingStore.positions
            .where((p) => p.instrumentObj?.symbol.toUpperCase() == symbol)
            .fold<double>(0, (total, p) => total + (p.quantity ?? 0))
        : Provider.of<InstrumentPositionStore>(context, listen: false)
            .items
            .where((p) => p.instrumentObj?.symbol.toUpperCase() == symbol)
            .fold<double>(0, (total, p) => total + (p.quantity ?? 0));

    final messenger = ScaffoldMessenger.of(context);
    final approved = await provider.approveOrder(
      order,
      brokerageUser: brokerageUser,
      account: account,
      brokerageService: widget.service,
      userDocRef: widget.userDocRef,
      paperTradingStore: paperTradingStore,
      heldQuantity: heldQuantity,
      quoteStore: Provider.of<QuoteStore>(context, listen: false),
    );
    if (!mounted) return;
    messenger
      ..clearSnackBars()
      ..showSnackBar(SnackBar(
        content: Text(approved
            ? 'Approved ${order['action']} ${order['symbol']}'
            : "Couldn't approve ${order['symbol']}. See the Activity Log."),
        behavior: SnackBarBehavior.floating,
      ));
  }

  void _addCustomIndicator() async {
    final result = await Navigator.push<CustomIndicatorConfig>(
      context,
      MaterialPageRoute(
        builder: (context) => const CustomIndicatorPage(),
      ),
    );

    if (!mounted) return;

    if (result != null) {
      final provider =
          Provider.of<AgenticTradingProvider>(context, listen: false);
      final newIndicators = List<CustomIndicatorConfig>.from(
          provider.config.strategyConfig.customIndicators)
        ..add(result);

      final newConfig = _createFullConfigFromSettings(provider,
          baseConfig: provider.config.copyWith(
              strategyConfig: provider.config.strategyConfig
                  .copyWith(customIndicators: newIndicators)));
      provider.updateConfig(newConfig, widget.userDocRef);
    }
  }

  void _editCustomIndicator(CustomIndicatorConfig indicator) async {
    final result = await Navigator.push<CustomIndicatorConfig>(
      context,
      MaterialPageRoute(
        builder: (context) => CustomIndicatorPage(indicator: indicator),
      ),
    );

    if (!mounted) return;

    if (result != null) {
      final provider =
          Provider.of<AgenticTradingProvider>(context, listen: false);
      final newIndicators = List<CustomIndicatorConfig>.from(
          provider.config.strategyConfig.customIndicators);
      final index = newIndicators.indexWhere((i) => i.id == indicator.id);
      if (index != -1) {
        newIndicators[index] = result;
        final newConfig = _createFullConfigFromSettings(provider,
            baseConfig: provider.config.copyWith(
                strategyConfig: provider.config.strategyConfig
                    .copyWith(customIndicators: newIndicators)));
        provider.updateConfig(newConfig, widget.userDocRef);
      }
    }
  }

  void _removeCustomIndicator(CustomIndicatorConfig indicator) {
    final provider =
        Provider.of<AgenticTradingProvider>(context, listen: false);
    final newIndicators = List<CustomIndicatorConfig>.from(
        provider.config.strategyConfig.customIndicators)
      ..removeWhere((i) => i.id == indicator.id);

    final newConfig = _createFullConfigFromSettings(provider,
        baseConfig: provider.config.copyWith(
            strategyConfig: provider.config.strategyConfig
                .copyWith(customIndicators: newIndicators)));
    provider.updateConfig(newConfig, widget.userDocRef);
  }

  void _loadFromTemplate(TradeStrategyTemplate template) {
    setState(() {
      _selectedTemplateId = template.id;
      _hasScrolledToTemplate = false;
      _interval = template.config.interval;

      _takeProfitPercentController.text =
          template.config.takeProfitPercent.toString();
      _stopLossPercentController.text =
          template.config.stopLossPercent.toString();
      _trailingStopPercentController.text =
          template.config.trailingStopPercent.toString();

      _tradeQuantityController.text = template.config.tradeQuantity.toString();
      _targetDollarAllocationController.text =
          template.config.targetDollarAllocation.toString();
      _maxPositionSizeController.text =
          template.config.maxPositionSize.toString();

      double maxPortfolioConcentration =
          template.config.maxPortfolioConcentration * 100;
      _maxPortfolioConcentrationController.text =
          maxPortfolioConcentration % 1 == 0
              ? maxPortfolioConcentration.toInt().toString()
              : maxPortfolioConcentration.toString();

      double totalBudget = template.config.totalCapitalBudgetPercent * 100;
      _totalCapitalBudgetPercentController.text = totalBudget % 1 == 0
          ? totalBudget.toInt().toString()
          : totalBudget.toString();

      _dailyTradeLimitController.text =
          template.config.dailyTradeLimit.toString();

      _rsiPeriodController.text = template.config.rsiPeriod.toString();
      _smaFastController.text = template.config.smaPeriodFast.toString();
      _smaSlowController.text = template.config.smaPeriodSlow.toString();
      _marketIndexController.text = template.config.marketIndexSymbol;

      double maxSector = template.config.maxSectorExposure * 100;
      _maxSectorExposureController.text = maxSector % 1 == 0
          ? maxSector.toInt().toString()
          : maxSector.toString();

      double maxCorr = template.config.maxCorrelation * 100;
      _maxCorrelationController.text =
          maxCorr % 1 == 0 ? maxCorr.toInt().toString() : maxCorr.toString();

      double minVol = template.config.minVolatility * 100;
      _minVolatilityController.text =
          minVol % 1 == 0 ? minVol.toInt().toString() : minVol.toString();

      double maxVol = template.config.maxVolatility * 100;
      _maxVolatilityController.text =
          maxVol % 1 == 0 ? maxVol.toInt().toString() : maxVol.toString();

      double maxDrawdown = template.config.maxDrawdown * 100;
      _maxDrawdownController.text = maxDrawdown % 1 == 0
          ? maxDrawdown.toInt().toString()
          : maxDrawdown.toString();

      _rsiExitThresholdController.text =
          template.config.rsiExitThreshold.toString();
      _signalStrengthExitThresholdController.text =
          template.config.signalStrengthExitThreshold.toString();

      _minSignalStrengthController.text =
          template.config.requireAllIndicatorsGreen
              ? '100'
              : template.config.minSignalStrength.toString();

      _timeBasedExitMinutesController.text =
          template.config.timeBasedExitMinutes.toString();
      _marketCloseExitMinutesController.text =
          template.config.marketCloseExitMinutes.toString();

      _riskPerTradeController.text =
          (template.config.riskPerTrade * 100).toString();
      _atrMultiplierController.text = template.config.atrMultiplier.toString();
      _rocPeriodController.text = template.config.rocPeriod.toString();
      _trailingPeakStopPercentController.text =
          template.config.trailingPeakStopPercent.toString();
      _atrStopMultiplierController.text =
          template.config.atrStopMultiplier.toString();
      _atrProfitMultiplierController.text =
          template.config.atrProfitMultiplier.toString();
      _minDteStopDaysController.text =
          template.config.minDteStopDays.toString();
      _stalledSessionsStopLimitController.text =
          template.config.stalledSessionsStopLimit.toString();
      _catastrophicStopPercentController.text =
          template.config.catastrophicStopPercent.toString();
      final riskOffPct = template.config.riskOffSizeReduction * 100;
      _riskOffSizeReductionController.text = riskOffPct % 1 == 0
          ? riskOffPct.toInt().toString()
          : riskOffPct.toString();
      _gexExitThresholdController.text =
          (template.config.gexExitThreshold / 1e6).toString();

      _symbolFilter = List.from(template.config.symbolFilter);
    });

    final provider =
        Provider.of<AgenticTradingProvider>(context, listen: false);

    final baseStrategy = provider.config.strategyConfig.copyWith(
      initialCapital: template.config.initialCapital,
      enabledIndicators: template.config.enabledIndicators,
      customIndicators: template.config.customIndicators,
      exitStages: template.config.exitStages,
      trailingStopEnabled: template.config.trailingStopEnabled,
      requireAllIndicatorsGreen: template.config.requireAllIndicatorsGreen,
      timeBasedExitEnabled: template.config.timeBasedExitEnabled,
      marketCloseExitEnabled: template.config.marketCloseExitEnabled,
      enablePartialExits: template.config.enablePartialExits,
      enableDynamicPositionSizing: template.config.enableDynamicPositionSizing,
      enableSectorLimits: template.config.enableSectorLimits,
      enableCorrelationChecks: template.config.enableCorrelationChecks,
      enableVolatilityFilters: template.config.enableVolatilityFilters,
      enableDrawdownProtection: template.config.enableDrawdownProtection,
      rsiExitEnabled: template.config.rsiExitEnabled,
      signalStrengthExitEnabled: template.config.signalStrengthExitEnabled,
      interval: template.config.interval,
      symbolFilter: _symbolFilter,
    );

    final newConfig = _createFullConfigFromSettings(provider,
        baseConfig: provider.config.copyWith(
            strategyConfig: baseStrategy, selectedTemplateId: template.id));

    provider.updateConfig(newConfig, widget.userDocRef);
  }

  void _showSaveTemplateDialog(BuildContext context) {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();
    final provider = Provider.of<BacktestingProvider>(context, listen: false);
    final agenticProvider =
        Provider.of<AgenticTradingProvider>(context, listen: false);

    bool isEditing = false;
    bool isDefault = false;
    TradeStrategyTemplate? existingTemplate;

    if (_selectedTemplateId != null) {
      try {
        existingTemplate =
            provider.templates.firstWhere((t) => t.id == _selectedTemplateId);
        nameController.text = existingTemplate.name;
        descriptionController.text = existingTemplate.description;
        isEditing = true;
        isDefault = existingTemplate.id.startsWith('default_');
      } catch (_) {}
    }

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, dialogSetState) {
          final colorScheme = Theme.of(context).colorScheme;
          return AlertDialog(
            title: Row(
              children: [
                Icon(
                  isEditing && !isDefault ? Icons.edit : Icons.save,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(isEditing && !isDefault
                    ? 'Edit Strategy'
                    : 'Save Strategy'),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isDefault)
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color:
                          colorScheme.primaryContainer.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: colorScheme.primary.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline,
                            size: 20, color: colorScheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Default templates cannot be modified directly. A copy will be created.',
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(
                    labelText: 'Strategy Name',
                    border: OutlineInputBorder(),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  ),
                  textCapitalization: TextCapitalization.words,
                  onChanged: (value) => dialogSetState(() {}),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Description (Optional)',
                    border: OutlineInputBorder(),
                    contentPadding:
                        EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  ),
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 3,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              if (isEditing && !isDefault)
                TextButton(
                  onPressed: nameController.text.isEmpty
                      ? null
                      : () {
                          final currentConfig =
                              _createConfigFromCurrentSettings(agenticProvider);
                          final createdAt =
                              existingTemplate?.createdAt ?? DateTime.now();

                          final template = TradeStrategyTemplate(
                            id: _selectedTemplateId!,
                            name: nameController.text,
                            description: descriptionController.text,
                            config: currentConfig,
                            createdAt: createdAt,
                          );

                          provider.saveTemplate(template);
                          Navigator.pop(dialogContext);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text(
                                    'Updated strategy "${template.name}"')),
                          );
                        },
                  child: const Text('Update'),
                ),
              FilledButton(
                onPressed: nameController.text.isEmpty
                    ? null
                    : () {
                        // Check for duplicate names if saving as new
                        final nameExists = provider.templates.any((t) =>
                            t.name.toLowerCase() ==
                                nameController.text.trim().toLowerCase() &&
                            t.id != _selectedTemplateId);

                        if (nameExists) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                  'A strategy with this name already exists. Please choose a different name.'),
                              backgroundColor: Colors.red,
                            ),
                          );
                          return;
                        }

                        final currentConfig =
                            _createConfigFromCurrentSettings(agenticProvider);
                        final template = TradeStrategyTemplate(
                          id: DateTime.now().millisecondsSinceEpoch.toString(),
                          name: nameController.text,
                          description: descriptionController.text,
                          config: currentConfig,
                          createdAt: DateTime.now(),
                        );

                        provider.saveTemplate(template);
                        setState(() {
                          _selectedTemplateId = template.id;
                        });
                        Navigator.pop(dialogContext);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content: Text(
                                  'Saved new strategy "${template.name}"')),
                        );
                      },
                child: Text(isEditing && !isDefault ? 'Save as New' : 'Save'),
              ),
            ],
          );
        },
      ),
    );
  }

  TradeStrategyConfig _createConfigFromCurrentSettings(
      AgenticTradingProvider provider) {
    // We use provider config + controllers
    final strategySource = provider.config.strategyConfig;
    return TradeStrategyConfig(
      startDate: strategySource.startDate ??
          DateTime.now().subtract(const Duration(days: 30)),
      endDate: strategySource.endDate ?? DateTime.now(),
      initialCapital: strategySource.initialCapital ?? 10000.0,
      interval: strategySource.interval, // ??_interval,
      enabledIndicators:
          Map<String, bool>.from(strategySource.enabledIndicators),
      takeProfitPercent:
          double.tryParse(_takeProfitPercentController.text) ?? 10.0,
      stopLossPercent: double.tryParse(_stopLossPercentController.text) ?? 5.0,
      trailingStopEnabled: strategySource.trailingStopEnabled,
      trailingStopPercent:
          double.tryParse(_trailingStopPercentController.text) ?? 3.0,
      rsiPeriod: int.tryParse(_rsiPeriodController.text) ?? 14,
      rocPeriod: int.tryParse(_rocPeriodController.text) ?? 9,
      smaPeriodFast: int.tryParse(_smaFastController.text) ?? 10,
      smaPeriodSlow: int.tryParse(_smaSlowController.text) ?? 30,
      marketIndexSymbol: _marketIndexController.text,
      maxPositionSize: int.tryParse(_maxPositionSizeController.text) ?? 100,
      maxPortfolioConcentration:
          (double.tryParse(_maxPortfolioConcentrationController.text) ?? 50.0) /
              100.0,
      totalCapitalBudgetPercent:
          (double.tryParse(_totalCapitalBudgetPercentController.text) ?? 50.0) /
              100.0,
      dailyTradeLimit: int.tryParse(_dailyTradeLimitController.text) ?? 5,
      minSignalStrength:
          double.tryParse(_minSignalStrengthController.text) ?? 50.0,
      requireAllIndicatorsGreen: strategySource.requireAllIndicatorsGreen,
      timeBasedExitEnabled: strategySource.timeBasedExitEnabled,
      timeBasedExitMinutes:
          int.tryParse(_timeBasedExitMinutesController.text) ?? 0,
      marketCloseExitEnabled: strategySource.marketCloseExitEnabled,
      marketCloseExitMinutes:
          int.tryParse(_marketCloseExitMinutesController.text) ?? 15,
      enablePartialExits: strategySource.enablePartialExits,
      exitStages: List.from(strategySource.exitStages),
      enableDynamicPositionSizing: strategySource.enableDynamicPositionSizing,
      riskPerTrade: (double.tryParse(_riskPerTradeController.text) ?? 1.0) /
          100.0, // Convert % to decimal
      atrMultiplier: double.tryParse(_atrMultiplierController.text) ?? 2.0,
      customIndicators: List.from(strategySource.customIndicators),
      symbolFilter: List.from(_symbolFilter),
      tradeQuantity: int.tryParse(_tradeQuantityController.text) ?? 1,
      targetDollarAllocation:
          double.tryParse(_targetDollarAllocationController.text) ?? 500.0,
      positionSizingMode: strategySource.positionSizingMode,
      positionLimitMode: strategySource.positionLimitMode,
      // Risk Controls
      enableSectorLimits: strategySource.enableSectorLimits,
      maxSectorExposure:
          (double.tryParse(_maxSectorExposureController.text) ?? 20.0) / 100.0,
      enableCorrelationChecks: strategySource.enableCorrelationChecks,
      maxCorrelation:
          (double.tryParse(_maxCorrelationController.text) ?? 70.0) / 100.0,
      enableVolatilityFilters: strategySource.enableVolatilityFilters,
      minVolatility:
          (double.tryParse(_minVolatilityController.text) ?? 0.0) / 100.0,
      maxVolatility:
          (double.tryParse(_maxVolatilityController.text) ?? 100.0) / 100.0,
      enableDrawdownProtection: strategySource.enableDrawdownProtection,
      maxDrawdown:
          (double.tryParse(_maxDrawdownController.text) ?? 10.0) / 100.0,
      // Technical Exits
      rsiExitEnabled: strategySource.rsiExitEnabled,
      rsiExitThreshold:
          double.tryParse(_rsiExitThresholdController.text) ?? 80.0,
      signalStrengthExitEnabled: strategySource.signalStrengthExitEnabled,
      signalStrengthExitThreshold:
          double.tryParse(_signalStrengthExitThresholdController.text) ?? 40.0,
      gexExitEnabled: strategySource.gexExitEnabled,
      gexExitThreshold:
          (double.tryParse(_gexExitThresholdController.text) ?? 0.0) * 1e6,
    );
  }

  double? _getPortfolioEquity(
    BuildContext context,
    AgenticTradingProvider provider,
  ) {
    AccountStore? accountStore;
    try {
      accountStore = Provider.of<AccountStore>(context, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
    double? equity;
    if (provider.config.paperTradingMode) {
      try {
        final paperStore =
            Provider.of<PaperTradingStore>(context, listen: false);
        if (paperStore.equity > 0) {
          equity = paperStore.equity;
        }
      } on ProviderNotFoundException {
        // PaperTradingStore optional in widget tests
      }
    }
    equity ??= accountStore.selectedAccount?.totalValue ??
        accountStore.selectedAccount?.buyingPower ??
        accountStore.selectedAccount?.portfolioCash;
    if (equity == null || equity <= 0) return null;
    return equity;
  }

  String? _formattedCapitalBudgetCap(
    BuildContext context,
    AgenticTradingProvider provider,
  ) {
    AccountStore? accountStore;
    try {
      accountStore = Provider.of<AccountStore>(context);
    } on ProviderNotFoundException {
      return null;
    }
    if (!accountStore.showBalances) {
      return r'$••••••';
    }
    final equity = _getPortfolioEquity(context, provider);
    if (equity == null || equity <= 0) return null;
    final cap = equity *
        provider.config.strategyConfig.totalCapitalBudgetPercent
            .clamp(0.0, 1.0);
    return NumberFormat.simpleCurrency(decimalDigits: 0).format(cap);
  }

  Future<void> _handleCapitalAllocationChanged(
    AgenticTradingProvider provider,
    double concentrationFraction,
  ) async {
    final pct = (concentrationFraction.clamp(0.05, 1.0) * 100);
    setState(() {
      _totalCapitalBudgetPercentController.text =
          pct % 1 == 0 ? pct.toInt().toString() : pct.toStringAsFixed(1);
      final currentConcentration =
          double.tryParse(_maxPortfolioConcentrationController.text) ?? 50.0;
      if (currentConcentration > pct) {
        _maxPortfolioConcentrationController.text =
            pct % 1 == 0 ? pct.toInt().toString() : pct.toStringAsFixed(1);
      }
    });
    await provider.applyCapitalAllocation(
        concentrationFraction, widget.userDocRef);
  }

  Future<void> _handleRiskComfortChanged(
    AgenticTradingProvider provider,
    RiskComfortLevel level,
  ) async {
    setState(() {
      _stopLossPercentController.text = level.stopLossPercent.toString();
      _takeProfitPercentController.text = level.takeProfitPercent.toString();
      _tradeQuantityController.text = level.tradeQuantity.toString();
      _riskPerTradeController.text = (level.riskPerTrade * 100).toString();
    });
    await provider.applyRiskComfortLevel(level, widget.userDocRef);
  }

  void _openBetaLabs() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BetaLabsWidget(
          user: widget.user,
          userDocRef: widget.userDocRef,
          userRole: widget.user.role,
          featureAccessService: _featureAccessService,
          service: widget.service,
        ),
      ),
    ).then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_mainScrollController.hasClients) {
              _mainScrollController.animateTo(
                0,
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOutCubic,
              );
            }
          },
          child: const SizedBox(
            width: double.infinity,
            child: Text('Automated Trading'),
          ),
        ),
      ),
      body: GestureDetector(
        onTap: () {
          FocusScope.of(context).unfocus();
        },
        child: Consumer2<AgenticTradingProvider, BrokerageUserStore>(
          builder:
              (context, agenticTradingProvider, brokerageUserStore, child) {
            final selectedBrokerage = brokerageUserStore.currentUser;
            final hasBrokerage = selectedBrokerage != null;
            final hasSupportedBrokerage =
                AgenticTradingProvider.supportsAutoTradingBrokerage(
                    selectedBrokerage?.source);
            final hasPaperQuoteSource =
                AgenticTradingProvider.resolvePaperQuoteUser(
                      userStore: brokerageUserStore,
                      source: agenticTradingProvider.config.paperQuoteSource,
                    ) !=
                    null;
            final isSimplified = agenticTradingProvider.uiMode ==
                AgenticTradingUiMode.simplified;
            final statusHeader =
                _buildStatusHeader(context, agenticTradingProvider);
            final monitoringCard =
                _buildMonitoringCard(context, agenticTradingProvider);
            final entryReadiness =
                _buildEntryReadiness(context, agenticTradingProvider);

            return Form(
              key: _formKey,
              child: SingleChildScrollView(
                controller: _mainScrollController,
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  children: [
                    if (!hasSupportedBrokerage)
                      _buildBrokeragePrerequisite(
                        context,
                        hasBrokerage: hasBrokerage,
                        hasPaperQuoteSource: hasPaperQuoteSource,
                      ),
                    if (isSimplified) ...[
                      SimplifiedTradingControlsWidget(
                        config: agenticTradingProvider.config,
                        selectedTemplateId: _selectedTemplateId,
                        emergencyStopActivated:
                            agenticTradingProvider.emergencyStopActivated,
                        isAgenticTradingEnabled: _isAgenticTradingEnabled,
                        formattedDollarCap: _formattedCapitalBudgetCap(
                          context,
                          agenticTradingProvider,
                        ),
                        masterControlCard: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            statusHeader,
                            monitoringCard,
                          ],
                        ),
                        onApplyArchetype: _applyArchetype,
                        onInspectArchetype: (archetype) {
                          final isSelected = _selectedTemplateId ==
                                  'default_${archetype.id}' ||
                              _selectedTemplateId == archetype.id;
                          final isLocked =
                              archetype.tradingMode == TradingMode.reasoning &&
                                  !_isAgenticTradingEnabled;
                          StrategyArchetypeDetailBottomSheet.show(
                            context: context,
                            archetype: archetype,
                            isCurrentlyActive: isSelected,
                            isLocked: isLocked,
                            onUnlock: _openBetaLabs,
                            onApply: _applyArchetype,
                            onClone: _cloneArchetypeToTemplate,
                          );
                        },
                        onCapitalAllocationChanged: (fraction) =>
                            _handleCapitalAllocationChanged(
                          agenticTradingProvider,
                          fraction,
                        ),
                        onRiskComfortChanged: (level) =>
                            _handleRiskComfortChanged(
                          agenticTradingProvider,
                          level,
                        ),
                        onActivateEmergencyStop: () async {
                          await agenticTradingProvider.activateEmergencyStop(
                            userDocRef: widget.userDocRef,
                          );
                        },
                        onSwitchToQuantPro: () {
                          unawaited(agenticTradingProvider
                              .setUiMode(AgenticTradingUiMode.quantPro));
                        },
                      ),
                      const SizedBox(height: 16),
                      entryReadiness,
                    ] else ...[
                      statusHeader,
                      monitoringCard,
                      entryReadiness,
                      const SizedBox(height: 16),
                      // _buildSignalQueue(context, agenticTradingProvider),
                      QuantProSettingsView(
                        templateListSection: _buildTemplateList(context),
                        executionSettingsSection: _buildExecutionSettings(
                            context, agenticTradingProvider),
                        riskManagementSection: _buildRiskManagement(
                            context, agenticTradingProvider,
                            key: _riskManagementKey,
                            initiallyExpanded: const {
                              'riskManagement',
                              'capitalBudget',
                              'earningsBlackout',
                              'macroBlackout',
                              'sectorVelocity',
                            }.contains(widget.initialSection)),
                        entryStrategiesSection: _buildEntryStrategies(
                            context, agenticTradingProvider,
                            initiallyExpanded:
                                widget.initialSection == 'entryStrategies',
                            key: _entryStrategiesKey),
                        exitStrategiesSection: _buildExitStrategies(
                            context, agenticTradingProvider),
                        optionsAutoTradingSection: _buildOptionsAutoTrading(
                            context, agenticTradingProvider),
                        notificationSettingsSection: _buildNotificationSettings(
                            context, agenticTradingProvider),
                        backtestingSection:
                            _buildBacktesting(context, agenticTradingProvider),
                        onSwitchToSimplified: () {
                          unawaited(agenticTradingProvider
                              .setUiMode(AgenticTradingUiMode.simplified));
                        },
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBrokeragePrerequisite(
    BuildContext context, {
    required bool hasBrokerage,
    required bool hasPaperQuoteSource,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.link, size: 18, color: colorScheme.onSecondaryContainer),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              hasPaperQuoteSource
                  ? 'Paper quotes use the configured source, independently of the account you are viewing. Live orders use the active account and require Robinhood, Schwab, or Public.com.'
                  : hasBrokerage
                      ? 'No supported Paper quote source is available in this device account list. Reconnect Robinhood, Schwab, or Public.com, or choose Automatic in Execution Settings.'
                      : 'Connect a Robinhood, Schwab, or Public.com account on this device to provide Paper quotes or enable automated Live execution. You can configure your strategy now.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSecondaryContainer,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEntryReadiness(
    BuildContext context,
    AgenticTradingProvider provider,
  ) {
    final config = provider.config;
    final strategy = config.strategyConfig;
    final activeIndicatorCount =
        strategy.enabledIndicators.values.where((enabled) => enabled).length +
            strategy.customIndicators.length;
    final isReasoningActive =
        config.tradingMode == TradingMode.reasoning && _isAgenticTradingEnabled;
    if (isReasoningActive || activeIndicatorCount > 0) {
      return const SizedBox.shrink();
    }

    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.tertiaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.tertiary.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.info_outline, color: colorScheme.tertiary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Entry rules need setup',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.onTertiaryContainer,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Systematic mode has no active indicators, so signals cannot pass. Start with three core indicators and a 50% minimum. Auto-trading stays off.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: colorScheme.onTertiaryContainer,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            onPressed: () async {
              const starterIndicators = {
                'priceMovement',
                'marketDirection',
                'macd',
              };
              final enabledIndicators =
                  Map<String, bool>.from(strategy.enabledIndicators);
              for (final key in enabledIndicators.keys) {
                enabledIndicators[key] = starterIndicators.contains(key);
              }
              _minSignalStrengthController.text = '50';
              _selectedTemplateId = null;

              final updatedStrategy = strategy.copyWith(
                enabledIndicators: enabledIndicators,
                minSignalStrength: 50,
                requireAllIndicatorsGreen: false,
              );
              final updatedConfig = _createFullConfigFromSettings(
                provider,
                baseConfig: config.copyWith(strategyConfig: updatedStrategy),
              );
              await provider.updateConfig(updatedConfig, widget.userDocRef);
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                      'Balanced entry rules applied. Auto-trading remains off.'),
                ),
              );
            },
            icon: const Icon(Icons.tune),
            label: const Text('Apply balanced setup'),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryItem(
    BuildContext context,
    String label,
    String value,
    IconData icon, {
    Color? valueColor,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colorScheme.outline.withValues(alpha: 0.15),
        ),
      ),
      child: Column(
        children: [
          Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              maxLines: 1,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: valueColor,
                fontSize: 14,
              ),
            ),
          ),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTemplateList(BuildContext context) {
    return Consumer<BacktestingProvider>(
      builder: (context, backtestingProvider, child) {
        final agenticTradingProvider =
            Provider.of<AgenticTradingProvider>(context);
        var templates =
            List<TradeStrategyTemplate>.from(backtestingProvider.templates);
        final colorScheme = Theme.of(context).colorScheme;

        // Move selected template to the front
        if (_selectedTemplateId != null) {
          final selectedIndex =
              templates.indexWhere((t) => t.id == _selectedTemplateId);
          if (selectedIndex != -1) {
            final selectedTemplate = templates.removeAt(selectedIndex);
            templates.insert(0, selectedTemplate);
          }
        }

        if (!_hasScrolledToTemplate &&
            templates.isNotEmpty &&
            _selectedTemplateId != null) {
          final index =
              templates.indexWhere((t) => t.id == _selectedTemplateId);
          if (index != -1) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (_templateScrollController.hasClients) {
                // CarouselView items are 312 wide.
                // Index 0 is Save Strategy. Template index i matches children[i+1].
                // We scroll to position the selected template at the start of the view (or near it).
                final targetOffset = (index + 1) * 312.0;

                _templateScrollController.animateTo(
                  targetOffset,
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeInOut,
                );
              }
            });
            _hasScrolledToTemplate = true;
          }
        }

        final isCuratedActive = StrategyArchetypes.curated.any(
          (a) =>
              _selectedTemplateId == 'default_${a.id}' ||
              _selectedTemplateId == a.id,
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Curated Strategy Archetypes Section
            _buildArchetypesSection(context),

            // 2. Strategy Execution Style (Moved from Auto-Trading primary card)
            _buildStrategyStyleSelector(context, agenticTradingProvider),
            const SizedBox(height: 12),

            // 3. AI Strategy Copilot (paired next to Strategy Templates)
            AiStrategyCopilotEntryCard(
              key: const Key('strategy_section_ai_copilot_card'),
              onTap: _openAiStrategyCopilot,
            ),
            const SizedBox(height: 12),

            // 4. Progressive Disclosure: Collapsible Custom & Advanced Strategy Templates
            Card(
              elevation: 0,
              margin: const EdgeInsets.symmetric(horizontal: 4.0),
              color: colorScheme.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: colorScheme.outline.withValues(alpha: 0.12),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                initiallyExpanded: !isCuratedActive,
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colorScheme.secondary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.tune_rounded,
                      size: 20, color: colorScheme.secondary),
                ),
                title: Text(
                  'Strategy Templates',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
                subtitle: Text(
                  '${templates.length} saved and backtested presets',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                trailing: TextButton.icon(
                  onPressed: () {
                    final brokerageUserStore =
                        Provider.of<BrokerageUserStore>(context, listen: false);
                    final brokerageUser = brokerageUserStore.items.isNotEmpty
                        ? brokerageUserStore
                            .items[brokerageUserStore.currentUserIndex]
                        : null;
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => TradingStrategiesPage(
                          currentConfig: _createConfigFromCurrentSettings(
                              agenticTradingProvider),
                          selectedStrategyId: _selectedTemplateId,
                          user: widget.user,
                          userDocRef: widget.userDocRef,
                          brokerageUser: brokerageUser,
                          service: widget.service,
                          onLoadStrategy: (TradeStrategyTemplate template) {
                            _loadFromTemplate(template);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(
                                      'Loaded strategy: ${template.name}')),
                            );
                          },
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.arrow_forward_rounded, size: 14),
                  label: const Text('View All'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
                children: [
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 200,
                    child: CarouselView(
                      controller: _templateScrollController,
                      itemExtent: 312,
                      shrinkExtent: 200,
                      itemSnapping: true,
                      onTap: (index) {
                        if (index == 0) {
                          _showSaveTemplateDialog(context);
                        } else if (index - 1 < templates.length) {
                          _showTemplateDetailsSheet(
                              context, templates[index - 1]);
                        }
                      },
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.all(Radius.circular(16)),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      children: [
                        _buildSaveStrategyCard(context, colorScheme),
                        ...templates.map((template) {
                          final isDefault = template.id.startsWith('default_');
                          final isSelected = template.id == _selectedTemplateId;

                          return _buildStrategyTemplateCard(
                              context, template, isSelected, isDefault);
                        }),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        );
      },
    );
  }

  Widget _buildStrategyStyleSelector(
      BuildContext context, AgenticTradingProvider agenticTradingProvider) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isAgenticEnabled = _isAgenticTradingEnabled;
    final isReasoning =
        agenticTradingProvider.config.tradingMode == TradingMode.reasoning;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 8.0),
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.25),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outline.withValues(alpha: 0.12),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isReasoning ? Icons.psychology : Icons.functions,
                  size: 18,
                  color: isReasoning ? Colors.purple : Colors.teal,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          'Strategy Style',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: colorScheme.onSurface,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Tooltip(
                        message: 'Learn about Strategy Styles',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => _showStrategyStyleDialog(context),
                          child: Icon(
                            Icons.info_outline,
                            size: 16,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (isReasoning
                              ? (isAgenticEnabled
                                  ? Colors.purple
                                  : Colors.orange)
                              : Colors.teal)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: (isReasoning
                                ? (isAgenticEnabled
                                    ? Colors.purple
                                    : Colors.orange)
                                : Colors.teal)
                            .withValues(alpha: 0.25),
                      ),
                    ),
                    child: Text(
                      isReasoning
                          ? (isAgenticEnabled
                              ? 'Agentic AI Active'
                              : 'Agentic Disabled')
                          : 'Systematic Active',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: isReasoning
                            ? (isAgenticEnabled ? Colors.purple : Colors.orange)
                            : Colors.teal,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<TradingMode>(
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                ),
                segments: [
                  const ButtonSegment<TradingMode>(
                    value: TradingMode.systematic,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Systematic Rules'),
                    ),
                    icon: Icon(Icons.functions),
                  ),
                  ButtonSegment<TradingMode>(
                    value: TradingMode.reasoning,
                    enabled: isAgenticEnabled,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('Agentic Reasoning'),
                          if (!isAgenticEnabled) ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.lock_outline, size: 14),
                          ],
                        ],
                      ),
                    ),
                    icon: const Icon(Icons.psychology),
                  ),
                ],
                selected: {
                  isAgenticEnabled
                      ? agenticTradingProvider.config.tradingMode
                      : TradingMode.systematic
                },
                onSelectionChanged: (Set<TradingMode> newSelection) {
                  if (newSelection.first == TradingMode.reasoning &&
                      !isAgenticEnabled) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                            'Enable Autonomous Agentic Trading in Beta Labs to use Agentic Reasoning.'),
                      ),
                    );
                    return;
                  }
                  final newConfig = _createFullConfigFromSettings(
                      agenticTradingProvider,
                      baseConfig: agenticTradingProvider.config
                          .copyWith(tradingMode: newSelection.first));
                  agenticTradingProvider.updateConfig(
                      newConfig, widget.userDocRef);
                },
              ),
            ),
            if (!isAgenticEnabled) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.purple.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: Colors.purple.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.lock_outline,
                        size: 16, color: Colors.purple),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Autonomous Agentic Trading (AI) is disabled in Beta Labs. Enable it to activate Agentic Reasoning.',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => BetaLabsWidget(
                              user: widget.user,
                              userDocRef: widget.userDocRef,
                              userRole: widget.user.role,
                              featureAccessService: _featureAccessService,
                              service: widget.service,
                            ),
                          ),
                        ).then((_) {
                          if (mounted) setState(() {});
                        });
                      },
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text('Beta Labs',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),
            ],
            if (isReasoning && isAgenticEnabled)
              Padding(
                padding: const EdgeInsets.only(top: 12.0),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.auto_awesome,
                              size: 16, color: colorScheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Cognitive Synthesis Engine',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _buildModeDetailItem(
                          Icons.psychology_outlined,
                          'Contextual Reasoning',
                          'Synthesizes indicators, macro regime, and GEX structural levels.'),
                      _buildModeDetailItem(Icons.rule, '11-Rule Discipline',
                          'Strictly enforces GEX mechanical checklists to eliminate bias.'),
                      _buildModeDetailItem(Icons.security, 'RiskGuard Overlay',
                          'All decisions filtered through portfolio concentration limits.'),
                    ],
                  ),
                ),
              ),
            if (!isReasoning)
              Padding(
                padding: const EdgeInsets.only(top: 12.0),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.3),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.functions,
                              size: 16, color: colorScheme.onSurfaceVariant),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Deterministic Execution',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Fixed-formula approach using direct indicator correlations and hard-coded thresholds for high-speed, repeatable execution.',
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _showStrategyStyleDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.psychology, size: 24),
            SizedBox(width: 10),
            Expanded(child: Text('Strategy Execution Style')),
          ],
        ),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Systematic Rules',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4),
              Text(
                '• Pure quantitative execution based on mathematical indicator rules.\n'
                '• Evaluates your selected indicators (RSI, MACD, Bollinger Bands, EMA, etc.) and custom quantitative formulas.\n'
                '• Deterministic, highly backtestable, and operates with zero AI model latency.\n'
                '• Ideal for traders with proven technical setups who want disciplined, formulaic execution.',
              ),
              SizedBox(height: 12),
              Text(
                'Agentic Reasoning (AI-Powered)',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 4),
              Text(
                '• Autonomous decision engine powered by Google Gemini.\n'
                '• Synthesizes multi-factor market intelligence: macro economic regime, gamma exposure (GEX), news sentiment, SEC insider filings, and technical consensus.\n'
                '• Produces explicit chain-of-thought rationales explaining why each trade was accepted or rejected.\n'
                '• Requires "Autonomous Agentic Trading" enabled in Beta Labs.',
              ),
              SizedBox(height: 12),
              Text(
                '🛡️ Universal Safeguards: Both styles strictly enforce all RiskGuard parameters (Stop Loss, Profit Target, Capital Budget, and Sector limits).',
                style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Widget _buildArchetypesSection(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4.0),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.auto_awesome_rounded,
                    size: 20, color: colorScheme.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Strategy Archetypes',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      'Curated Presets with Historical Benchmarks',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 220,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            itemCount: StrategyArchetypes.curated.length,
            itemBuilder: (context, index) {
              final archetype = StrategyArchetypes.curated[index];
              final isSelected =
                  _selectedTemplateId == 'default_${archetype.id}' ||
                      _selectedTemplateId == archetype.id;
              final isLocked = archetype.tradingMode == TradingMode.reasoning &&
                  !_isAgenticTradingEnabled;

              return SizedBox(
                width: 280,
                child: StrategyArchetypeCard(
                  archetype: archetype,
                  isSelected: isSelected,
                  isLocked: isLocked,
                  onTap: () {
                    StrategyArchetypeDetailBottomSheet.show(
                      context: context,
                      archetype: archetype,
                      isCurrentlyActive: isSelected,
                      isLocked: isLocked,
                      onUnlock: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => BetaLabsWidget(
                              user: widget.user,
                              userDocRef: widget.userDocRef,
                              userRole: widget.user.role,
                              featureAccessService: _featureAccessService,
                              service: widget.service,
                            ),
                          ),
                        ).then((_) {
                          if (mounted) setState(() {});
                        });
                      },
                      onApply: (appliedArchetype) {
                        _applyArchetype(appliedArchetype);
                      },
                      onClone: (clonedArchetype, customName) {
                        _cloneArchetypeToTemplate(clonedArchetype, customName);
                      },
                    );
                  },
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  void _openAiStrategyCopilot() {
    final aiEnabled = _featureAccessService.isFeatureEnabled(
      FeatureBundle.aiResearch,
      userRole: widget.user.role,
      user: widget.user,
    );
    if (!aiEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enable AI Market Copilot & Assistant in Beta Labs to use Strategy Copilot.',
          ),
        ),
      );
      return;
    }

    final provider =
        Provider.of<AgenticTradingProvider>(context, listen: false);
    AiStrategyCopilotSheet.show(
      context,
      currentConfig: provider.config.strategyConfig,
      onApply: (clampedStrategy) {
        final updatedConfig = provider.config.copyWith(
          strategyConfig: clampedStrategy,
        );
        unawaited(provider.updateConfig(updatedConfig, widget.userDocRef));
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Applied RiskGuard-validated AI strategy config.'),
          ),
        );
      },
    );
  }

  void _applyArchetype(StrategyArchetype archetype) {
    if (archetype.tradingMode == TradingMode.reasoning &&
        !_isAgenticTradingEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Enable Autonomous Agentic Trading in Beta Labs to use this archetype.'),
        ),
      );
      return;
    }

    final template = archetype.toTemplate();
    _loadFromTemplate(template);

    final provider =
        Provider.of<AgenticTradingProvider>(context, listen: false);
    final updatedConfig = provider.config.copyWith(
      tradingMode: archetype.tradingMode,
      selectedTemplateId: template.id,
      strategyConfig: archetype.config,
    );
    provider.updateConfig(updatedConfig, widget.userDocRef);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Applied "${archetype.name}" archetype (${archetype.walkForwardMetrics.winRate.toStringAsFixed(1)}% 1-Yr Win Rate).',
        ),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _cloneArchetypeToTemplate(
      StrategyArchetype archetype, String customName) async {
    final backtestingProvider =
        Provider.of<BacktestingProvider>(context, listen: false);
    final newTemplate = archetype.toTemplate(
      customName: customName,
      customId: 'user_archetype_${DateTime.now().millisecondsSinceEpoch}',
    );
    await backtestingProvider.saveTemplate(newTemplate);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved custom preset "$customName".'),
          duration: const Duration(seconds: 4),
        ),
      );
    }
  }

  void _showTemplateDetailsSheet(
      BuildContext context, TradeStrategyTemplate template) {
    // Replacement start
    final agenticProvider =
        Provider.of<AgenticTradingProvider>(context, listen: false);
    final currentConfig = _createConfigFromCurrentSettings(agenticProvider);
    StrategyDetailsBottomSheet.showWithConfirmation(
      context: context,
      template: template,
      currentConfig: currentConfig,
      onConfirmLoad: (t) {
        _loadFromTemplate(t);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Loaded strategy: ${t.name}')),
        );
      },
      onSearch: () {
        final brokerageUserStore =
            Provider.of<BrokerageUserStore>(context, listen: false);
        final brokerageUser = brokerageUserStore.items.isNotEmpty
            ? brokerageUserStore.items[brokerageUserStore.currentUserIndex]
            : null;

        if (brokerageUser == null) {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please log in for signal search.')),
          );
          return;
        }

        final initialIndicators = template.config.enabledIndicators.entries
            .where((e) => e.value)
            .fold<Map<String, String>>({}, (prev, element) {
          prev[element.key] = "BUY";
          return prev;
        });

        Navigator.pop(context); // Close sheet
        Navigator.push(
            context,
            MaterialPageRoute(
                builder: (context) => TradeSignalsPage(
                      user: widget.user,
                      userDocRef: widget.userDocRef,
                      brokerageUser: brokerageUser,
                      service: widget.service,
                      analytics: MyApp.analytics,
                      observer: MyApp.observer,
                      generativeService: GenerativeService(),
                      initialIndicators: initialIndicators,
                      strategyTemplate: template,
                    )));
      },
    );
  }

  Widget _buildSaveStrategyCard(BuildContext context, ColorScheme colorScheme) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Card(
        elevation: 0,
        margin: EdgeInsets.zero,
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: colorScheme.outline.withValues(alpha: 0.1),
            width: 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showSaveTemplateDialog(context),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.add_rounded,
                    size: 28, color: colorScheme.primary),
              ),
              const SizedBox(height: 12),
              Text(
                "Save Current",
                style: TextStyle(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                "As New Template",
                style: TextStyle(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStrategyTemplateCard(BuildContext context,
      TradeStrategyTemplate template, bool isSelected, bool isDefault) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: SizedBox(
        width: 300,
        child: Card(
          elevation: isSelected ? 2 : 0,
          shadowColor: isSelected
              ? colorScheme.primary.withValues(alpha: 0.3)
              : Colors.transparent,
          clipBehavior: Clip.antiAlias,
          color: isSelected
              ? colorScheme.primaryContainer.withValues(alpha: 0.15)
              : Theme.of(context).cardColor,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: isSelected
                  ? colorScheme.primary
                  : colorScheme.outline.withValues(alpha: 0.1),
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: isDefault
                            ? Colors.amber.withValues(alpha: 0.15)
                            : colorScheme.primaryContainer
                                .withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isDefault ? Icons.verified : Icons.analytics_rounded,
                        color:
                            isDefault ? Colors.amber[800] : colorScheme.primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  template.name,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isSelected)
                                Container(
                                  padding: const EdgeInsets.all(2),
                                  decoration: BoxDecoration(
                                    color: colorScheme.primary,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(Icons.check,
                                      size: 10, color: colorScheme.onPrimary),
                                ),
                            ],
                          ),
                          if (isDefault) ...[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.amber.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                    color: Colors.amber.withValues(alpha: 0.5),
                                    width: 1),
                              ),
                              child: Text(
                                'SYSTEM',
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                  color: Colors.amber[900],
                                ),
                              ),
                            ),
                          ] else if (template.lastUsedAt != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Used ${_formatTime(template.lastUsedAt!)}',
                              style: TextStyle(
                                fontSize: 11,
                                color: colorScheme.outline,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  template.description,
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                    height: 1.3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  maxLines: 2,
                ),
                const Spacer(),
                // Stats Badge Row
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      _buildStatBadge(
                        context,
                        '',
                        template.config.interval,
                        colorScheme.tertiary,
                        icon: Icons.timer_outlined,
                      ),
                      const SizedBox(width: 8),
                      _buildStatBadge(
                        context,
                        'TP',
                        '${template.config.takeProfitPercent.toStringAsFixed(1)}%',
                        Colors.green,
                        icon: Icons.trending_up_rounded,
                      ),
                      const SizedBox(width: 8),
                      _buildStatBadge(
                        context,
                        'SL',
                        '${template.config.stopLossPercent.toStringAsFixed(1)}%',
                        Colors.red,
                        icon: Icons.trending_down_rounded,
                      ),
                      const SizedBox(width: 8),
                      _buildStatBadge(
                        context,
                        'Risk',
                        '${(template.config.riskPerTrade * 100).toStringAsFixed(1)}%',
                        Colors.orange,
                        icon: Icons.shield_outlined,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                // Features Wrap/Row
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      _buildFeatureChip(
                          context,
                          Icons.show_chart_rounded,
                          template.config.symbolFilter.isEmpty
                              ? "All Symbols"
                              : (template.config.symbolFilter.length > 3
                                  ? "${template.config.symbolFilter.take(3).join(', ')} +${template.config.symbolFilter.length - 3}"
                                  : template.config.symbolFilter.join(', '))),
                      const SizedBox(width: 8),
                      _buildFeatureChip(context, Icons.layers_outlined,
                          _getIndicatorsSummary(template.config)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStatBadge(
      BuildContext context, String label, String value, Color color,
      {IconData? icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
          ],
          if (label.isNotEmpty) ...[
            Text(
              '$label ',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: color.withValues(alpha: 0.8),
              ),
            ),
          ],
          Text(
            value,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeatureChip(BuildContext context, IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: Theme.of(context).dividerColor.withValues(alpha: 0.1),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w500,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  String _getIndicatorsSummary(TradeStrategyConfig config) {
    final Map<String, String> friendlyNames = {
      'priceMovement': 'Price',
      'momentum': 'RSI',
      'marketDirection': 'Market',
      'volume': 'Vol',
      'macd': 'MACD',
      'bollingerBands': 'BB',
      'stochastic': 'Stoch',
      'atr': 'ATR',
      'obv': 'OBV',
      'vwap': 'VWAP',
      'adx': 'ADX',
      'williamsR': 'WillR',
      'ichimoku': 'Ichi',
      'cci': 'CCI',
      'parabolicSar': 'SAR',
      'roc': 'ROC',
      'chaikinMoneyFlow': 'CMF',
      'fibonacciRetracements': 'Fib',
      'pivotPoints': 'Pivots',
      'gammaExposure': 'GEX',
    };

    final activeKeys = config.enabledIndicators.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();

    var names = activeKeys
        .map((k) => friendlyNames[k] ?? k)
        .toList(); // Map to friendly names

    if (config.customIndicators.isNotEmpty) {
      names.addAll(config.customIndicators.map((c) => c.name));
    }

    if (names.isEmpty) return 'No indicators';

    if (names.length <= 3) {
      return names.join(', ');
    }
    return '${names.take(3).join(", ")} +${names.length - 3}';
  }

  Widget _buildStatusHeader(
      BuildContext context, AgenticTradingProvider agenticTradingProvider) {
    final colorScheme = Theme.of(context).colorScheme;
    final brokerageUserStore =
        Provider.of<BrokerageUserStore>(context, listen: false);
    final selectedBrokerage = brokerageUserStore.currentUser;
    final hasBrokerage = selectedBrokerage != null;
    final hasSupportedBrokerage =
        AgenticTradingProvider.supportsAutoTradingBrokerage(
            selectedBrokerage?.source);
    final config = agenticTradingProvider.config;
    final hasPaperQuoteSource = AgenticTradingProvider.resolvePaperQuoteUser(
          userStore: brokerageUserStore,
          source: config.paperQuoteSource,
        ) !=
        null;
    final hasAlternativePaperQuoteSource = brokerageUserStore.items.any(
      (user) =>
          AgenticTradingProvider.supportsAutoTradingBrokerage(user.source),
    );
    final linkedQuoteSources = brokerageUserStore.items
        .map((user) => user.source)
        .where(AgenticTradingProvider.supportsAutoTradingBrokerage)
        .toSet();
    final automaticPaperQuoteSource =
        AgenticTradingProvider.resolvePaperQuoteUser(
      userStore: brokerageUserStore,
      source: PaperQuoteSource.selectedBrokerage,
    )?.source;
    final canChangePaperMode = hasSupportedBrokerage ||
        (hasBrokerage && widget.service != null && config.paperTradingMode);
    final strategy = config.strategyConfig;
    final isAgenticEnabled = _isAgenticTradingEnabled;
    final strategyStyle =
        config.tradingMode == TradingMode.reasoning ? 'Agentic' : 'Systematic';
    final hasEntryCriteria =
        (config.tradingMode == TradingMode.reasoning && isAgenticEnabled) ||
            strategy.enabledIndicators.values.any((enabled) => enabled) ||
            strategy.customIndicators.isNotEmpty;
    final canRunAutoTrading = hasEntryCriteria &&
        (config.paperTradingMode
            ? hasPaperQuoteSource
            : hasBrokerage &&
                (hasSupportedBrokerage || widget.service != null));
    final executionBlockReason = config.tradingMode == TradingMode.reasoning &&
            !isAgenticEnabled
        ? 'Enable Autonomous Agentic Trading in Beta Labs to activate Agentic Reasoning mode.'
        : config.paperTradingMode
            ? !hasPaperQuoteSource
                ? config.paperQuoteSource !=
                            PaperQuoteSource.selectedBrokerage &&
                        hasAlternativePaperQuoteSource
                    ? 'Pinned Paper quote source is unavailable in this device account list. Choose Automatic or reconnect the selected brokerage.'
                    : 'Connect a Robinhood, Schwab, or Public.com account on this device to provide Paper quotes.'
                : !hasEntryCriteria
                    ? 'Choose at least one entry indicator to enable Systematic mode.'
                    : null
            : !hasBrokerage
                ? 'Link a brokerage to enable automated execution.'
                : !hasEntryCriteria
                    ? 'Choose at least one entry indicator to enable Systematic mode.'
                    : !hasSupportedBrokerage && widget.service == null
                        ? 'Reconnect the selected brokerage to enable live execution.'
                        : null;
    final isEnabled = agenticTradingProvider.config.autoTradeEnabled;

    // Determine strategy display name
    String strategyDisplay =
        'Min Strength: ${_minSignalStrengthController.text}%';
    if (_selectedTemplateId != null) {
      final backtestingProvider =
          Provider.of<BacktestingProvider>(context, listen: false);
      final templateIndex = backtestingProvider.templates
          .indexWhere((t) => t.id == _selectedTemplateId);
      if (templateIndex != -1) {
        strategyDisplay = backtestingProvider.templates[templateIndex].name;
      } else {
        final archetype =
            StrategyArchetypes.curated.cast<StrategyArchetype?>().firstWhere(
                  (a) =>
                      _selectedTemplateId == 'default_${a!.id}' ||
                      _selectedTemplateId == a.id,
                  orElse: () => null,
                );
        if (archetype != null) {
          strategyDisplay = archetype.name;
        }
      }
    }

    return Column(
      children: [
        Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: isEnabled
                  ? colorScheme.primary.withValues(alpha: 0.5)
                  : colorScheme.outline.withValues(alpha: 0.2),
              width: isEnabled ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              // Main Toggle Switch
              SwitchListTile(
                key: const ValueKey('auto-trading-toggle'),
                value: isEnabled,
                onChanged: !canRunAutoTrading && !isEnabled
                    ? null
                    : (bool value) async {
                        SafeStartWizardResult? wizardResult;
                        // Guided Safe Start Readiness Wizard when Enabling
                        if (value && !isEnabled) {
                          wizardResult = await AutoTradingSafeStartWizard.show(
                            context,
                            initialConfig: agenticTradingProvider.config,
                            selectedTemplateId: _selectedTemplateId,
                            isAgenticTradingEnabled: _isAgenticTradingEnabled,
                            hasExternalService: widget.service != null,
                          );
                          if (wizardResult == null || !wizardResult.confirmed) {
                            return;
                          }
                        }

                        if (!context.mounted) return;

                        // Confirm before stopping
                        if (!value && isEnabled) {
                          final confirm = await showDialog<bool>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Stop Auto-Trading?'),
                              content: const Text(
                                  'This will stop all automated trading activities. Open positions will still need to be managed manually.'),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(context, false), // Cancel
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () =>
                                      Navigator.pop(context, true), // Confirm
                                  child: const Text('Stop'),
                                ),
                              ],
                            ),
                          );
                          if (confirm != true) return;
                        }

                        if (value) {
                          final checkInterval =
                              int.tryParse(_checkIntervalController.text) ?? 5;
                          final nextTradeTime = DateTime.now()
                              .add(Duration(minutes: checkInterval));
                          final countdownSeconds = checkInterval * 60;
                          agenticTradingProvider.updateAutoTradeCountdown(
                              nextTradeTime, countdownSeconds);
                        }

                        var baseConfig = agenticTradingProvider.config;
                        if (wizardResult != null) {
                          final chosenArchetype =
                              wizardResult.selectedArchetype;
                          if (chosenArchetype != null) {
                            _selectedTemplateId =
                                'default_${chosenArchetype.id}';
                            final updatedStrategy =
                                chosenArchetype.config.copyWith(
                              totalCapitalBudgetPercent:
                                  wizardResult.capitalBudgetPercent / 100.0,
                            );
                            baseConfig = baseConfig.copyWith(
                              tradingMode: chosenArchetype.tradingMode,
                              strategyConfig: updatedStrategy,
                            );
                          } else {
                            baseConfig = baseConfig.copyWith(
                              strategyConfig:
                                  baseConfig.strategyConfig.copyWith(
                                totalCapitalBudgetPercent:
                                    wizardResult.capitalBudgetPercent / 100.0,
                              ),
                            );
                          }
                          baseConfig = baseConfig.copyWith(
                            paperTradingMode: wizardResult.paperTradingMode,
                            paperQuoteSource: wizardResult.paperQuoteSource,
                          );
                        }

                        final newConfig = _createFullConfigFromSettings(
                            agenticTradingProvider,
                            baseConfig:
                                baseConfig.copyWith(autoTradeEnabled: value));
                        await agenticTradingProvider.updateConfig(
                            newConfig, widget.userDocRef);
                        await AgenticTradingBackgroundService.syncScheduling(
                          enabled: AgenticTradingBackgroundService
                              .shouldRegisterPeriodicTask(
                            hasUserDocument: true,
                            autoTradeEnabled: value,
                          ),
                        );
                      },
                title: Text(
                  'Auto-Trading',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
                subtitle: Text(
                  executionBlockReason ?? '$strategyDisplay • $strategyStyle',
                  // isEnabled ? 'Currently Active • $strategyDisplay' : 'Paused',
                  style: TextStyle(
                    fontSize: 13,
                    color: isEnabled
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                secondary: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isEnabled
                        ? colorScheme.primary
                        : colorScheme.onSurface.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.smart_toy,
                    color: isEnabled
                        ? colorScheme.onPrimary
                        : colorScheme.onSurfaceVariant,
                    size: 24,
                  ),
                ),
                tileColor: isEnabled
                    ? colorScheme.primaryContainer.withValues(alpha: 0.15)
                    : colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.3),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              const Divider(height: 1),
              // Execution Controls: Paper Trading Mode & Require Approval
              _buildCardExecutionSettings(
                context,
                agenticTradingProvider,
                hasSupportedBrokerage,
                hasBrokerage,
                hasPaperQuoteSource,
                linkedQuoteSources,
                selectedBrokerage?.source,
                automaticPaperQuoteSource,
                canChangePaperMode,
              ),
              const Divider(height: 1),
              InkWell(
                key: const ValueKey('safe-start-health-check-button'),
                onTap: () => AutoTradingSafeStartWizard.show(
                  context,
                  initialConfig: agenticTradingProvider.config,
                  selectedTemplateId: _selectedTemplateId,
                  isAgenticTradingEnabled: _isAgenticTradingEnabled,
                  hasExternalService: widget.service != null,
                  healthCheckOnly: true,
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.health_and_safety_outlined,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Run Pre-Flight Health Check',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right,
                        size: 18,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
              if (agenticTradingProvider.emergencyStopActivated) ...[
                const Divider(height: 1),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  color: colorScheme.errorContainer,
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(Icons.warning_amber_rounded,
                              color: colorScheme.error, size: 28),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Emergency Stop Active',
                                  style: TextStyle(
                                    color: colorScheme.onErrorContainer,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                Text(
                                  'Trading halted manually.',
                                  style: TextStyle(
                                    color: colorScheme.onErrorContainer
                                        .withValues(alpha: 0.8),
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () async {
                            await agenticTradingProvider
                                .deactivateEmergencyStop(
                              userDocRef: widget.userDocRef,
                            );
                          },
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Resume Trading'),
                          style: FilledButton.styleFrom(
                            backgroundColor: colorScheme.error,
                            foregroundColor: colorScheme.onError,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else if (isEnabled) ...[
                // Next Run countdown & Run Now / Stop controls live in
                // _buildMonitoringCard (matching Futures Auto-Trading layout).
              ],
            ],
          ),
        ),
      ],
    );
  }

  static List<Map<String, dynamic>> _demoAutoTradeHistory() {
    final now = DateTime.now();
    return [
      {
        'symbol': 'AAPL',
        'action': 'BUY',
        'quantity': 5,
        'price': 228.40,
        'paperMode': true,
        'timestamp':
            now.subtract(const Duration(minutes: 42)).millisecondsSinceEpoch,
      },
      {
        'symbol': 'SPY',
        'action': 'SELL',
        'quantity': 4,
        'price': 594.25,
        'profitLoss': 268.40,
        'paperMode': true,
        'timestamp':
            now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
      },
      {
        'symbol': 'MSFT',
        'action': 'SELL',
        'quantity': 3,
        'price': 442.10,
        'profitLoss': 152.10,
        'paperMode': true,
        'timestamp':
            now.subtract(const Duration(days: 3)).millisecondsSinceEpoch,
      },
    ];
  }

  Widget _buildMonitoringCard(
      BuildContext context, AgenticTradingProvider agenticTradingProvider) {
    final colorScheme = Theme.of(context).colorScheme;
    final exitStatus = agenticTradingProvider.latestMarketCloseExitStatus;
    final exitStatusValue = exitStatus?['status'] as String?;
    final exitStatusColor = exitStatusValue == 'missed'
        ? colorScheme.error
        : exitStatusValue == 'completed'
            ? Colors.green
            : Colors.orange;
    final exitStatusLabel = switch (exitStatusValue) {
      'completed' => 'Order submitted',
      'missed' => 'Missed',
      'attempted' => 'Attempted, not confirmed',
      _ => null,
    };

    final isDemoMode = widget.service is DemoService;
    final effectiveAutoTradeHistory = isDemoMode
        ? _demoAutoTradeHistory()
        : agenticTradingProvider.autoTradeHistory;

    // Pre-calculate Last Trade / Last Action
    String lastActionLabel = 'Last Trade';
    String lastActionValue = '--:--';
    Color? lastActionColor;
    IconData lastActionIcon = Icons.history;

    if (effectiveAutoTradeHistory.isNotEmpty) {
      final last = effectiveAutoTradeHistory.first;
      final isRejected =
          last['rejected'] == true || last['status'] == 'rejected';
      final symbol = last['symbol']?.toString() ?? '';

      if (isRejected) {
        lastActionLabel = 'Last Action';
        lastActionValue = 'REJ $symbol';
        lastActionColor = colorScheme.error;
        lastActionIcon = Icons.cancel_outlined;
      } else {
        final action = last['action']?.toString().toUpperCase() ?? 'TRADE';
        lastActionLabel = 'Last Trade';
        lastActionValue = '$action $symbol';
        if (action.contains('BUY')) {
          lastActionColor = Colors.green;
        } else if (action.contains('SELL')) {
          lastActionColor = Colors.orange;
        }
      }
    }

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(top: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: colorScheme.outline.withValues(alpha: 0.15),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.monitor_heart_outlined,
                    size: 18, color: colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Trading Monitoring',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Metrics Row
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () {
                      void openPerformanceHistory() {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                AgenticTradingPerformanceWidget(
                              user: widget.user,
                              userDocRef: widget.userDocRef,
                              service: widget.service,
                              initialTabIndex: 1,
                            ),
                          ),
                        );
                      }

                      if (effectiveAutoTradeHistory.isNotEmpty) {
                        TradeExecutionDetailSheet.show(
                          context,
                          trade: effectiveAutoTradeHistory.first,
                          onViewHistory: openPerformanceHistory,
                        );
                      } else {
                        openPerformanceHistory();
                      }
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: _buildSummaryItem(
                      context,
                      lastActionLabel,
                      lastActionValue,
                      lastActionIcon,
                      valueColor: lastActionColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => AgenticTradingPerformanceWidget(
                            user: widget.user,
                            userDocRef: widget.userDocRef,
                            service: widget.service,
                            initialTabIndex: 1,
                          ),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Builder(builder: (context) {
                      final todayTrades = AgenticTradingProvider.countTradesOn(
                        effectiveAutoTradeHistory,
                        DateTime.now(),
                      );
                      return _buildSummaryItem(
                        context,
                        'Today',
                        '$todayTrades ${todayTrades == 1 ? 'trade' : 'trades'}',
                        Icons.today,
                      );
                    }),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => AgenticTradingPerformanceWidget(
                            user: widget.user,
                            userDocRef: widget.userDocRef,
                            service: widget.service,
                          ),
                        ),
                      );
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Builder(builder: (context) {
                      double totalPnl = 0;
                      int closedCount = 0;
                      for (var trade in effectiveAutoTradeHistory) {
                        if (trade['profitLoss'] != null) {
                          totalPnl += (trade['profitLoss'] as num).toDouble();
                          closedCount++;
                        }
                      }
                      final pnlColor = closedCount == 0
                          ? colorScheme.onSurfaceVariant
                          : totalPnl > 0
                              ? Colors.green
                              : totalPnl < 0
                                  ? colorScheme.error
                                  : colorScheme.onSurfaceVariant;
                      bool showBalances = true;
                      try {
                        showBalances =
                            Provider.of<AccountStore>(context).showBalances;
                      } catch (_) {}
                      final formattedAbs =
                          NumberFormat.simpleCurrency().format(totalPnl.abs());
                      final pnlText = !showBalances
                          ? '••••'
                          : closedCount == 0 && totalPnl == 0
                              ? '\$0.00'
                              : totalPnl > 0
                                  ? '+$formattedAbs'
                                  : totalPnl < 0
                                      ? '-$formattedAbs'
                                      : formattedAbs;
                      return _buildSummaryItem(
                        context,
                        'Performance',
                        pnlText,
                        Icons.analytics,
                        valueColor: pnlColor,
                      );
                    }),
                  ),
                ),
              ],
            ),

            if (agenticTradingProvider.config.autoTradeEnabled &&
                !agenticTradingProvider.emergencyStopActivated) ...[
              const SizedBox(height: 14),
              if (agenticTradingProvider.isAutoTrading)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: colorScheme.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Analyzing Market...',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            Text(
                              'Checking 15+ indicators strategy...',
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Next Run In',
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(width: 4),
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () {
                                showDialog(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: const Row(
                                      children: [
                                        Icon(Icons.info_outline, size: 20),
                                        SizedBox(width: 8),
                                        Text('Execution Timing',
                                            style: TextStyle(fontSize: 16)),
                                      ],
                                    ),
                                    content: Text(
                                      'Foreground checks use the configured ${agenticTradingProvider.config.checkIntervalMinutes}-minute interval.\n\n'
                                      'Background checks are best-effort: Android requests about 15 minutes, while iOS timing is opportunistic.\n\n'
                                      'Force-quit, network loss, or stale quotes can prevent execution. Market-close exits are not guaranteed; manage open positions manually.',
                                      style: const TextStyle(
                                          fontSize: 13, height: 1.4),
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(context),
                                        child: const Text('Got it'),
                                      ),
                                    ],
                                  ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.all(2.0),
                                child: Icon(
                                  Icons.info_outline,
                                  size: 15,
                                  color: colorScheme.onSurfaceVariant
                                      .withValues(alpha: 0.7),
                                ),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          textBaseline: TextBaseline.alphabetic,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          children: [
                            Text(
                              '${agenticTradingProvider.autoTradeCountdownSeconds ~/ 60}',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: colorScheme.primary,
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                            Text(
                              'm ',
                              style: TextStyle(
                                fontSize: 12,
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              '${(agenticTradingProvider.autoTradeCountdownSeconds % 60).toString().padLeft(2, '0')}s',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color:
                                    colorScheme.primary.withValues(alpha: 0.8),
                                fontFeatures: const [
                                  FontFeature.tabularFigures()
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: 1.0 -
                            (agenticTradingProvider.autoTradeCountdownSeconds /
                                (agenticTradingProvider
                                        .config.checkIntervalMinutes *
                                    60)),
                        minHeight: 6,
                        backgroundColor: colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.5),
                        valueColor:
                            AlwaysStoppedAnimation<Color>(colorScheme.primary),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        agenticTradingProvider.updateAutoTradeCountdown(
                            DateTime.now(), 0);
                      },
                      icon: const Icon(Icons.play_arrow, size: 16),
                      label: const Text('Run Now'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () async {
                        await agenticTradingProvider.activateEmergencyStop(
                          userDocRef: widget.userDocRef,
                        );
                      },
                      icon: const Icon(Icons.stop, size: 16),
                      label: const Text('Stop'),
                      style: FilledButton.styleFrom(
                        backgroundColor: colorScheme.error,
                        foregroundColor: colorScheme.onError,
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                ],
              ),
            ],

            if (exitStatus != null && exitStatusLabel != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.schedule, size: 16, color: exitStatusColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Last market-close exit: $exitStatusLabel'
                      '${exitStatus['symbol'] == null ? '' : ' · ${exitStatus['symbol']}'}'
                      '${exitStatus['tradingDate'] == null ? '' : ' · ${exitStatus['tradingDate']}'}',
                      style: TextStyle(
                        fontSize: 12,
                        color: exitStatusColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ],

            const SizedBox(height: 14),
            _buildPendingOrders(context, agenticTradingProvider),
            const SizedBox(height: 12),
            _buildActivityLog(context, agenticTradingProvider, colorScheme),
          ],
        ),
      ),
    );
  }

  Widget _buildActivityLog(BuildContext context,
      AgenticTradingProvider agenticTradingProvider, ColorScheme colorScheme) {
    return Material(
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: colorScheme.outline.withValues(alpha: 0.15),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(
          dividerColor: Colors.transparent,
        ),
        child: ExpansionTile(
          initiallyExpanded: agenticTradingProvider.isAutoTrading,
          tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
          childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          leading: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.receipt_long_rounded,
              color: colorScheme.primary,
              size: 20,
            ),
          ),
          title: Text(
            'Activity Log',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 13,
              color: colorScheme.onSurface,
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${agenticTradingProvider.activityLog.length}',
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.expand_more, size: 20),
            ],
          ),
          children: [
            Container(
              constraints: const BoxConstraints(maxHeight: 200),
              decoration: BoxDecoration(
                color: colorScheme.surface.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: colorScheme.outline.withValues(alpha: 0.1),
                ),
              ),
              padding: const EdgeInsets.all(10),
              child: agenticTradingProvider.activityLog.isEmpty
                  ? Center(
                      child: Text(
                        'No activity recorded yet.',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant
                              .withValues(alpha: 0.7),
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                    )
                  : ListView.separated(
                      shrinkWrap: true,
                      separatorBuilder: (context, index) => Divider(
                        height: 1,
                        thickness: 0.5,
                        color: colorScheme.outline.withValues(alpha: 0.1),
                      ),
                      itemCount: agenticTradingProvider.activityLog.length,
                      itemBuilder: (context, index) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Text(
                            agenticTradingProvider.activityLog[index],
                            style: TextStyle(
                              fontSize: 11,
                              fontFamily: 'RobotoMono',
                              color: colorScheme.onSurfaceVariant,
                              height: 1.3,
                            ),
                          ),
                        );
                      },
                    ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '${agenticTradingProvider.activityLog.length} ${agenticTradingProvider.activityLog.length == 1 ? 'item' : 'items'}',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: const Text('Clear Log?'),
                        content: const Text(
                            'This will remove all activity log entries. This action cannot be undone.'),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context, false),
                            child: const Text('Cancel'),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Clear'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      agenticTradingProvider.clearLog();
                    }
                  },
                  icon: const Icon(Icons.delete_outline, size: 16),
                  label: const Text('Clear'),
                  style: TextButton.styleFrom(
                    foregroundColor: colorScheme.error,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPendingOrders(
      BuildContext context, AgenticTradingProvider agenticTradingProvider) {
    final colorScheme = Theme.of(context).colorScheme;

    if (agenticTradingProvider.pendingOrders.isEmpty) {
      final historyCount = agenticTradingProvider.autoTradeHistory.length;
      return Material(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: colorScheme.outline.withValues(alpha: 0.15),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          dense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          leading: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              Icons.fact_check_outlined,
              color: colorScheme.primary,
              size: 20,
            ),
          ),
          title: const Text(
            'Auto-Trade Audit Log',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          subtitle: Builder(
            builder: (context) {
              final isDemoMode = widget.service is DemoService;
              final displayHistoryCount =
                  isDemoMode ? _demoAutoTradeHistory().length : historyCount;
              final skipSummary = AutoTradeGateAuditService.summarize(
                isDemoMode
                    ? AutoTradeGateAuditService.demoDecisions()
                    : agenticTradingProvider.gateDecisions,
                window: AutoTradeAuditWindow.last7d,
                paperModeFilter: isDemoMode
                    ? null
                    : agenticTradingProvider.config.paperTradingMode,
              );
              final parts = <String>[
                if (displayHistoryCount > 0) '$displayHistoryCount history',
                if (skipSummary.blockedCount > 0)
                  '${skipSummary.blockedCount} skipped'
                      '${skipSummary.topBlocker != null ? ' (Top: ${skipSummary.topBlocker!.shortLabel})' : ''}',
              ];
              final text = parts.isNotEmpty
                  ? parts.join(' · ')
                  : 'Audit pending proposals, executions & skipped cycles';
              return Text(
                text,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                ),
              );
            },
          ),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) => AutomatedTradingApprovalsWidget(
                  user: widget.user,
                  userDocRef: widget.userDocRef,
                  service: widget.service,
                  initialTabIndex: 1,
                ),
              ),
            );
          },
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.pending_actions,
              size: 16,
              color: colorScheme.tertiary,
            ),
            const SizedBox(width: 6),
            Text(
              'Pending Approvals',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: colorScheme.onSurface,
              ),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
              decoration: BoxDecoration(
                color: colorScheme.tertiaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '${agenticTradingProvider.pendingOrders.length}',
                style: TextStyle(
                  color: colorScheme.onTertiaryContainer,
                  fontWeight: FontWeight.bold,
                  fontSize: 11,
                ),
              ),
            ),
            const Spacer(),
            TextButton.icon(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                foregroundColor: colorScheme.primary,
              ),
              icon: const Icon(Icons.history, size: 14),
              label:
                  const Text('All & History', style: TextStyle(fontSize: 12)),
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => AutomatedTradingApprovalsWidget(
                      user: widget.user,
                      userDocRef: widget.userDocRef,
                      service: widget.service,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (agenticTradingProvider.emergencyStopActivated)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Emergency stop is active. Pending orders cannot be approved.',
              style: TextStyle(
                color: colorScheme.error,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        Builder(builder: (context) {
          final sortedPendingOrders = List<Map<String, dynamic>>.from(
              agenticTradingProvider.pendingOrders)
            ..sort((a, b) {
              final tA = DateTime.tryParse(a['timestamp'] as String? ?? '') ??
                  DateTime.fromMillisecondsSinceEpoch(0);
              final tB = DateTime.tryParse(b['timestamp'] as String? ?? '') ??
                  DateTime.fromMillisecondsSinceEpoch(0);
              return tB.compareTo(tA);
            });
          final order = sortedPendingOrders.first;
          final symbol = order['symbol'] as String;
          final action = order['action'] as String;
          final quantity = order['quantity'] as int;
          final price = order['price'] as double;
          final timestamp =
              DateTime.tryParse(order['timestamp']?.toString() ?? '') ??
                  DateTime.now();
          final reason = order['reason'] as String?;
          final confidence = order['confidence'] as num?;
          final assessment = order['assessment'] as Map<String, dynamic>?;
          final proposal = order['proposal'] as Map<String, dynamic>?;

          return Container(
            margin: const EdgeInsets.only(bottom: 6),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colorScheme.outline.withValues(alpha: 0.15),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: action.toUpperCase() == 'BUY'
                                  ? Colors.green.withValues(alpha: 0.2)
                                  : Colors.red.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              action.toUpperCase(),
                              style: TextStyle(
                                color: action.toUpperCase() == 'BUY'
                                    ? Colors.green
                                    : Colors.red,
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            symbol,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                          if (proposal?['qualification'] != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 1.5),
                              decoration: BoxDecoration(
                                color:
                                    (proposal!['qualification'] == 'CONFIRMED'
                                            ? Colors.green
                                            : (proposal['qualification'] ==
                                                    'BLOCKED'
                                                ? Colors.red
                                                : Colors.amber))
                                        .withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                proposal['qualification'].toString(),
                                style: TextStyle(
                                  color: proposal['qualification'] ==
                                          'CONFIRMED'
                                      ? Colors.green
                                      : (proposal['qualification'] == 'BLOCKED'
                                          ? Colors.red
                                          : Colors.amber),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        _formatTime(timestamp),
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurface.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              '$quantity ${quantity == 1 ? 'share' : 'shares'} @ ${NumberFormat.simpleCurrency().format(price)}',
                              style: const TextStyle(fontSize: 14),
                            ),
                            if (proposal?['rewardRiskRatio'] != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: colorScheme.primary
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  'R:R ${(proposal!['rewardRiskRatio'] as num).toStringAsFixed(1)}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: colorScheme.primary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (confidence != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: _getConfidenceColor(confidence.toDouble())
                                .withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: _getConfidenceColor(confidence.toDouble())
                                  .withValues(alpha: 0.5),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.bolt,
                                size: 12,
                                color:
                                    _getConfidenceColor(confidence.toDouble()),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                '${confidence.toString()}%',
                                style: TextStyle(
                                  color: _getConfidenceColor(
                                      confidence.toDouble()),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  if (reason != null && reason.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color:
                              colorScheme.outlineVariant.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline,
                              size: 16, color: colorScheme.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              reason,
                              style: TextStyle(
                                fontSize: 13,
                                color: colorScheme.onSurfaceVariant,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (assessment != null && assessment['metrics'] != null) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        if (assessment['metrics']['volatilityFilter'] != null)
                          _buildMetricBadge(
                            context,
                            'VOL',
                            assessment['metrics']['volatilityFilter'] == 'pass',
                          ),
                        if (assessment['metrics']['correlationFilter'] != null)
                          _buildMetricBadge(
                            context,
                            'CORR',
                            assessment['metrics']['correlationFilter'] ==
                                'pass',
                          ),
                        if (assessment['metrics']['sectorLimitFilter'] != null)
                          _buildMetricBadge(
                            context,
                            'SECTOR',
                            assessment['metrics']['sectorLimitFilter'] ==
                                'pass',
                          ),
                        if (proposal != null && proposal['interval'] != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: colorScheme.surfaceContainerHighest
                                  .withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              proposal['interval'].toString().toUpperCase(),
                              style: TextStyle(
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.bold,
                                fontSize: 10,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (proposal != null && proposal['gexData'] != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.blue.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.blue.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.analytics_outlined,
                                  size: 14, color: Colors.blue),
                              const SizedBox(width: 4),
                              Text(
                                'GEX Analysis',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.blue.shade700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              _buildGexMetric(
                                  'pTrans',
                                  proposal['gexData']['pTrans'] != null
                                      ? NumberFormat.simpleCurrency()
                                          .format(proposal['gexData']['pTrans'])
                                      : 'N/A'),
                              _buildGexMetric(
                                  'nTrans',
                                  proposal['gexData']['nTrans'] != null
                                      ? NumberFormat.simpleCurrency()
                                          .format(proposal['gexData']['nTrans'])
                                      : 'N/A'),
                              _buildGexMetric(
                                  'Flip',
                                  proposal['gexData']['gammaFlip'] != null
                                      ? NumberFormat.simpleCurrency().format(
                                          proposal['gexData']['gammaFlip'])
                                      : 'N/A'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (proposal != null &&
                      proposal['macroAssessment'] != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _getMacroColor(
                                proposal['macroAssessment']['status'])
                            .withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _getMacroIcon(
                                proposal['macroAssessment']['status']),
                            size: 14,
                            color: _getMacroColor(
                                proposal['macroAssessment']['status']),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Macro: ${proposal['macroAssessment']['reason']}',
                              style: TextStyle(
                                fontSize: 11,
                                color: _getMacroColor(
                                    proposal['macroAssessment']['status']),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    'Approve places a ${agenticTradingProvider.config.paperTradingMode ? 'paper ' : ''}'
                    '${order['action']} order for ${order['quantity']} ${order['symbol']}'
                    '${order['price'] is num ? ' at about ${NumberFormat.simpleCurrency().format(order['price'])}' : ''}.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: _busyOrders.contains(_orderKey(order))
                            ? null
                            : () => _rejectOrder(agenticTradingProvider, order),
                        child: const Text('Reject'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: _busyOrders.contains(_orderKey(order)) ||
                                agenticTradingProvider.emergencyStopActivated
                            ? null
                            : () => _approveOrder(
                                context, agenticTradingProvider, order),
                        child: _busyOrders.contains(_orderKey(order))
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Approve'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }),
        if (agenticTradingProvider.pendingOrders.length > 1) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => AutomatedTradingApprovalsWidget(
                      user: widget.user,
                      userDocRef: widget.userDocRef,
                      service: widget.service,
                    ),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '+ ${agenticTradingProvider.pendingOrders.length - 1} more pending ${agenticTradingProvider.pendingOrders.length - 1 == 1 ? 'approval' : 'approvals'} in Full View',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_ios,
                      size: 11,
                      color: colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ] else ...[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => AutomatedTradingApprovalsWidget(
                      user: widget.user,
                      userDocRef: widget.userDocRef,
                      service: widget.service,
                      initialTabIndex: 1,
                    ),
                  ),
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'View proposal & trade history',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      Icons.arrow_forward_ios,
                      size: 11,
                      color: colorScheme.primary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildSymbolFilterInput(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InputDecorator(
          decoration: InputDecoration(
            labelText: 'Symbol Filter',
            labelStyle:
                TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
            helperText:
                'Target symbols to scan. When empty, scans liquid S&P 500 universe. Add symbols to restrict scans exclusively to your watchlist.',
            helperMaxLines: 3,
            helperStyle: TextStyle(
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7)),
            prefixIcon: Icon(Icons.filter_list,
                size: 18, color: colorScheme.primary.withValues(alpha: 0.8)),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: colorScheme.outline.withValues(alpha: 0.1),
                width: 1,
              ),
            ),
            filled: true,
            fillColor:
                colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
          child: Wrap(
            spacing: 8.0,
            runSpacing: 4.0,
            children: [
              if (_symbolFilter.isEmpty)
                Text(
                  'All Symbols',
                  style: TextStyle(
                      color: colorScheme.onSurface.withValues(alpha: 0.5)),
                ),
              ..._symbolFilter.map((symbol) => Chip(
                    label: Text(symbol, style: const TextStyle(fontSize: 12)),
                    onDeleted: () {
                      setState(() {
                        _symbolFilter.remove(symbol);
                      });
                      _saveSettings();
                    },
                    visualDensity: VisualDensity.compact,
                    backgroundColor: colorScheme.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                      side: BorderSide(
                          color: colorScheme.outline.withValues(alpha: 0.2)),
                    ),
                  )),
              ActionChip(
                label: const Text('Add', style: TextStyle(fontSize: 12)),
                avatar: const Icon(Icons.add, size: 14),
                onPressed: () {
                  _showAddSymbolDialog(context);
                },
                visualDensity: VisualDensity.compact,
                backgroundColor: colorScheme.primaryContainer,
                side: BorderSide.none,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showAddSymbolDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Symbol'),
        content: TextField(
          controller: _newSymbolController,
          decoration: const InputDecoration(labelText: 'Symbol (e.g. AAPL)'),
          textCapitalization: TextCapitalization.characters,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final symbol = _newSymbolController.text.trim().toUpperCase();
              if (symbol.isNotEmpty && !_symbolFilter.contains(symbol)) {
                setState(() {
                  _symbolFilter.add(symbol);
                });
                _newSymbolController.clear();
                _saveSettings();
              }
              Navigator.pop(context);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Widget _buildPaperQuoteSourceSelector(
    BuildContext context,
    AgenticTradingProvider provider,
    Set<BrokerageSource> linkedQuoteSources,
    BrokerageSource? activeSource,
    BrokerageSource? automaticSource,
  ) {
    final config = provider.config;
    final hasRobinhood = linkedQuoteSources.contains(BrokerageSource.robinhood);
    final hasSchwab = linkedQuoteSources.contains(BrokerageSource.schwab);
    final hasPublic = linkedQuoteSources.contains(BrokerageSource.public);
    final pinnedBrokerageSource = switch (config.paperQuoteSource) {
      PaperQuoteSource.selectedBrokerage => null,
      PaperQuoteSource.robinhood => BrokerageSource.robinhood,
      PaperQuoteSource.schwab => BrokerageSource.schwab,
      PaperQuoteSource.public => BrokerageSource.public,
    };
    final showPinSelector = linkedQuoteSources.length > 1 ||
        (pinnedBrokerageSource != null &&
            !linkedQuoteSources.contains(pinnedBrokerageSource));
    final activeLabel = switch (activeSource) {
      BrokerageSource.robinhood => 'Robinhood',
      BrokerageSource.schwab => 'Schwab',
      BrokerageSource.public => 'Public.com',
      _ => 'unsupported brokerage',
    };
    final automaticLabel = switch (automaticSource) {
      BrokerageSource.robinhood => 'Robinhood',
      BrokerageSource.schwab => 'Schwab',
      BrokerageSource.public => 'Public.com',
      _ => null,
    };
    final quoteSourceLabel = switch (config.paperQuoteSource) {
      PaperQuoteSource.robinhood => 'Robinhood',
      PaperQuoteSource.schwab => 'Schwab',
      PaperQuoteSource.public => 'Public.com',
      PaperQuoteSource.selectedBrokerage => null,
    };
    if (!showPinSelector) {
      if (automaticLabel == null) return const SizedBox.shrink();
      final message = quoteSourceLabel == null
          ? 'Automatically uses $automaticLabel for Paper quotes. Paper fills stay in your separate Paper account.'
          : 'Uses $quoteSourceLabel quotes. Simulated trades stay in your separate Paper account.';
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Text(
          message,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      );
    }
    final items = <DropdownMenuItem<PaperQuoteSource>>[
      const DropdownMenuItem(
        value: PaperQuoteSource.selectedBrokerage,
        child: Text('Automatic'),
      ),
      if (hasRobinhood || config.paperQuoteSource == PaperQuoteSource.robinhood)
        DropdownMenuItem(
          value: PaperQuoteSource.robinhood,
          enabled: hasRobinhood,
          child: Text(hasRobinhood ? 'Robinhood' : 'Robinhood (not linked)'),
        ),
      if (hasSchwab || config.paperQuoteSource == PaperQuoteSource.schwab)
        DropdownMenuItem(
          value: PaperQuoteSource.schwab,
          enabled: hasSchwab,
          child: Text(hasSchwab ? 'Schwab' : 'Schwab (not linked)'),
        ),
      if (hasPublic || config.paperQuoteSource == PaperQuoteSource.public)
        DropdownMenuItem(
          value: PaperQuoteSource.public,
          enabled: hasPublic,
          child: Text(hasPublic ? 'Public.com' : 'Public.com (not linked)'),
        ),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<PaperQuoteSource>(
            key: const ValueKey('paperQuoteSource'),
            initialValue: config.paperQuoteSource,
            decoration: const InputDecoration(labelText: 'Paper quote source'),
            items: items,
            onChanged: (source) async {
              if (source == null || source == config.paperQuoteSource) return;
              final newConfig = _createFullConfigFromSettings(
                provider,
                baseConfig: config.copyWith(paperQuoteSource: source),
              );
              await provider.updateConfig(newConfig, widget.userDocRef);
            },
          ),
          const SizedBox(height: 4),
          Text(
            quoteSourceLabel == null
                ? '${AgenticTradingProvider.supportsAutoTradingBrokerage(activeSource) ? 'Follows the active $activeLabel account' : 'Prefers the active supported account, or falls back to the first linked supported account'} for live quotes. Pin a source to keep Paper quotes independent.'
                : 'Pinned to $quoteSourceLabel quotes. Strategy simulations will use $quoteSourceLabel data regardless of which account you view.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Future<String?> _showPromotionReadinessDialog(
    BuildContext context, {
    required PromotionReadinessReport readiness,
    required Set<BrokerageSource> linkedSources,
    String? initialPin,
  }) {
    String selectedPin = initialPin ?? 'auto';
    bool overrideConfirmed = readiness.isReady;

    Widget checkRow(String label, bool passed, String detail) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Icon(
              passed ? Icons.check_circle : Icons.warning_amber_rounded,
              size: 16,
              color: passed ? Colors.green : Colors.orange,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '$label ($detail)',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      );
    }

    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final m = readiness.metrics;
          return AlertDialog(
            title: const Text('Switch to real-money trading?'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Auto-trading is enabled. The next eligible cycle may submit real orders through your pinned brokerage.',
                    style: TextStyle(fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Paper Readiness Gate (${readiness.passedCount}/4)',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 6),
                  checkRow(
                    'Simulated Trades >= 25',
                    readiness.hasMinTrades,
                    '${m.completedTrades}',
                  ),
                  checkRow(
                    'Profit Factor >= 1.35',
                    readiness.hasMinProfitFactor,
                    m.profitFactor.toStringAsFixed(2),
                  ),
                  checkRow(
                    'Win Rate >= 50%',
                    readiness.hasMinWinRate,
                    '${m.winRatePercent.toStringAsFixed(1)}%',
                  ),
                  checkRow(
                    'Max Drawdown <= 10%',
                    readiness.hasMaxDrawdown,
                    '${m.maxDrawdownPercent.toStringAsFixed(1)}%',
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: [
                      'auto',
                      if (linkedSources.contains(BrokerageSource.robinhood))
                        'robinhood',
                      if (linkedSources.contains(BrokerageSource.schwab))
                        'schwab',
                      if (linkedSources.contains(BrokerageSource.public))
                        'public',
                    ].contains(selectedPin)
                        ? selectedPin
                        : 'auto',
                    decoration: const InputDecoration(
                      labelText: 'Live Execution Brokerage',
                      isDense: true,
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: 'auto',
                        child: Text('Automatic (Active Brokerage)'),
                      ),
                      if (linkedSources.contains(BrokerageSource.robinhood))
                        const DropdownMenuItem(
                          value: 'robinhood',
                          child: Text('Robinhood'),
                        ),
                      if (linkedSources.contains(BrokerageSource.schwab))
                        const DropdownMenuItem(
                          value: 'schwab',
                          child: Text('Schwab'),
                        ),
                      if (linkedSources.contains(BrokerageSource.public))
                        const DropdownMenuItem(
                          value: 'public',
                          child: Text('Public.com'),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        setDialogState(() => selectedPin = v);
                      }
                    },
                  ),
                  if (!readiness.isReady) ...[
                    const SizedBox(height: 8),
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text(
                        'Override readiness gate & accept live capital risk',
                        style: TextStyle(fontSize: 12),
                      ),
                      value: overrideConfirmed,
                      onChanged: (v) =>
                          setDialogState(() => overrideConfirmed = v ?? false),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: overrideConfirmed
                    ? () => Navigator.pop(ctx, selectedPin)
                    : null,
                child: const Text('Switch to Live'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildLiveAccountPinSelector(
    BuildContext context,
    AgenticTradingProvider provider,
    Set<BrokerageSource> linkedSources,
    BrokerageSource? activeSource,
  ) {
    final config = provider.config;
    final currentPin = config.liveAccountPin ?? 'auto';
    final hasRobinhood = linkedSources.contains(BrokerageSource.robinhood);
    final hasSchwab = linkedSources.contains(BrokerageSource.schwab);
    final hasPublic = linkedSources.contains(BrokerageSource.public);

    final items = <DropdownMenuItem<String>>[
      const DropdownMenuItem(
        value: 'auto',
        child: Text('Automatic (Active Brokerage)'),
      ),
      if (hasRobinhood || currentPin == 'robinhood')
        DropdownMenuItem(
          value: 'robinhood',
          enabled: hasRobinhood,
          child: Text(hasRobinhood ? 'Robinhood' : 'Robinhood (not linked)'),
        ),
      if (hasSchwab || currentPin == 'schwab')
        DropdownMenuItem(
          value: 'schwab',
          enabled: hasSchwab,
          child: Text(hasSchwab ? 'Schwab' : 'Schwab (not linked)'),
        ),
      if (hasPublic || currentPin == 'public')
        DropdownMenuItem(
          value: 'public',
          enabled: hasPublic,
          child: Text(hasPublic ? 'Public.com' : 'Public.com (not linked)'),
        ),
    ];

    final activeLabel = switch (activeSource) {
      BrokerageSource.robinhood => 'Robinhood',
      BrokerageSource.schwab => 'Schwab',
      BrokerageSource.public => 'Public.com',
      _ => 'selected brokerage',
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            key: const ValueKey('liveAccountPin'),
            isExpanded: true,
            initialValue: items.any((item) => item.value == currentPin)
                ? currentPin
                : 'auto',
            decoration: const InputDecoration(
              labelText: 'Authoritative Live Account Pin',
            ),
            items: items,
            onChanged: (value) async {
              if (value == null || value == currentPin) return;
              final newConfig = _createFullConfigFromSettings(
                provider,
                baseConfig: value == 'auto'
                    ? config.copyWith(clearLiveAccountPin: true)
                    : config.copyWith(liveAccountPin: value),
              );
              await provider.updateConfig(newConfig, widget.userDocRef);
            },
          ),
          const SizedBox(height: 4),
          Text(
            currentPin == 'auto'
                ? 'Routes live automated orders to the active $activeLabel account. Pin a brokerage to prevent cross-broker routing.'
                : 'Pinned to $currentPin. Live automated orders execute strictly through this brokerage.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildCardExecutionSettings(
    BuildContext context,
    AgenticTradingProvider agenticTradingProvider,
    bool hasSupportedBrokerage,
    bool hasBrokerage,
    bool hasPaperQuoteSource,
    Set<BrokerageSource> linkedQuoteSources,
    BrokerageSource? activeSource,
    BrokerageSource? automaticPaperQuoteSource,
    bool canChangePaperMode,
  ) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        if (!hasSupportedBrokerage &&
            (!hasBrokerage || !agenticTradingProvider.config.paperTradingMode))
          ListTile(
            leading:
                Icon(Icons.lock_outline, color: colorScheme.onSurfaceVariant),
            title: const Text('Automated Paper Tests'),
            subtitle: Text(
              hasBrokerage
                  ? 'Link Robinhood, Schwab, or Public.com to provide Paper quotes. Live orders require the active account to be Robinhood, Schwab, or Public.com.'
                  : 'Link a Robinhood, Schwab, or Public.com account to provide Paper quotes and run automated Paper tests.',
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          )
        else
          SwitchListTile(
            key: const ValueKey('paperTradingMode'),
            value: agenticTradingProvider.config.paperTradingMode,
            onChanged: !canChangePaperMode
                ? null
                : (value) async {
                    if (value && !hasSupportedBrokerage) return;
                    String? chosenPin =
                        agenticTradingProvider.config.liveAccountPin;
                    if (!value &&
                        agenticTradingProvider.config.autoTradeEnabled) {
                      final readiness = StrategyDriftMonitorService
                          .evaluatePromotionReadiness(
                        agenticTradingProvider.autoTradeHistory,
                      );
                      final result = await _showPromotionReadinessDialog(
                        context,
                        readiness: readiness,
                        linkedSources: linkedQuoteSources,
                        initialPin: chosenPin,
                      );
                      if (result == null) return;
                      chosenPin = result;
                    }
                    final newConfig = _createFullConfigFromSettings(
                      agenticTradingProvider,
                      baseConfig: agenticTradingProvider.config.copyWith(
                        paperTradingMode: value,
                        liveAccountPin: chosenPin == 'auto' ? null : chosenPin,
                        clearLiveAccountPin: chosenPin == 'auto',
                      ),
                    );
                    await agenticTradingProvider.updateConfig(
                        newConfig, widget.userDocRef);
                  },
            activeThumbColor: Colors.blue,
            title: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                Text(
                  'Paper Trading Mode',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    color: colorScheme.onSurface,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: agenticTradingProvider.config.paperTradingMode
                        ? Colors.blue
                        : Colors.green,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    agenticTradingProvider.config.paperTradingMode
                        ? 'PAPER'
                        : 'LIVE',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            subtitle: Text(
              hasSupportedBrokerage || hasPaperQuoteSource
                  ? 'Simulate orders with real-time quotes. Paper cash, positions and fills stay separate — no real money is used.'
                  : 'Link Robinhood, Schwab, or Public.com to provide Paper quotes. Paper orders remain simulated.',
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
              ),
            ),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          ),
        const Divider(height: 1),
        // Require Approval
        SwitchListTile(
          key: const ValueKey('requireApproval'),
          value: agenticTradingProvider.config.requireApproval,
          onChanged: (value) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config
                    .copyWith(requireApproval: value));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          activeThumbColor: Colors.amber[800],
          title: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                'Require Approval',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                  color: colorScheme.onSurface,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: agenticTradingProvider.config.requireApproval
                      ? Colors.amber[800]
                      : Colors.teal,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  agenticTradingProvider.config.requireApproval
                      ? 'REVIEW'
                      : 'AUTO',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          subtitle: Text(
            agenticTradingProvider.config.requireApproval
                ? 'Orders wait for your review in the app and will not execute unattended.'
                : 'Orders execute automatically without manual confirmation.',
            style: TextStyle(
              fontSize: 13,
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        ),
        const Divider(height: 1),
        Builder(
          builder: (context) {
            final config = agenticTradingProvider.config;
            final selected = <String>{
              if (config.stocksAutoTradeEnabled) 'stocks',
              if (config.singleLegOptionsAutoEnabled) 'options',
            };
            final String subtitleText;
            final bool showWarning =
                config.autoTradeEnabled && selected.isEmpty;
            if (selected.length == 2) {
              subtitleText = 'Trading Stocks & Options';
            } else if (config.stocksAutoTradeEnabled) {
              subtitleText = 'Trading Stocks only';
            } else if (config.singleLegOptionsAutoEnabled) {
              subtitleText = 'Trading Options only';
            } else {
              subtitleText = 'Select at least one asset class';
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Text(
                              'Asset Classes',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                                color: colorScheme.onSurface,
                              ),
                            ),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                FilterChip(
                                  key:
                                      const ValueKey('asset-class-stocks-chip'),
                                  label: const Text('Stocks'),
                                  selected: config.stocksAutoTradeEnabled,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: const StadiumBorder(),
                                  onSelected: (value) {
                                    final newConfig =
                                        _createFullConfigFromSettings(
                                      agenticTradingProvider,
                                      baseConfig: config.copyWith(
                                        stocksAutoTradeEnabled: value,
                                      ),
                                    );
                                    agenticTradingProvider.updateConfig(
                                      newConfig,
                                      widget.userDocRef,
                                    );
                                  },
                                ),
                                FilterChip(
                                  key: const ValueKey(
                                      'asset-class-options-chip'),
                                  label: const Text('Options'),
                                  selected: config.singleLegOptionsAutoEnabled,
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  shape: const StadiumBorder(),
                                  onSelected: (value) {
                                    final newConfig =
                                        _createFullConfigFromSettings(
                                      agenticTradingProvider,
                                      baseConfig: config.copyWith(
                                        singleLegOptionsAutoEnabled: value,
                                      ),
                                    );
                                    agenticTradingProvider.updateConfig(
                                      newConfig,
                                      widget.userDocRef,
                                    );
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (showWarning) ...[
                    const SizedBox(height: 6),
                    Text(
                      subtitleText,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildExecutionSettings(
      BuildContext context, AgenticTradingProvider agenticTradingProvider) {
    final colorScheme = Theme.of(context).colorScheme;
    final brokerageUserStore =
        Provider.of<BrokerageUserStore>(context, listen: false);
    final activeSource = brokerageUserStore.currentUser?.source;
    final linkedQuoteSources = brokerageUserStore.items
        .map((user) => user.source)
        .where(AgenticTradingProvider.supportsAutoTradingBrokerage)
        .toSet();
    final automaticPaperQuoteSource =
        AgenticTradingProvider.resolvePaperQuoteUser(
      userStore: brokerageUserStore,
      source: PaperQuoteSource.selectedBrokerage,
    )?.source;
    return _buildSection(
      context: context,
      title: 'Execution Settings',
      icon: Icons.settings,
      subtitle: Text(
        'Timeframe, check frequency, cooldown & hours',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      initiallyExpanded: widget.initialSection == 'executionHours' ||
          widget.initialSection == 'cooldown',
      children: [
        if (agenticTradingProvider.config.paperTradingMode)
          _buildPaperQuoteSourceSelector(
            context,
            agenticTradingProvider,
            linkedQuoteSources,
            activeSource,
            automaticPaperQuoteSource,
          )
        else
          _buildLiveAccountPinSelector(
            context,
            agenticTradingProvider,
            linkedQuoteSources,
            activeSource,
          ),
        const SizedBox(height: 12),
        _buildSymbolFilterInput(context),
        const SizedBox(height: 16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Trading Interval',
                style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 4),
            Text(
              'Determines candle resolution for indicator analysis: 15m (intraday momentum), 1h (swing trading), 1d (position swing).',
              style:
                  TextStyle(fontSize: 12, color: colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  padding: WidgetStateProperty.all(EdgeInsets.zero),
                  shape: WidgetStateProperty.all(
                    RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                segments: const [
                  ButtonSegment<String>(
                    value: '15m',
                    label: Text('15 Min'),
                    icon: Icon(Icons.timer_outlined, size: 16),
                  ),
                  ButtonSegment<String>(
                    value: '1h',
                    label: Text('1 Hour'),
                    icon: Icon(Icons.access_time, size: 16),
                  ),
                  ButtonSegment<String>(
                    value: '1d',
                    label: Text('1 Day'),
                    icon: Icon(Icons.calendar_today, size: 16),
                  ),
                ],
                selected: {_interval},
                onSelectionChanged: (Set<String> newSelection) {
                  setState(() {
                    _interval = newSelection.first;
                  });
                  final provider = Provider.of<AgenticTradingProvider>(context,
                      listen: false);
                  final newConfig = _createFullConfigFromSettings(provider,
                      baseConfig: provider.config.copyWith(
                          strategyConfig: provider.config.strategyConfig
                              .copyWith(interval: _interval)));
                  provider.updateConfig(newConfig, widget.userDocRef);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildNumberField(
          controller: _checkIntervalController,
          label: 'Foreground Check Frequency (minutes)',
          helperText:
              'Scan frequency while the app is open. When backgrounded, the OS schedules automated evaluations every ~15 minutes.',
          icon: Icons.update,
          min: 1,
          suffixText: 'min',
        ),
        const SizedBox(height: 16),
        _highlightWrap(
          'cooldown',
          _cooldownKey,
          _buildNumberField(
            controller: _autoTradeCooldownController,
            label: 'Cooldown Period (minutes)',
            helperText:
                'Minimum wait time between automated trades to prevent over-trading',
            icon: Icons.timer,
            min: 1,
            suffixText: 'min',
          ),
        ),
        const SizedBox(height: 16),
        const _BackgroundActivityPanel(),
        const SizedBox(height: 16),
        // Extended Trading Hours Section
        _highlightWrap(
          'executionHours',
          _executionHoursKey,
          _buildSubsectionTitle(context, 'Extended Hours'),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.1),
            ),
          ),
          child: Column(
            children: [
              _buildSimpleSwitch(
                context,
                'Pre-Market',
                '4:00 AM - 9:30 AM ET (pre-market liquidity is thin; wider bid-ask spreads apply)',
                agenticTradingProvider.config.allowPreMarketTrading,
                (val) {
                  final newConfig = _createFullConfigFromSettings(
                      agenticTradingProvider,
                      baseConfig: agenticTradingProvider.config
                          .copyWith(allowPreMarketTrading: val));
                  agenticTradingProvider.updateConfig(
                      newConfig, widget.userDocRef);
                },
              ),
              Divider(
                  height: 1, color: colorScheme.outline.withValues(alpha: 0.1)),
              _buildSimpleSwitch(
                context,
                'After-Hours',
                'Regular close - 8:00 PM ET (after-hours liquidity is thin; wider bid-ask spreads apply)',
                agenticTradingProvider.config.allowAfterHoursTrading,
                (val) {
                  final newConfig = _createFullConfigFromSettings(
                      agenticTradingProvider,
                      baseConfig: agenticTradingProvider.config
                          .copyWith(allowAfterHoursTrading: val));
                  agenticTradingProvider.updateConfig(
                      newConfig, widget.userDocRef);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(
                Icons.info_outline,
                size: 16,
                color: colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Regular market: 9:30 AM - 4:00 PM ET on trading days; scheduled early closes apply',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSimpleSwitch(BuildContext context, String title, String subtitle,
      bool value, ValueChanged<bool> onChanged) {
    return Material(
      color: Colors.transparent,
      child: SwitchListTile(
        title: Text(title,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        value: value,
        onChanged: onChanged,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
        visualDensity: VisualDensity.compact,
      ),
    );
  }

  void _showDiversificationHelpDialog(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.pie_chart, color: colorScheme.primary, size: 28),
        title: const Text('Portfolio Diversification Controls'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Why Diversification Matters',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Diversification prevents over-exposure to a single market sector or clustered group of correlated stocks.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              _buildHelpBullet(
                context,
                title: 'Sector Exposure Limits',
                description:
                    'Enforces a maximum percentage cap on any single GICS market sector (e.g. Technology, Healthcare). If a sector reaches its cap, new entries in that sector are paused.',
              ),
              const SizedBox(height: 8),
              _buildHelpBullet(
                context,
                title: 'Correlation Checks',
                description:
                    'Calculates statistical price correlation with existing holdings. Rejects entries that are too heavily correlated with stocks you already own to reduce systemic risk.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Widget _highlightWrap(String sectionId, GlobalKey key, Widget child) {
    final isHighlighted = _highlightedSection == sectionId;
    final colorScheme = Theme.of(context).colorScheme;
    return AnimatedContainer(
      key: key,
      duration: const Duration(milliseconds: 350),
      padding: isHighlighted ? const EdgeInsets.all(6) : EdgeInsets.zero,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        color: isHighlighted
            ? colorScheme.primary.withValues(alpha: 0.1)
            : Colors.transparent,
        border: isHighlighted
            ? Border.all(color: colorScheme.primary.withValues(alpha: 0.6))
            : null,
      ),
      child: child,
    );
  }

  Widget _buildRiskManagement(
      BuildContext context, AgenticTradingProvider agenticTradingProvider,
      {Key? key, bool initiallyExpanded = false}) {
    final dollarCap =
        _formattedCapitalBudgetCap(context, agenticTradingProvider);
    final strategy = agenticTradingProvider.config.strategyConfig;
    final currentSizingMode = strategy.positionSizingMode;
    final currentLimitMode = strategy.positionLimitMode;

    return _buildSection(
      key: key,
      context: context,
      title: 'Risk Management',
      icon: Icons.security,
      subtitle: Text(
        'Position sizing, caps, drawdowns & macro gates',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      initiallyExpanded: initiallyExpanded,
      children: [
        // -------------------------------------------------------------
        // Pillar 1: Sizing Engine (Order & Position Sizing + Simulator)
        // -------------------------------------------------------------
        _buildSubsectionTitle(
          context,
          'Trade Sizing',
          onHelp: () => _showTradeSizingHelpDialog(context),
          helpTooltip: 'About Trade Sizing and volatility risk formulas',
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4.0),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<PositionSizingMode>(
              key: const ValueKey('position-sizing-mode-segmented-button'),
              style: ButtonStyle(
                visualDensity: VisualDensity.standard,
                textStyle: WidgetStateProperty.all(
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              segments: const [
                ButtonSegment(
                  value: PositionSizingMode.fixedShares,
                  icon: Icon(Icons.numbers, size: 16),
                  label:
                      FittedBox(fit: BoxFit.scaleDown, child: Text('Shares')),
                ),
                ButtonSegment(
                  value: PositionSizingMode.targetDollar,
                  icon: Icon(Icons.attach_money, size: 16),
                  label:
                      FittedBox(fit: BoxFit.scaleDown, child: Text('Dollars')),
                ),
                ButtonSegment(
                  value: PositionSizingMode.dynamicRisk,
                  icon: Icon(Icons.show_chart, size: 16),
                  label:
                      FittedBox(fit: BoxFit.scaleDown, child: Text('Dynamic')),
                ),
              ],
              selected: {currentSizingMode},
              onSelectionChanged: (newSelection) {
                if (newSelection.isNotEmpty) {
                  final newMode = newSelection.first;
                  final newConfig = _createFullConfigFromSettings(
                    agenticTradingProvider,
                    baseConfig: agenticTradingProvider.config.copyWith(
                      strategyConfig: strategy.copyWith(
                        positionSizingMode: newMode,
                        enableDynamicPositionSizing:
                            newMode == PositionSizingMode.dynamicRisk,
                      ),
                    ),
                  );
                  agenticTradingProvider.updateConfig(
                      newConfig, widget.userDocRef);
                }
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (currentSizingMode == PositionSizingMode.fixedShares) ...[
          _buildNumberField(
            controller: _tradeQuantityController,
            label: 'Trade Quantity',
            helperText:
                'Fixed number of shares to trade per order. Must be at or below Max Position Size.',
            icon: Icons.shopping_cart,
            min: 1,
          ),
        ] else if (currentSizingMode == PositionSizingMode.targetDollar) ...[
          _buildNumberField(
            controller: _targetDollarAllocationController,
            label: 'Target Dollar Allocation',
            helperText:
                'Target dollar amount to allocate per order (shares = floor(target / price)). Minimum 1 share.',
            icon: Icons.attach_money,
            isDecimal: true,
            min: 10.0,
            suffixText: '\$',
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(10),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color:
                  Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: Theme.of(context)
                    .colorScheme
                    .primary
                    .withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.auto_graph,
                    size: 16, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Dynamic sizing pairs Risk % (account risk budget) with ATR Multiplier (volatility stop distance) to equalize real dollar risk across stocks.',
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.onSurface,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
          ),
          _buildNumberField(
            controller: _riskPerTradeController,
            label: 'Risk Per Trade %',
            helperText:
                '% of account equity to risk per trade (e.g. 1.0 for 1% risk budget)',
            icon: Icons.percent,
            isDecimal: true,
            min: 0.01,
            max: 100,
            suffixText: '%',
          ),
          const SizedBox(height: 16),
          _buildNumberField(
            controller: _atrMultiplierController,
            label: 'ATR Multiplier',
            helperText: 'Multiplier for Stop Loss distance (e.g. 2.0x ATR)',
            icon: Icons.close,
            isDecimal: true,
            min: 0.1,
            suffixText: 'x',
          ),
        ],
        const SizedBox(height: 16),
        _buildSubsectionTitle(
          context,
          'Position Sizing',
          onHelp: () => _showPositionSizingHelpDialog(context),
          helpTooltip: 'About Position Sizing ceilings and limits',
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4.0),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<PositionLimitMode>(
              key: const ValueKey('position-limit-mode-segmented-button'),
              style: ButtonStyle(
                visualDensity: VisualDensity.standard,
                textStyle: WidgetStateProperty.all(
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
              segments: const [
                ButtonSegment(
                  icon: Icon(Icons.numbers, size: 16),
                  value: PositionLimitMode.maxShares,
                  label: Text('Shares'),
                ),
                ButtonSegment(
                  icon: Icon(Icons.percent, size: 16),
                  value: PositionLimitMode.maxPercent,
                  label: Text('Percentage'),
                ),
              ],
              selected: {currentLimitMode},
              onSelectionChanged: (newSelection) {
                if (newSelection.isNotEmpty) {
                  final newMode = newSelection.first;
                  final newConfig = _createFullConfigFromSettings(
                    agenticTradingProvider,
                    baseConfig: agenticTradingProvider.config.copyWith(
                      strategyConfig: strategy.copyWith(
                        positionLimitMode: newMode,
                      ),
                    ),
                  );
                  agenticTradingProvider.updateConfig(
                      newConfig, widget.userDocRef);
                }
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (currentLimitMode == PositionLimitMode.maxShares) ...[
          _buildNumberField(
            controller: _maxPositionSizeController,
            label: 'Max Position Size',
            helperText:
                'Safety ceiling: maximum cumulative shares allowed to hold in any single stock. Orders that would exceed this limit are declined.',
            icon: Icons.horizontal_rule,
            min: 1,
          ),
        ] else ...[
          _buildNumberField(
            controller: _maxPortfolioConcentrationController,
            label: 'Max Single-Stock Concentration %',
            helperText:
                'Safety ceiling: maximum percentage of portfolio equity allowed in any single stock. Orders that would exceed this limit are declined.',
            icon: Icons.pie_chart,
            isDecimal: true,
            min: 0,
            max: 100,
            suffixText: '%',
          ),
        ],
        const SizedBox(height: 16),
        PositionSizingSimulatorWidget(
          config: strategy,
          isPaperTrading: agenticTradingProvider.config.paperTradingMode,
        ),
        const SizedBox(height: 16),

        // -------------------------------------------------------------
        // Pillar 2: Account Safeguards (Capital, Daily Limit, Drawdown)
        // -------------------------------------------------------------
        _buildSubsectionTitle(
          context,
          'Account Safeguards',
          onHelp: () => CapitalBudgetCard.showCapitalBudgetDialog(context),
          helpTooltip: 'About Capital Budget and Account Safeguards',
        ),
        const SizedBox(height: 8),
        _highlightWrap(
          'capitalBudget',
          _capitalBudgetKey,
          CapitalBudgetCard(
            cardKey: const ValueKey('quant-pro-capital-allocation-card'),
            title: 'Capital Budget',
            subtitle: 'Max portfolio equity allocated to automated trading',
            allocationPercent:
                (strategy.totalCapitalBudgetPercent * 100).clamp(5.0, 100.0),
            formattedDollarCap: dollarCap,
            onAllocationChanged: (fraction) => _handleCapitalAllocationChanged(
              agenticTradingProvider,
              fraction,
            ),
          ),
        ),
        const SizedBox(height: 14),
        _buildNumberField(
          controller: _dailyTradeLimitController,
          label: 'Daily Trade Limit',
          helperText:
              'Maximum automated trades allowed per day (resets at market open)',
          icon: Icons.calendar_today,
          min: 1,
        ),
        const SizedBox(height: 14),
        _buildSwitchListTile(
          'enableDrawdownProtection',
          'Drawdown Protection (Circuit Breaker)',
          'Automatically halt auto-trading if cumulative peak-to-trough account drawdown exceeds threshold',
          agenticTradingProvider,
          defaultValue: false,
          value: strategy.enableDrawdownProtection,
          onChanged: (value) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig:
                        strategy.copyWith(enableDrawdownProtection: value)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          extraContent: _buildNumberField(
            controller: _maxDrawdownController,
            label: 'Max Drawdown %',
            helperText:
                'Halt all auto-trading if peak-to-trough account loss reaches this %',
            icon: Icons.trending_down,
            isDecimal: true,
            min: 0,
            max: 100,
            suffixText: '%',
          ),
        ),
        const SizedBox(height: 8),
        _buildSwitchListTile(
          'autoDemoteToPaperOnDrift',
          'Auto-Demote to Paper on Drift',
          'Reverts Live auto-trading to Paper mode if win-rate or drawdown drifts >2σ from backtest baseline.',
          agenticTradingProvider,
          defaultValue: false,
          value: agenticTradingProvider.config.autoDemoteToPaperOnDrift,
          onChanged: (value) {
            final newConfig = _createFullConfigFromSettings(
              agenticTradingProvider,
              baseConfig: agenticTradingProvider.config.copyWith(
                autoDemoteToPaperOnDrift: value,
              ),
            );
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
        ),
        _highlightWrap(
          'earningsBlackout',
          _earningsBlackoutKey,
          _buildSwitchListTile(
            'earningsBlackoutEnabled',
            'Earnings Blackout Gate',
            'Pause automated BUY entries within ${agenticTradingProvider.config.earningsBlackoutDays} ${agenticTradingProvider.config.earningsBlackoutDays == 1 ? 'day' : 'days'} of corporate earnings.',
            agenticTradingProvider,
            value: agenticTradingProvider.config.earningsBlackoutEnabled,
            titleWidget: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    'Earnings Blackout Gate',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Tooltip(
                  message: 'Learn about Earnings Blackout Gate',
                  child: InkWell(
                    key: const ValueKey('earningsBlackoutHelpButton'),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _showEarningsBlackoutHelpDialog(context),
                    child: Padding(
                      padding: const EdgeInsets.all(2.0),
                      child: Icon(
                        Icons.info_outline,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            onChanged: (value) {
              final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                  earningsBlackoutEnabled: value,
                ),
              );
              agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
            },
            extraContent: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Blackout Window:',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                for (final days in [1, 3, 5, 7])
                  ChoiceChip(
                    label: Text('${days}d'),
                    selected:
                        agenticTradingProvider.config.earningsBlackoutDays ==
                            days,
                    onSelected: (_) {
                      final newConfig = _createFullConfigFromSettings(
                        agenticTradingProvider,
                        baseConfig: agenticTradingProvider.config.copyWith(
                          earningsBlackoutDays: days,
                        ),
                      );
                      agenticTradingProvider.updateConfig(
                          newConfig, widget.userDocRef);
                    },
                  ),
              ],
            ),
          ),
        ),
        _highlightWrap(
          'macroBlackout',
          _macroBlackoutKey,
          _buildSwitchListTile(
            'macroEventBlackoutEnabled',
            'Macro Catalyst Blackout',
            'Pause automated BUY entries -${agenticTradingProvider.config.macroPreEventMinutes}m / +${agenticTradingProvider.config.macroPostEventMinutes}m around FOMC, CPI, PCE, NFP & OPEX.',
            agenticTradingProvider,
            value: agenticTradingProvider.config.macroEventBlackoutEnabled,
            onChanged: (value) {
              final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                  macroEventBlackoutEnabled: value,
                ),
              );
              agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
            },
            extraContent: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Pre-Event:',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                for (final mins in [30, 60, 90])
                  ChoiceChip(
                    label: Text('${mins}m'),
                    selected:
                        agenticTradingProvider.config.macroPreEventMinutes ==
                            mins,
                    onSelected: (_) {
                      final newConfig = _createFullConfigFromSettings(
                        agenticTradingProvider,
                        baseConfig: agenticTradingProvider.config.copyWith(
                          macroPreEventMinutes: mins,
                        ),
                      );
                      agenticTradingProvider.updateConfig(
                          newConfig, widget.userDocRef);
                    },
                  ),
                Text(
                  'Post-Event:',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                for (final mins in [15, 30, 60])
                  ChoiceChip(
                    label: Text('${mins}m'),
                    selected:
                        agenticTradingProvider.config.macroPostEventMinutes ==
                            mins,
                    onSelected: (_) {
                      final newConfig = _createFullConfigFromSettings(
                        agenticTradingProvider,
                        baseConfig: agenticTradingProvider.config.copyWith(
                          macroPostEventMinutes: mins,
                        ),
                      );
                      agenticTradingProvider.updateConfig(
                          newConfig, widget.userDocRef);
                    },
                  ),
              ],
            ),
          ),
        ),
        _highlightWrap(
          'sectorVelocity',
          _sectorVelocityKey,
          _buildSwitchListTile(
            'enableSectorBreadthFilter',
            'Sector Velocity Pre-Entry Gate',
            'Suppress BUY entries in lagging SPDR sectors and prioritize leading sectors vs. SPY.',
            agenticTradingProvider,
            value: agenticTradingProvider.config.enableSectorBreadthFilter,
            onChanged: (value) {
              final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                  enableSectorBreadthFilter: value,
                ),
              );
              agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
            },
          ),
        ),
        const SizedBox(height: 4),

        // -------------------------------------------------------------
        // Pillar 3: Macro & Market Defense (Regime & IV Filters)
        // -------------------------------------------------------------
        _buildSubsectionTitle(
          context,
          'Macro & Market Defense',
          onHelp: () => _showMacroRegimeHelpDialog(context),
          helpTooltip: 'Explain Risk-On vs. Risk-Off regimes',
        ),
        const SizedBox(height: 8),
        Builder(
          builder: (context) {
            final theme = Theme.of(context);
            final colorScheme = theme.colorScheme;
            final policy = strategy.macroRiskOffPolicy;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Macro Risk-Off Policy',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  policy.description,
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<MacroRiskOffPolicy>(
                    key: const ValueKey('macro-risk-off-policy-selector'),
                    showSelectedIcon: false,
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const [
                      ButtonSegment<MacroRiskOffPolicy>(
                        value: MacroRiskOffPolicy.ignore,
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Ignore'),
                        ),
                      ),
                      ButtonSegment<MacroRiskOffPolicy>(
                        value: MacroRiskOffPolicy.reduceSize,
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Reduce'),
                        ),
                      ),
                      ButtonSegment<MacroRiskOffPolicy>(
                        value: MacroRiskOffPolicy.blockEntries,
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Block'),
                        ),
                      ),
                    ],
                    selected: {policy},
                    onSelectionChanged: (Set<MacroRiskOffPolicy> selected) {
                      final nextPolicy = selected.first;
                      final newConfig = _createFullConfigFromSettings(
                        agenticTradingProvider,
                        baseConfig: agenticTradingProvider.config.copyWith(
                          strategyConfig:
                              strategy.copyWith(macroRiskOffPolicy: nextPolicy),
                        ),
                      );
                      agenticTradingProvider.updateConfig(
                          newConfig, widget.userDocRef);
                    },
                  ),
                ),
                if (policy == MacroRiskOffPolicy.reduceSize) ...[
                  const SizedBox(height: 12),
                  _buildNumberField(
                    controller: _riskOffSizeReductionController,
                    label: 'Reduction %',
                    helperText: 'Percentage to cut position size (e.g. 50.0)',
                    icon: Icons.cut,
                    isDecimal: true,
                    min: 0,
                    max: 100,
                    suffixText: '%',
                  ),
                ],
                const SizedBox(height: 16),
                _buildSwitchListTile(
                  'enableVolatilityFilters',
                  'Volatility Filters (IV Rank)',
                  'Restrict trade entries to symbols whose Implied Volatility Rank is within target bounds',
                  agenticTradingProvider,
                  defaultValue: false,
                  value: strategy.enableVolatilityFilters,
                  onChanged: (value) {
                    final newConfig = _createFullConfigFromSettings(
                        agenticTradingProvider,
                        baseConfig: agenticTradingProvider.config.copyWith(
                            strategyConfig: strategy.copyWith(
                                enableVolatilityFilters: value)));
                    agenticTradingProvider.updateConfig(
                        newConfig, widget.userDocRef);
                  },
                  extraContent: Row(
                    children: [
                      Expanded(
                        child: _buildNumberField(
                          controller: _minVolatilityController,
                          label: 'Min Volatility',
                          helperText: 'Minimum IV Rank threshold (0-100%)',
                          icon: Icons.show_chart,
                          isDecimal: true,
                          min: 0,
                          max: 100,
                          suffixText: '%',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _buildNumberField(
                          controller: _maxVolatilityController,
                          label: 'Max Volatility',
                          helperText: 'Maximum IV Rank ceiling (0-100%)',
                          icon: Icons.show_chart,
                          isDecimal: true,
                          min: 0,
                          max: 100,
                          suffixText: '%',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // -------------------------------------------------------------
        // Pillar 4: Portfolio Diversification (Sector & Correlation)
        // -------------------------------------------------------------
        _buildSubsectionTitle(
          context,
          'Portfolio Diversification',
          onHelp: () => _showDiversificationHelpDialog(context),
          helpTooltip: 'About Sector Limits and Correlation Diversification',
        ),
        const SizedBox(height: 8),
        _buildSwitchListTile(
          'enableSectorLimits',
          'Sector Exposure Limits',
          'Cap maximum portfolio capital allocated to any single GICS market sector',
          agenticTradingProvider,
          defaultValue: false,
          value: strategy.enableSectorLimits,
          onChanged: (value) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig:
                        strategy.copyWith(enableSectorLimits: value)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          extraContent: _buildNumberField(
            controller: _maxSectorExposureController,
            label: 'Max Sector Exposure %',
            helperText:
                'Maximum portfolio percentage allocated to a single sector',
            icon: Icons.pie_chart,
            isDecimal: true,
            min: 0,
            max: 100,
            suffixText: '%',
          ),
        ),
        const SizedBox(height: 14),
        _buildSwitchListTile(
          'enableCorrelationChecks',
          'Correlation Checks',
          'Reject new entries if correlation with existing open holdings exceeds threshold',
          agenticTradingProvider,
          defaultValue: false,
          value: strategy.enableCorrelationChecks,
          onChanged: (value) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig:
                        strategy.copyWith(enableCorrelationChecks: value)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          extraContent: _buildNumberField(
            controller: _maxCorrelationController,
            label: 'Max Correlation',
            helperText:
                'Max correlation with existing holdings to enforce diversification',
            icon: Icons.compare_arrows,
            isDecimal: true,
            min: 0,
            max: 100,
            suffixText: '%',
          ),
        ),
      ],
    );
  }

  Widget _buildSubsectionTitle(
    BuildContext context,
    String title, {
    VoidCallback? onHelp,
    String? helpTooltip,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 12.0, bottom: 8.0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colorScheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            if (onHelp != null) ...[
              const SizedBox(width: 6),
              Tooltip(
                message: helpTooltip ?? 'About $title',
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onHelp,
                  child: Padding(
                    padding: const EdgeInsets.all(2.0),
                    child: Icon(
                      Icons.info_outline,
                      size: 16,
                      color: colorScheme.primary,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _showTradeSizingHelpDialog(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.tune, color: colorScheme.primary, size: 28),
        title: const Text('Understanding Trade Sizing'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'What is Trade Sizing?',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Trade Sizing dictates how many shares are purchased for each individual automated order.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              _buildHelpBullet(
                context,
                title: 'Fixed Shares',
                description:
                    'Trades an exact share count (e.g. 5 shares) per order. Simple and fixed, but does not adapt to stock price or portfolio growth.',
              ),
              const SizedBox(height: 8),
              _buildHelpBullet(
                context,
                title: 'Target Dollar',
                description:
                    'Allocates a fixed dollar budget (e.g. \$1,000) per order: shares = floor(target / price). Automatically buys more shares of lower-priced stocks and fewer of higher-priced stocks.',
              ),
              const SizedBox(height: 8),
              _buildHelpBullet(
                context,
                title: 'Dynamic Risk % (Volatility Adjusted)',
                description:
                    'Uses the quantitative Van Tharp / Turtle model to normalize true dollar risk across all assets based on market volatility (ATR).',
              ),
              const SizedBox(height: 14),
              Divider(color: colorScheme.outline.withValues(alpha: 0.15)),
              const SizedBox(height: 10),
              Text(
                'Why Risk % and ATR Multiplier Are Complementary',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colorScheme.primary.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Shares = (Equity × Risk %) / (ATR × Multiplier)',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '• Risk Per Trade % (Numerator): The dollar loss budget if stopped out (e.g. 1% on \$100k = \$1,000 risk).\n'
                      '• ATR Multiplier (Denominator): The stop loss distance in dollars/share based on volatility (e.g. 2.0x ATR).\n'
                      '• Dynamic Balancing: Low-volatility stocks receive more shares; high-volatility stocks receive fewer shares. Both risk the exact same dollar amount.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 11,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '• Minimum 1 share is always enforced when purchasing power allows.\n'
                '• All orders are additionally guarded by your cumulative Position Sizing and Capital Budget limits.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontSize: 11,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  void _showPositionSizingHelpDialog(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.shield_outlined, color: colorScheme.primary, size: 28),
        title: const Text('Understanding Position Sizing & Limits'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'What is Position Sizing?',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'While Trade Sizing limits an individual order, Position Sizing sets the hard cumulative ceiling on how much of any single stock you can hold across multiple trades.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              _buildHelpBullet(
                context,
                title: 'Max Shares Mode',
                description:
                    'Caps cumulative shares in any single ticker (e.g. max 50 shares). New orders that would exceed this count are declined by RiskGuard.',
              ),
              const SizedBox(height: 8),
              _buildHelpBullet(
                context,
                title: 'Max Portfolio % Mode',
                description:
                    'Caps cumulative exposure as a percentage of total portfolio equity (e.g. max 20% in one stock). Scales dynamically as your account balance changes.',
              ),
              const SizedBox(height: 14),
              Divider(color: colorScheme.outline.withValues(alpha: 0.15)),
              const SizedBox(height: 10),
              Text(
                'The 3-Tier Risk Hierarchy',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '1. Trade Sizing: How many shares to buy in ONE order.\n'
                '2. Position Sizing: Maximum cumulative shares or % held in ONE stock.\n'
                '3. Capital Budget: Maximum portfolio equity deployed across ALL auto-trading positions combined.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Widget _buildHelpBullet(
    BuildContext context, {
    required String title,
    required String description,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: colorScheme.primary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          description,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            height: 1.3,
          ),
        ),
      ],
    );
  }

  void _showMacroRegimeHelpDialog(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.public, color: colorScheme.primary, size: 28),
        title: const Text('Understanding Market Regimes'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'What is a Market Regime?',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Market regimes classify broad market conditions using 21 macroeconomic indicators, including Treasury yield spreads, VIX volatility, credit spreads, and inflation expectations.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              _buildRegimeExplanationRow(
                context,
                icon: Icons.trending_up,
                color: Colors.green,
                title: '🟢 RISK-ON (Bullish / Favorable)',
                description:
                    'Strong market tailwinds, low volatility (VIX < 18), and tight credit spreads. Favorable for momentum, breakouts, and full position sizing.',
              ),
              const SizedBox(height: 10),
              _buildRegimeExplanationRow(
                context,
                icon: Icons.trending_down,
                color: Colors.red,
                title: '🔴 RISK-OFF (Defensive / High Risk)',
                description:
                    'Elevated systemic stress, rising fear (VIX > 25), inverted yield curves, or widening credit spreads. High risk of trade failure; defensive capital preservation is key.',
              ),
              const SizedBox(height: 10),
              _buildRegimeExplanationRow(
                context,
                icon: Icons.trending_flat,
                color: Colors.amber,
                title: '🟡 NEUTRAL (Mixed / Transition)',
                description:
                    'Conflicting economic signals and sector rotation. Best suited for range-bound income and high-quality setups.',
              ),
              const SizedBox(height: 14),
              Divider(color: colorScheme.outline.withValues(alpha: 0.15)),
              const SizedBox(height: 10),
              Text(
                'How the Policy Protects You',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '• Ignore: Continues buying normally regardless of macro market headwinds.\n'
                '• Reduce Size (Recommended): Automatically scales down BUY sizes by your configured percentage (e.g. 50%) during Risk-Off regimes to limit downside exposure.\n'
                '• Block Entries: Halts all automated new BUY orders until the broad market stabilizes.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Widget _buildRegimeExplanationRow(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String description,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  void _showEarningsBlackoutHelpDialog(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.event_busy, color: colorScheme.primary, size: 28),
        title: const Text('Earnings Blackout Gate'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'What Does It Do?',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Automatically blocks new BUY entries on symbols with an upcoming corporate earnings announcement inside your configured blackout window (1, 3, 5, or 7 days).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              _buildRegimeExplanationRow(
                context,
                icon: Icons.shield_outlined,
                color: Colors.amber,
                title: 'Gap & IV Crush Protection',
                description:
                    'Prevents automated directional entries right before earnings where overnight price gaps and post-announcement implied volatility crush can bypass stop-loss levels.',
              ),
              const SizedBox(height: 10),
              _buildRegimeExplanationRow(
                context,
                icon: Icons.schedule,
                color: colorScheme.primary,
                title: 'Session-Aware Evaluation',
                description:
                    'Uses corporate earnings dates and session timing (Before Open / After Close) on both client auto-trading and backend proposal checks, surfacing an Earnings Blackout Active badge on signals and approvals.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  void _showPreEarningsIvHarvesterHelpDialog(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(Icons.auto_graph, color: colorScheme.primary, size: 28),
        title: const Text('Pre-Earnings IV Expansion Harvester'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'How the Strategy Works',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'An opt-in volatility strategy that targets pre-earnings implied volatility (IV) expansion rather than directional post-earnings price moves.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              _buildRegimeExplanationRow(
                context,
                icon: Icons.login,
                color: Colors.green,
                title: 'Entry Window (10–14 Days Prior)',
                description:
                    'Enters long calendar spreads or straddles 10 to 14 days before the scheduled earnings date as option demand and IV typically begin rising.',
              ),
              const SizedBox(height: 10),
              _buildRegimeExplanationRow(
                context,
                icon: Icons.logout,
                color: Colors.orange,
                title: 'Mandatory Exit (24 Hours Prior)',
                description:
                    'Automatically exits 24 hours before the earnings announcement so positions capture pre-earnings IV expansion while avoiding binary earnings-day gap and IV crush risk.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Widget _buildExitStrategies(
      BuildContext context, AgenticTradingProvider agenticTradingProvider) {
    return _buildSection(
      context: context,
      title: 'Exit Strategies',
      icon: Icons.logout, // exit_to_app,
      subtitle: Text(
        'Stop-loss, take-profit, trailing, GEX & scale-outs',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        ExitStrategiesWidget(
          takeProfitController: _takeProfitPercentController,
          stopLossController: _stopLossPercentController,
          trailingStopController: _trailingStopPercentController,
          timeBasedExitController: _timeBasedExitMinutesController,
          marketCloseExitController: _marketCloseExitMinutesController,
          rsiExitThresholdController: _rsiExitThresholdController,
          signalStrengthExitThresholdController:
              _signalStrengthExitThresholdController,
          gexExitThresholdController: _gexExitThresholdController,
          trailingStopEnabled:
              agenticTradingProvider.config.strategyConfig.trailingStopEnabled,
          timeBasedExitEnabled:
              agenticTradingProvider.config.strategyConfig.timeBasedExitEnabled,
          marketCloseExitEnabled: agenticTradingProvider
              .config.strategyConfig.marketCloseExitEnabled,
          partialExitsEnabled:
              agenticTradingProvider.config.strategyConfig.enablePartialExits,
          rsiExitEnabled:
              agenticTradingProvider.config.strategyConfig.rsiExitEnabled,
          signalStrengthExitEnabled: agenticTradingProvider
              .config.strategyConfig.signalStrengthExitEnabled,
          gexExitEnabled:
              agenticTradingProvider.config.strategyConfig.gexExitEnabled,
          exitStages: agenticTradingProvider.config.strategyConfig.exitStages,
          onTrailingStopChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(trailingStopEnabled: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onTimeBasedExitChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(timeBasedExitEnabled: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onMarketCloseExitChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(marketCloseExitEnabled: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onPartialExitsChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(enablePartialExits: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onRsiExitChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(rsiExitEnabled: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onSignalStrengthExitChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(signalStrengthExitEnabled: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onGexExitChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(gexExitEnabled: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onExitStagesChanged: (stages) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(exitStages: stages)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          enableGexStructuralStops: agenticTradingProvider
              .config.strategyConfig.enableGexStructuralStops,
          enableTrailingPeakStop: agenticTradingProvider
              .config.strategyConfig.enableTrailingPeakStop,
          trailingPeakStopPercentController: _trailingPeakStopPercentController,
          enableTimeThetaStop:
              agenticTradingProvider.config.strategyConfig.enableTimeThetaStop,
          minDteStopDaysController: _minDteStopDaysController,
          stalledSessionsStopLimitController:
              _stalledSessionsStopLimitController,
          enableMacroRegimeStop: agenticTradingProvider
              .config.strategyConfig.enableMacroRegimeStop,
          enableCatastrophicStop: agenticTradingProvider
              .config.strategyConfig.enableCatastrophicStop,
          catastrophicStopPercentController: _catastrophicStopPercentController,
          onGexStructuralStopsChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(enableGexStructuralStops: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onTrailingPeakStopChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(enableTrailingPeakStop: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onTimeThetaStopChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(enableTimeThetaStop: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onMacroRegimeStopChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(enableMacroRegimeStop: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onCatastrophicStopChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(enableCatastrophicStop: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          dynamicAtrStopsEnabled: agenticTradingProvider
              .config.strategyConfig.dynamicAtrStopsEnabled,
          atrStopMultiplierController: _atrStopMultiplierController,
          atrProfitMultiplierController: _atrProfitMultiplierController,
          atrRatchetEnabled:
              agenticTradingProvider.config.strategyConfig.atrRatchetEnabled,
          onDynamicAtrStopsChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(dynamicAtrStopsEnabled: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onAtrRatchetChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(atrRatchetEnabled: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onSettingsChanged: _saveSettings,
        ),
      ],
    );
  }

  Widget _buildEntryStrategies(
      BuildContext context, AgenticTradingProvider agenticTradingProvider,
      {bool initiallyExpanded = false, Key? key}) {
    return _buildSection(
      key: key,
      context: context,
      title: 'Entry Strategies',
      icon: Icons.show_chart,
      subtitle: Text(
        'Indicators, consensus threshold & custom formulas',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      initiallyExpanded: initiallyExpanded,
      children: [
        EntryStrategiesWidget(
          requireAllIndicatorsGreen: agenticTradingProvider
              .config.strategyConfig.requireAllIndicatorsGreen,
          onRequireStrictEntryChanged: (value) {
            if (value) {
              _minSignalStrengthController.text = '100';
            }
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(requireAllIndicatorsGreen: value)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          minSignalStrengthController: _minSignalStrengthController,
          enabledIndicators:
              agenticTradingProvider.config.strategyConfig.enabledIndicators,
          indicatorReasons:
              agenticTradingProvider.config.strategyConfig.indicatorReasons,
          onToggleIndicator: (key, value) {
            final currentIndicators = Map<String, bool>.from(
                agenticTradingProvider.config.strategyConfig.enabledIndicators);
            currentIndicators[key] = value;
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(enabledIndicators: currentIndicators)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onToggleAllIndicators: () {
            final currentIndicators = Map<String, bool>.from(
                agenticTradingProvider.config.strategyConfig.enabledIndicators);
            final allEnabled = currentIndicators.values.every((e) => e);
            for (var key in currentIndicators.keys) {
              currentIndicators[key] = !allEnabled;
            }
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(enabledIndicators: currentIndicators)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          rocPeriodController: _rocPeriodController,
          rsiPeriodController: _rsiPeriodController,
          smaFastController: _smaFastController,
          smaSlowController: _smaSlowController,
          marketIndexController: _marketIndexController,
          customIndicators:
              agenticTradingProvider.config.strategyConfig.customIndicators,
          onAddCustomIndicator: _addCustomIndicator,
          onEditCustomIndicator: _editCustomIndicator,
          onRemoveCustomIndicator: _removeCustomIndicator,
        ),
        const SizedBox(height: 16),
        RegimeGateTogglesSection(
          enableGexGammaFlipGate: agenticTradingProvider
              .config.strategyConfig.enableGexGammaFlipGate,
          enableSmartMoneyGate:
              agenticTradingProvider.config.strategyConfig.enableSmartMoneyGate,
          enableEarningsBlackoutGate: agenticTradingProvider
              .config.strategyConfig.enableEarningsBlackoutGate,
          onGexGammaFlipChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(enableGexGammaFlipGate: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onSmartMoneyChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(enableSmartMoneyGate: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          onEarningsBlackoutChanged: (val) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config.copyWith(
                    strategyConfig: agenticTradingProvider.config.strategyConfig
                        .copyWith(enableEarningsBlackoutGate: val)));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
        ),
      ],
    );
  }

  Widget _buildOptionsAutoTrading(
      BuildContext context, AgenticTradingProvider agenticTradingProvider) {
    final config = agenticTradingProvider.config;
    final activeStrategies = <String>[
      if (config.directionalOptionsEnabled) 'Directional',
      if (config.coveredCallHarvestingEnabled) 'CC',
      if (config.cashSecuredPutHarvestingEnabled) 'CSP',
      if (config.preEarningsIvHarvesterEnabled) 'IV Harvest',
    ];
    final subtitle = config.singleLegOptionsAutoEnabled
        ? (activeStrategies.isNotEmpty
            ? activeStrategies.join(' · ')
            : 'Enabled — select a strategy below')
        : 'Disabled — enable Options above to configure';

    return _buildSection(
      context: context,
      title: 'Options Auto-Trading',
      subtitle: Text(subtitle),
      icon: Icons.candlestick_chart,
      initiallyExpanded: config.singleLegOptionsAutoEnabled,
      children: [
        Builder(
          builder: (context) {
            bool showBalances = true;
            try {
              showBalances = context.watch<AccountStore>().showBalances;
            } on ProviderNotFoundException {
              showBalances = true;
            }
            return SingleLegOptionsSettingsCard(
              config: config,
              showBalances: showBalances,
              onCoveredCallHelp: () => _showCoveredCallHelpDialog(context),
              onCashSecuredPutHelp: () =>
                  _showCashSecuredPutHelpDialog(context),
              onPreEarningsHelp: () =>
                  _showPreEarningsIvHarvesterHelpDialog(context),
              onYieldRollHelp: () => _showYieldRollHelpDialog(context),
              onChanged: (updated) {
                final newConfig = _createFullConfigFromSettings(
                  agenticTradingProvider,
                  baseConfig: updated,
                );
                agenticTradingProvider.updateConfig(
                  newConfig,
                  widget.userDocRef,
                );
              },
            );
          },
        ),
      ],
    );
  }

  void _showCoveredCallHelpDialog(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.auto_graph, color: colorScheme.primary, size: 28),
        title: const Text('Systematic Covered Call Harvesting'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildRegimeExplanationRow(
                ctx,
                icon: Icons.inventory_2_outlined,
                color: Colors.green,
                title: '100-Share Backing & Naked Call Block',
                description:
                    'Requires ≥100 uncovered shares per contract after subtracting shares already backing existing short calls.',
              ),
              const SizedBox(height: 10),
              _buildRegimeExplanationRow(
                ctx,
                icon: Icons.trending_up,
                color: Colors.orange,
                title: 'Overbought Trigger & Strike Selection',
                description:
                    'Scans OTM calls (Δ 0.20–0.30, 21–45 DTE, ≥min annualized yield) when RSI > 70 or price tests the upper Bollinger Band.',
              ),
              const SizedBox(height: 10),
              _buildRegimeExplanationRow(
                ctx,
                icon: Icons.event_available,
                color: Colors.red,
                title: 'Ex-Dividend Early Assignment Guard',
                description:
                    'Flags short calls when an ex-dividend date falls before expiration and remaining extrinsic value is ≤ 1.25× the dividend.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  void _showCashSecuredPutHelpDialog(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.shield_outlined, color: colorScheme.primary, size: 28),
        title: const Text('Cash-Secured Put (CSP) Harvesting'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildRegimeExplanationRow(
                ctx,
                icon: Icons.account_balance_wallet_outlined,
                color: Colors.green,
                title: '100% Cash Collateral Requirement',
                description:
                    'Uninvested cash must fully cover strike × 100 × contracts; margin-leveraged naked puts are blocked.',
              ),
              const SizedBox(height: 10),
              _buildRegimeExplanationRow(
                ctx,
                icon: Icons.support_outlined,
                color: Colors.blue,
                title: 'Support & Pivot Anchoring',
                description:
                    'Targets Δ 0.20–0.30 OTM puts (21–45 DTE) at or below key support/pivot levels on qualified BUY setups.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  void _showYieldRollHelpDialog(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: Icon(Icons.sync_alt, color: colorScheme.primary, size: 28),
        title: const Text('Defensive Short-Leg Roll Triggers'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildRegimeExplanationRow(
                ctx,
                icon: Icons.warning_amber_rounded,
                color: Colors.orange,
                title: 'Roll Thresholds (|Δ| ≥ 0.50 or DTE ≤ 7)',
                description:
                    'Evaluates active short calls and CSPs with the Options Defense Playbook and surfaces roll alerts in Auto-Trade Performance.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Widget _buildNotificationSettings(
      BuildContext context, AgenticTradingProvider agenticTradingProvider) {
    return _buildSection(
      context: context,
      title: 'Notifications',
      icon: Icons.notifications,
      subtitle: Text(
        'Alerts for entries, exits, stops & daily summary',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        _buildSwitchListTile(
          'notifyOnBuy',
          'Notify on Buy Orders',
          'Get notified when auto-trade executes a buy',
          agenticTradingProvider,
          value: agenticTradingProvider.config.notifyOnBuy,
          onChanged: (value) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig:
                    agenticTradingProvider.config.copyWith(notifyOnBuy: value));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
        ),
        _buildSwitchListTile(
          'notifyOnTakeProfit',
          'Notify on Take Profit',
          'Get notified when take profit target is hit',
          agenticTradingProvider,
          value: agenticTradingProvider.config.notifyOnTakeProfit,
          onChanged: (value) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config
                    .copyWith(notifyOnTakeProfit: value));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
        ),
        _buildSwitchListTile(
          'notifyOnStopLoss',
          'Notify on Stop Loss',
          'Get notified when stop loss is triggered',
          agenticTradingProvider,
          value: agenticTradingProvider.config.notifyOnStopLoss,
          onChanged: (value) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config
                    .copyWith(notifyOnStopLoss: value));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
        ),
        _buildSwitchListTile(
          'notifyOnEmergencyStop',
          'Notify on Emergency Stop',
          'Get notified when emergency stop is activated',
          agenticTradingProvider,
          value: agenticTradingProvider.config.notifyOnEmergencyStop,
          onChanged: (value) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config
                    .copyWith(notifyOnEmergencyStop: value));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
        ),
        _buildSwitchListTile(
          'notifyOnMissedExit',
          'Notify on Missed Market-Close Exit',
          'Get notified when an exit was not confirmed before the market closed',
          agenticTradingProvider,
          value: agenticTradingProvider.config.notifyOnMissedExit,
          onChanged: (value) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config
                    .copyWith(notifyOnMissedExit: value));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
        ),
        _buildSwitchListTile(
          'notifyDailySummary',
          'Daily Summary',
          'Receive end-of-day trading summary',
          agenticTradingProvider,
          defaultValue: false,
          value: agenticTradingProvider.config.notifyDailySummary,
          onChanged: (value) {
            final newConfig = _createFullConfigFromSettings(
                agenticTradingProvider,
                baseConfig: agenticTradingProvider.config
                    .copyWith(notifyDailySummary: value));
            agenticTradingProvider.updateConfig(newConfig, widget.userDocRef);
          },
          extraContent: Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 8.0),
              child: ElevatedButton.icon(
                onPressed: () {
                  agenticTradingProvider.sendDailySummary(widget.userDocRef);
                },
                icon: const Icon(Icons.summarize, size: 18),
                label: const Text('Send Daily Summary Now'),
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                      Theme.of(context).colorScheme.primaryContainer,
                  foregroundColor:
                      Theme.of(context).colorScheme.onPrimaryContainer,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            color: Theme.of(context)
                .colorScheme
                .surfaceContainerHighest
                .withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color:
                  Theme.of(context).colorScheme.outline.withValues(alpha: 0.1),
            ),
          ),
          child: Material(
            color: Colors.transparent,
            child: ListTile(
              title: const Text('Trade Signal Alerts',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
              subtitle: const Text('Configure push notifications for signals',
                  style: TextStyle(fontSize: 13)),
              leading: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Theme.of(context)
                      .colorScheme
                      .primary
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(Icons.notifications_active,
                    color: Theme.of(context).colorScheme.primary, size: 20),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => TradeSignalNotificationSettingsWidget(
                      user: widget.user,
                      userDocRef: widget.userDocRef,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildBacktesting(
      BuildContext context, AgenticTradingProvider agenticTradingProvider) {
    final colorScheme = Theme.of(context).colorScheme;
    return _buildSection(
      context: context,
      title: 'Backtesting',
      icon: Icons.history_edu_rounded,
      subtitle: Text(
        'Test strategy parameters on historical data',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        Text(
          'Test your current configuration against historical data to verify strategy performance.',
          style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed: () {
              // Create config from current settings
              final config =
                  _createFullConfigFromSettings(agenticTradingProvider);
              final brokerageUserStore =
                  Provider.of<BrokerageUserStore>(context, listen: false);
              final brokerageUser = brokerageUserStore.items.isNotEmpty
                  ? brokerageUserStore
                      .items[brokerageUserStore.currentUserIndex]
                  : null;

              if (brokerageUser == null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Please log in for signal search.')),
                );
                return;
              }

              final initialIndicators = config
                  .strategyConfig.enabledIndicators.entries
                  .where((e) => e.value)
                  .fold<Map<String, String>>({}, (prev, element) {
                prev[element.key] = "BUY";
                return prev;
              });

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => TradeSignalsPage(
                    user: widget.user,
                    userDocRef: widget.userDocRef,
                    brokerageUser: brokerageUser,
                    service: widget.service,
                    analytics: MyApp.analytics,
                    observer: MyApp.observer,
                    generativeService: GenerativeService(),
                    initialIndicators: initialIndicators,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.search, size: 20),
            label: const Text('Search Matching Signals'),
            style: OutlinedButton.styleFrom(
              foregroundColor: colorScheme.primary,
              side: BorderSide(color: colorScheme.primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton.icon(
            onPressed: () {
              // Create config from current settings
              final config =
                  _createFullConfigFromSettings(agenticTradingProvider);
              final brokerageUserStore =
                  Provider.of<BrokerageUserStore>(context, listen: false);
              final brokerageUser = brokerageUserStore.items.isNotEmpty
                  ? brokerageUserStore
                      .items[brokerageUserStore.currentUserIndex]
                  : null;

              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => BacktestingWidget(
                    user: widget.user,
                    userDocRef: widget.userDocRef,
                    brokerageUser: brokerageUser,
                    service: widget.service,
                    prefilledConfig: config,
                  ),
                ),
              );
            },
            icon: const Icon(Icons.play_arrow_rounded, size: 20),
            label: const Text('Run Backtest with Current Settings'),
            style: ElevatedButton.styleFrom(
              backgroundColor: colorScheme.primary,
              foregroundColor: colorScheme.onPrimary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSection({
    Key? key,
    required BuildContext context,
    required String title,
    required IconData icon,
    required List<Widget> children,
    bool initiallyExpanded = false,
    Widget? subtitle,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      key: key,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.outline.withValues(alpha: 0.1),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      color: colorScheme.surface,
      child: Theme(
        data: Theme.of(context).copyWith(
          dividerColor: Colors.transparent,
          splashColor:
              colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        ),
        child: ExpansionTile(
          initiallyExpanded: initiallyExpanded,
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          backgroundColor: colorScheme.surfaceContainer.withValues(alpha: 0.2),
          collapsedBackgroundColor:
              colorScheme.surfaceContainerHighest.withValues(alpha: 0.1),
          shape: const Border.fromBorderSide(BorderSide.none),
          collapsedShape: const Border.fromBorderSide(BorderSide.none),
          leading: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 20, color: colorScheme.primary),
          ),
          title: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: colorScheme.onSurface,
            ),
          ),
          subtitle: subtitle,
          childrenPadding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          children: children,
        ),
      ),
    );
  }

  Widget _buildModeDetailItem(IconData icon, String title, String description) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon,
              size: 14, color: colorScheme.primary.withValues(alpha: 0.7)),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onSurfaceVariant,
                  fontFamily: Theme.of(context).textTheme.bodySmall?.fontFamily,
                ),
                children: [
                  TextSpan(
                    text: '$title: ',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: description),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
