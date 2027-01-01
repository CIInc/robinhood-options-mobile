import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/futures_auto_trading_provider.dart';
import 'package:robinhood_options_mobile/model/futures_strategies.dart';
import 'package:robinhood_options_mobile/model/futures_strategy_config.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/agentic_trading_run_journal.dart';
import 'package:robinhood_options_mobile/services/auto_trade_gate_audit_service.dart';
import 'package:robinhood_options_mobile/services/demo_service.dart';
import 'package:robinhood_options_mobile/services/futures_entry_guard.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/strategy_drift_monitor_service.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/widgets/backtesting_widget.dart';
import 'package:robinhood_options_mobile/widgets/factor_collinearity_heatmap_widget.dart';
import 'package:robinhood_options_mobile/widgets/futures_approvals_widget.dart';
import 'package:robinhood_options_mobile/widgets/futures_proposal_detail_widget.dart';
import 'package:robinhood_options_mobile/widgets/futures_signals_widget.dart';
import 'package:robinhood_options_mobile/widgets/futures_trading_performance_widget.dart';
import 'package:robinhood_options_mobile/widgets/shared/futures_parity_settings_section.dart';
import 'package:robinhood_options_mobile/widgets/shared/futures_risk_comfort_card.dart';
import 'package:robinhood_options_mobile/widgets/shared/entry_strategies_widget.dart';

class FuturesTradingSettingsWidget extends StatefulWidget {
  final User user;
  final DocumentReference<User> userDocRef;
  final IBrokerageService? service;
  final String? initialSection;

  const FuturesTradingSettingsWidget({
    super.key,
    required this.user,
    required this.userDocRef,
    this.service,
    this.initialSection,
  });

  @override
  State<FuturesTradingSettingsWidget> createState() =>
      _FuturesTradingSettingsWidgetState();
}

class _FuturesTradingSettingsWidgetState
    extends State<FuturesTradingSettingsWidget> {
  final _formKey = GlobalKey<FormState>();
  final GlobalKey _instrumentsKey = GlobalKey();
  final GlobalKey _signalsKey = GlobalKey();
  final GlobalKey _minStrengthFieldKey = GlobalKey();
  final GlobalKey _executionKey = GlobalKey();
  final GlobalKey _riskKey = GlobalKey();
  final GlobalKey _cooldownFieldKey = GlobalKey();
  final GlobalKey _macroRiskOffFieldKey = GlobalKey();
  final GlobalKey _macroBlackoutFieldKey = GlobalKey();
  final GlobalKey _sessionKey = GlobalKey();
  GlobalKey? _autoExpandTargetKey;
  int _autoExpandNonce = 0;
  final TextEditingController _contractsController = TextEditingController();
  final TextEditingController _maxContractsController = TextEditingController();
  final TextEditingController _maxNotionalController = TextEditingController();
  final TextEditingController _maxDailyLossController = TextEditingController();
  final TextEditingController _tradeQuantityController =
      TextEditingController();
  final TextEditingController _checkIntervalController =
      TextEditingController();
  final TextEditingController _cooldownController = TextEditingController();
  final TextEditingController _windowStartController = TextEditingController();
  final TextEditingController _windowEndController = TextEditingController();
  final TextEditingController _minSignalStrengthController =
      TextEditingController();
  final TextEditingController _stopLossController = TextEditingController();
  final TextEditingController _takeProfitController = TextEditingController();
  final TextEditingController _trailingStopAtrController =
      TextEditingController();
  final TextEditingController _autoExitBufferController =
      TextEditingController();
  final TextEditingController _rsiPeriodController = TextEditingController();
  final TextEditingController _rocPeriodController = TextEditingController();
  final TextEditingController _smaFastController = TextEditingController();
  final TextEditingController _smaSlowController = TextEditingController();
  final TextEditingController _marketIndexController = TextEditingController();
  final CarouselController _templateScrollController = CarouselController();

  bool _paperTradingMode = false;
  bool _requireApproval = true;
  bool _autoTradeEnabled = false;
  bool _enforceWindow = false;
  bool _allowOvernight = true;
  bool _allowWeekend = false;
  bool _trailingStopEnabled = false;
  bool _autoExitEnabled = false;
  bool _allowContractRollover = false;
  bool _skipRiskGuard = false;
  bool _multiIntervalAnalysis = false;
  bool _requireAllIndicatorsGreen = false;
  MacroRiskOffPolicy _macroRiskOffPolicy = MacroRiskOffPolicy.reduceSize;
  double _riskOffSizeReduction = 0.5;
  bool _macroEventBlackoutEnabled = true;
  int _macroPreEventMinutes = 60;
  int _macroPostEventMinutes = 30;
  bool _dynamicAtrStopsEnabled = false;
  double _atrStopMultiplier = 1.5;
  double _atrProfitMultiplier = 3.0;
  bool _enablePartialExits = false;
  List<ExitStage> _exitStages = const [];
  PaperQuoteSource _paperQuoteSource = PaperQuoteSource.selectedBrokerage;
  String? _liveAccountPin;
  bool _autoDemoteToPaperOnDrift = true;
  AgenticTradingUiMode _uiMode = AgenticTradingUiMode.simplified;
  TradingMode _tradingMode = TradingMode.systematic;
  FuturesActivityFilter _activityFilter = FuturesActivityFilter.all;
  bool _notifyOnBuy = true;
  bool _notifyOnTakeProfit = true;
  bool _notifyOnStopLoss = true;
  bool _notifyDailySummary = false;
  List<FuturesStrategyTemplate> _customTemplates = [];
  String _windowStart = '09:30';
  String _windowEnd = '11:30';
  String _interval = '1h';
  String? _selectedTemplateId;

  Map<String, bool> _enabledIndicators = {};
  Map<String, String> _indicatorReasons = {};

  static const List<String> _commonFutures = [
    // Micro Index & Metals / Energy
    'MES',
    'MNQ',
    'MYM',
    'M2K',
    'MCL',
    'MNG',
    'MGC',
    '1OZ',
    'SIL',
    'SIC',
    'MHG',
    // Micro FX & Crypto
    'M6E',
    'M6B',
    'M6A',
    'M6J',
    'MBT',
    'MET',
    // Standard Contracts
    'ES',
    'NQ',
    'YM',
    'RTY',
    'CL',
    'NG',
    'GC',
    'SI',
    'HG',
    'ZB',
    'ZN',
    'ZF',
    'ZC',
    'ZW',
    'ZS',
    '6E',
    '6B',
    '6A',
    '6J',
    'BTC',
    'ETH'
  ];

  @override
  void initState() {
    super.initState();

    if (widget.initialSection == 'instruments') {
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await Future.delayed(const Duration(milliseconds: 300));
        if (_instrumentsKey.currentContext != null) {
          Scrollable.ensureVisible(
            _instrumentsKey.currentContext!,
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
          );
        }
      });
    }

    final provider =
        Provider.of<FuturesAutoTradingProvider>(context, listen: false);
    final config = provider.hasLoadedConfig
        ? provider.config
        : (widget.user.futuresTradingConfig ?? provider.config);
    if (!provider.hasLoadedConfig && widget.user.futuresTradingConfig != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        provider.loadConfigFromUser(widget.user.futuresTradingConfig);
      });
    }

    _selectedTemplateId = config.strategyTemplateId;
    _contractsController.text = config.strategyConfig.contractIds.join(',');
    _maxContractsController.text =
        config.strategyConfig.maxContracts.toString();
    _maxNotionalController.text =
        config.strategyConfig.maxNotional.toStringAsFixed(0);
    _maxDailyLossController.text =
        config.strategyConfig.maxDailyLoss.toStringAsFixed(0);
    _tradeQuantityController.text =
        config.strategyConfig.tradeQuantity.toString();
    _checkIntervalController.text = config.checkIntervalMinutes.toString();
    _cooldownController.text = config.autoTradeCooldownMinutes.toString();
    _minSignalStrengthController.text =
        config.strategyConfig.minSignalStrength.toStringAsFixed(0);
    _paperTradingMode = config.paperTradingMode;
    _requireApproval = config.requireApproval;
    _autoTradeEnabled = config.autoTradeEnabled;
    _enforceWindow = config.strategyConfig.sessionRules.enforceTradingWindow;
    _allowOvernight = config.strategyConfig.sessionRules.allowOvernight;
    _allowWeekend = config.strategyConfig.sessionRules.allowWeekend;
    _windowStart =
        config.strategyConfig.sessionRules.tradingWindowStart ?? '09:30';
    _windowEnd = config.strategyConfig.sessionRules.tradingWindowEnd ?? '11:30';
    _windowStartController.text = _windowStart;
    _windowEndController.text = _windowEnd;

    _interval = config.strategyConfig.interval;
    _rsiPeriodController.text = config.strategyConfig.rsiPeriod.toString();
    _rocPeriodController.text = config.strategyConfig.rocPeriod.toString();
    _smaFastController.text = config.strategyConfig.smaPeriodFast.toString();
    _smaSlowController.text = config.strategyConfig.smaPeriodSlow.toString();
    _marketIndexController.text = config.strategyConfig.marketIndexSymbol;
    _enabledIndicators = Map.from(config.strategyConfig.enabledIndicators);
    _indicatorReasons = Map.from(config.strategyConfig.indicatorReasons);

    _stopLossController.text = config.strategyConfig.stopLossPct.toString();
    _takeProfitController.text = config.strategyConfig.takeProfitPct.toString();
    _trailingStopAtrController.text =
        config.strategyConfig.trailingStopAtrMultiplier.toString();
    _autoExitBufferController.text =
        config.strategyConfig.autoExitBufferMinutes.toString();
    _trailingStopEnabled = config.strategyConfig.trailingStopEnabled;
    _autoExitEnabled = config.strategyConfig.autoExitEnabled;
    _allowContractRollover = config.strategyConfig.allowContractRollover;
    _skipRiskGuard = config.strategyConfig.skipRiskGuard;
    _multiIntervalAnalysis = config.strategyConfig.multiIntervalAnalysis;
    _requireAllIndicatorsGreen =
        config.strategyConfig.requireAllIndicatorsGreen;
    _macroRiskOffPolicy = config.strategyConfig.macroRiskOffPolicy;
    _riskOffSizeReduction = config.strategyConfig.riskOffSizeReduction;
    _macroEventBlackoutEnabled =
        config.strategyConfig.macroEventBlackoutEnabled;
    _macroPreEventMinutes = config.strategyConfig.macroPreEventMinutes;
    _macroPostEventMinutes = config.strategyConfig.macroPostEventMinutes;
    _dynamicAtrStopsEnabled = config.strategyConfig.dynamicAtrStopsEnabled;
    _atrStopMultiplier = config.strategyConfig.atrStopMultiplier;
    _atrProfitMultiplier = config.strategyConfig.atrProfitMultiplier;
    _enablePartialExits = config.strategyConfig.enablePartialExits;
    _exitStages = List<ExitStage>.from(config.strategyConfig.exitStages);
    _paperQuoteSource = config.paperQuoteSource;
    _liveAccountPin = config.liveAccountPin;
    _autoDemoteToPaperOnDrift = config.autoDemoteToPaperOnDrift;
    _uiMode = config.uiMode;
    _tradingMode = config.tradingMode;
    _notifyOnBuy = config.notifyOnBuy;
    _notifyOnTakeProfit = config.notifyOnTakeProfit;
    _notifyOnStopLoss = config.notifyOnStopLoss;
    _notifyDailySummary = config.notifyDailySummary;

    // Add listeners for auto-save and dirty-state refresh
    _contractsController.addListener(_refreshDirtyState);
    _maxContractsController.addListener(_refreshDirtyState);
    _maxNotionalController.addListener(_refreshDirtyState);
    _maxDailyLossController.addListener(_refreshDirtyState);
    _tradeQuantityController.addListener(_refreshDirtyState);
    _checkIntervalController.addListener(_refreshDirtyState);
    _cooldownController.addListener(_refreshDirtyState);
    _windowStartController.addListener(_refreshDirtyState);
    _windowEndController.addListener(_refreshDirtyState);
    _minSignalStrengthController.addListener(_refreshDirtyState);
    _stopLossController.addListener(_refreshDirtyState);
    _takeProfitController.addListener(_refreshDirtyState);
    _trailingStopAtrController.addListener(_refreshDirtyState);
    _autoExitBufferController.addListener(_refreshDirtyState);
    _rsiPeriodController.addListener(_refreshDirtyState);
    _rocPeriodController.addListener(_refreshDirtyState);
    _smaFastController.addListener(_refreshDirtyState);
    _smaSlowController.addListener(_refreshDirtyState);
    _marketIndexController.addListener(_refreshDirtyState);
    _loadCustomTemplates();
  }

  Future<void> _loadCustomTemplates() async {
    try {
      final snap = await widget.userDocRef
          .collection('futures_strategy_templates')
          .get();
      if (!mounted) return;
      final loaded = <FuturesStrategyTemplate>[];
      for (final doc in snap.docs) {
        final data = doc.data();
        final name = data['name']?.toString();
        final rawConfig = data['config'];
        if (name == null || name.isEmpty || rawConfig is! Map) continue;
        final parsed = FuturesTradingConfig.fromJson(
          Map<String, dynamic>.from(rawConfig),
        );
        final createdRaw = data['createdAt']?.toString();
        loaded.add(
          FuturesStrategyTemplate(
            id: 'custom_${doc.id}',
            name: name,
            description: 'Custom saved futures strategy preset.',
            config: parsed.strategyConfig,
            createdAt: DateTime.tryParse(createdRaw ?? '') ?? DateTime.now(),
          ),
        );
      }
      setState(() => _customTemplates = loaded);
    } catch (_) {
      // Ignore offline/permission errors when loading optional custom presets.
    }
  }

  @override
  void dispose() {
    _contractsController.dispose();
    _maxContractsController.dispose();
    _maxNotionalController.dispose();
    _maxDailyLossController.dispose();
    _tradeQuantityController.dispose();
    _checkIntervalController.dispose();
    _cooldownController.dispose();
    _windowStartController.dispose();
    _windowEndController.dispose();
    _minSignalStrengthController.dispose();
    _stopLossController.dispose();
    _takeProfitController.dispose();
    _trailingStopAtrController.dispose();
    _autoExitBufferController.dispose();
    _rsiPeriodController.dispose();
    _rocPeriodController.dispose();
    _smaFastController.dispose();
    _smaSlowController.dispose();
    _marketIndexController.dispose();
    _templateScrollController.dispose();
    _contractsController.removeListener(_refreshDirtyState);
    _maxContractsController.removeListener(_refreshDirtyState);
    _maxNotionalController.removeListener(_refreshDirtyState);
    _maxDailyLossController.removeListener(_refreshDirtyState);
    _tradeQuantityController.removeListener(_refreshDirtyState);
    _checkIntervalController.removeListener(_refreshDirtyState);
    _cooldownController.removeListener(_refreshDirtyState);
    _windowStartController.removeListener(_refreshDirtyState);
    _windowEndController.removeListener(_refreshDirtyState);
    _minSignalStrengthController.removeListener(_refreshDirtyState);
    _stopLossController.removeListener(_refreshDirtyState);
    _takeProfitController.removeListener(_refreshDirtyState);
    _trailingStopAtrController.removeListener(_refreshDirtyState);
    _autoExitBufferController.removeListener(_refreshDirtyState);
    _rsiPeriodController.removeListener(_refreshDirtyState);
    _rocPeriodController.removeListener(_refreshDirtyState);
    _smaFastController.removeListener(_refreshDirtyState);
    _smaSlowController.removeListener(_refreshDirtyState);
    _marketIndexController.removeListener(_refreshDirtyState);

    super.dispose();
  }

  void _refreshDirtyState() {
    if (!mounted) return;
    setState(() {});
  }

  Widget _buildNumberField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? helperText,
    String? hint,
    TextInputType keyboardType =
        const TextInputType.numberWithOptions(decimal: true),
    String? suffixText,
    double? min,
    double? max,
    bool skipValidation = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return TextFormField(
      controller: controller,
      keyboardType: keyboardType,
      style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helperText,
        helperMaxLines: 2,
        prefixIcon: Icon(icon, size: 20),
        suffixText: suffixText,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:
              BorderSide(color: colorScheme.outline.withValues(alpha: 0.3)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.primary, width: 2),
        ),
        filled: true,
        fillColor: colorScheme.surfaceContainerHighest.withValues(alpha: 0.2),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      ),
      validator: (value) {
        if (value == null || value.isEmpty) return 'Required';
        if (skipValidation) return null;
        if (keyboardType.decimal == true) {
          final n = double.tryParse(value);
          if (n == null) return 'Invalid number';
          if (min != null && n < min) return 'Min $min';
          if (max != null && n > max) return 'Max $max';
        }
        return null;
      },
      onChanged: (_) => _refreshDirtyState(),
    );
  }

  Widget _buildSwitchListTile(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged, {
    IconData? icon,
    Widget? extraContent,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: value
              ? colorScheme.primary.withValues(alpha: 0.5)
              : colorScheme.outline.withValues(alpha: 0.1),
        ),
      ),
      color: value
          ? colorScheme.primaryContainer.withValues(alpha: 0.05)
          : colorScheme.surfaceContainerLow.withValues(alpha: 0.5),
      child: Column(
        children: [
          SwitchListTile(
            value: value,
            onChanged: onChanged,
            title: Text(title,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold)),
            subtitle: Text(subtitle,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: colorScheme.onSurfaceVariant)),
            secondary: icon != null
                ? Icon(icon,
                    color: value ? colorScheme.primary : colorScheme.outline)
                : null,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          ),
          if (value && extraContent != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: extraContent,
            ),
        ],
      ),
    );
  }

  void _applyTemplate(FuturesStrategyTemplate template) {
    final config = template.config;
    final hasExistingContracts = _contractsController.text.trim().isNotEmpty;
    setState(() {
      _selectedTemplateId = template.id;
      if (!hasExistingContracts) {
        _contractsController.text = config.contractIds.join(',');
      }
      _tradeQuantityController.text = config.tradeQuantity.toString();
      _maxContractsController.text = config.maxContracts.toString();
      _maxNotionalController.text = config.maxNotional.toStringAsFixed(0);
      _maxDailyLossController.text = config.maxDailyLoss.toStringAsFixed(0);
      _minSignalStrengthController.text =
          config.minSignalStrength.toStringAsFixed(0);
      _enforceWindow = config.sessionRules.enforceTradingWindow;
      _allowOvernight = config.sessionRules.allowOvernight;
      _allowWeekend = config.sessionRules.allowWeekend;
      _windowStart = config.sessionRules.tradingWindowStart ?? _windowStart;
      _windowEnd = config.sessionRules.tradingWindowEnd ?? _windowEnd;
      _windowStartController.text = _windowStart;
      _windowEndController.text = _windowEnd;

      _interval = config.interval;
      _rsiPeriodController.text = config.rsiPeriod.toString();
      _rocPeriodController.text = config.rocPeriod.toString();
      _smaFastController.text = config.smaPeriodFast.toString();
      _smaSlowController.text = config.smaPeriodSlow.toString();
      _marketIndexController.text = config.marketIndexSymbol;
      _enabledIndicators = Map.from(config.enabledIndicators);
      _indicatorReasons = Map.from(config.indicatorReasons);

      _stopLossController.text = config.stopLossPct.toString();
      _takeProfitController.text = config.takeProfitPct.toString();
      _trailingStopAtrController.text =
          config.trailingStopAtrMultiplier.toString();
      _autoExitBufferController.text = config.autoExitBufferMinutes.toString();
      _trailingStopEnabled = config.trailingStopEnabled;
      _autoExitEnabled = config.autoExitEnabled;
      _allowContractRollover = config.allowContractRollover;
      _skipRiskGuard = config.skipRiskGuard;
      _multiIntervalAnalysis = config.multiIntervalAnalysis;
      _requireAllIndicatorsGreen = config.requireAllIndicatorsGreen;
    });
    _refreshDirtyState();
  }

  Future<void> _swapOverBudgetToMicros(
    FuturesAutoTradingProvider provider, {
    required bool autoSave,
  }) async {
    final currentSymbols = _contractsController.text
        .split(',')
        .map((s) => s.trim().toUpperCase())
        .where((s) => s.isNotEmpty)
        .toList();
    final overBudget = _overBudgetRoots(currentSymbols).toSet();
    if (overBudget.isEmpty) return;

    final updated = <String>[];
    final swappedPairs = <String>[];
    for (final s in currentSymbols) {
      final root = FuturesEntryGuard.extractRoot(s);
      final micro = FuturesEntryGuard.estimatedContractSize(root)?.micro;
      if (overBudget.contains(root) && micro != null) {
        final resolvedMicro =
            FuturesEntryGuard.resolveActiveContractSymbol(micro);
        if (!updated.contains(resolvedMicro)) updated.add(resolvedMicro);
        swappedPairs.add('$root→$micro');
      } else {
        if (!updated.contains(s)) updated.add(s);
      }
    }
    if (swappedPairs.isEmpty) return;
    setState(() {
      _contractsController.text = updated.join(',');
    });
    if (autoSave) {
      await _autoSaveConfig(provider);
    } else {
      _refreshDirtyState();
    }
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Swapped to lower-margin micros: ${swappedPairs.toSet().join(', ')}.',
            ),
          ),
        );
    }
  }

  void _toggleSymbol(String symbol) {
    final cleaned = symbol.trim().toUpperCase();
    if (cleaned.isEmpty) return;

    final symbols = _contractsController.text
        .split(',')
        .map((s) => s.trim().toUpperCase())
        .where((s) => s.isNotEmpty)
        .toList();

    final hasMatchingRoot =
        symbols.any((s) => FuturesEntryGuard.matchesRoot(s, cleaned));
    if (hasMatchingRoot) {
      symbols.removeWhere((s) => FuturesEntryGuard.matchesRoot(s, cleaned));
    } else {
      final resolved = FuturesEntryGuard.resolveActiveContractSymbol(cleaned);
      if (!symbols.contains(resolved)) {
        symbols.add(resolved);
      }
      _maybeShowMarginWarning(cleaned);
    }

    setState(() {
      _contractsController.text = symbols.join(',');
    });
    _refreshDirtyState();
  }

  void _removeExactSymbol(String symbol) {
    final target = symbol.trim().toUpperCase();
    if (target.isEmpty) return;
    final symbols = _contractsController.text
        .split(',')
        .map((s) => s.trim().toUpperCase())
        .where((s) => s.isNotEmpty && s != target)
        .toList();
    setState(() {
      _contractsController.text = symbols.join(',');
    });
    _refreshDirtyState();
  }

  void _onToggleIndicator(String key, bool value) {
    setState(() {
      _enabledIndicators[key] = value;
    });
    _refreshDirtyState();
  }

  void _onToggleAllIndicators() {
    final allEnabled = _enabledIndicators.values.every((v) => v);
    setState(() {
      _enabledIndicators.updateAll((k, v) => !allEnabled);
    });
    _refreshDirtyState();
  }

  FuturesTradingConfig _buildConfig() {
    final contractIds = _contractsController.text
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    return FuturesTradingConfig(
      strategyConfig: FuturesStrategyConfig(
        contractIds: contractIds,
        tradeQuantity: int.tryParse(_tradeQuantityController.text) ?? 1,
        maxContracts: int.tryParse(_maxContractsController.text) ?? 3,
        maxNotional: double.tryParse(_maxNotionalController.text) ?? 250000.0,
        maxDailyLoss: double.tryParse(_maxDailyLossController.text) ?? 2000.0,
        minSignalStrength:
            double.tryParse(_minSignalStrengthController.text) ?? 65.0,
        requireAllIndicatorsGreen: _requireAllIndicatorsGreen,
        rsiPeriod: int.tryParse(_rsiPeriodController.text) ?? 14,
        rocPeriod: int.tryParse(_rocPeriodController.text) ?? 9,
        smaPeriodFast: int.tryParse(_smaFastController.text) ?? 10,
        smaPeriodSlow: int.tryParse(_smaSlowController.text) ?? 30,
        marketIndexSymbol: _marketIndexController.text.isNotEmpty
            ? _marketIndexController.text
            : 'ES=F',
        enabledIndicators: _enabledIndicators,
        indicatorReasons: _indicatorReasons,
        interval: _interval,
        sessionRules: FuturesSessionRules(
          enforceTradingWindow: _enforceWindow,
          tradingWindowStart: _windowStart,
          tradingWindowEnd: _windowEnd,
          allowOvernight: _allowOvernight,
          allowWeekend: _allowWeekend,
        ),
        stopLossPct: double.tryParse(_stopLossController.text) ?? 2.0,
        takeProfitPct: double.tryParse(_takeProfitController.text) ?? 4.0,
        trailingStopEnabled: _trailingStopEnabled,
        trailingStopAtrMultiplier:
            double.tryParse(_trailingStopAtrController.text) ?? 2.5,
        autoExitEnabled: _autoExitEnabled,
        autoExitBufferMinutes:
            int.tryParse(_autoExitBufferController.text) ?? 15,
        allowContractRollover: _allowContractRollover,
        skipRiskGuard: _skipRiskGuard,
        multiIntervalAnalysis: _multiIntervalAnalysis,
        macroRiskOffPolicy: _macroRiskOffPolicy,
        riskOffSizeReduction: _riskOffSizeReduction,
        macroEventBlackoutEnabled: _macroEventBlackoutEnabled,
        macroPreEventMinutes: _macroPreEventMinutes,
        macroPostEventMinutes: _macroPostEventMinutes,
        dynamicAtrStopsEnabled: _dynamicAtrStopsEnabled,
        atrStopMultiplier: _atrStopMultiplier,
        atrProfitMultiplier: _atrProfitMultiplier,
        enablePartialExits: _enablePartialExits,
        exitStages: _exitStages,
      ),
      autoTradeEnabled: _autoTradeEnabled,
      paperTradingMode: _paperTradingMode,
      requireApproval: _requireApproval,
      checkIntervalMinutes: int.tryParse(_checkIntervalController.text) ?? 5,
      autoTradeCooldownMinutes: int.tryParse(_cooldownController.text) ?? 30,
      strategyTemplateId: _selectedTemplateId,
      paperQuoteSource: _paperQuoteSource,
      liveAccountPin: _liveAccountPin,
      autoDemoteToPaperOnDrift: _autoDemoteToPaperOnDrift,
      uiMode: _uiMode,
      tradingMode: _tradingMode,
      notifyOnBuy: _notifyOnBuy,
      notifyOnTakeProfit: _notifyOnTakeProfit,
      notifyOnStopLoss: _notifyOnStopLoss,
      notifyDailySummary: _notifyDailySummary,
    );
  }

  Future<void> _saveConfig() async {
    if (!_formKey.currentState!.validate()) return;
    final provider =
        Provider.of<FuturesAutoTradingProvider>(context, listen: false);
    final newConfig = _buildConfig();
    widget.user.futuresTradingConfig = newConfig;
    await provider.updateConfig(newConfig, widget.userDocRef);
  }

  Future<void> _autoSaveConfig(FuturesAutoTradingProvider provider) async {
    final newConfig = _buildConfig();
    widget.user.futuresTradingConfig = newConfig;
    await provider.updateConfig(newConfig, widget.userDocRef);
    if (mounted) _refreshDirtyState();
  }

  bool _hasUnsavedChanges(FuturesTradingConfig savedConfig) {
    final draft = _normalizeForCompare(_buildConfig().toJson());
    final saved = _normalizeForCompare(savedConfig.toJson());
    return !_deepEquals(draft, saved);
  }

  dynamic _normalizeForCompare(dynamic value) {
    if (value is Map) {
      final entries = value.entries.toList()
        ..sort((a, b) => a.key.toString().compareTo(b.key.toString()));
      return {
        for (final entry in entries)
          entry.key.toString(): _normalizeForCompare(entry.value),
      };
    }
    if (value is List) {
      return value.map(_normalizeForCompare).toList();
    }
    if (value is num) {
      // Normalize numeric representation to avoid false positives (e.g., 65 vs 65.0).
      return value.toDouble();
    }
    return value;
  }

  bool _deepEquals(dynamic a, dynamic b) {
    if (a.runtimeType != b.runtimeType) return false;

    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final key in a.keys) {
        if (!b.containsKey(key)) return false;
        if (!_deepEquals(a[key], b[key])) return false;
      }
      return true;
    }

    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (int i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }

    return a == b;
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<FuturesAutoTradingProvider>(
      builder: (context, provider, child) {
        final hasUnsavedChanges = _hasUnsavedChanges(provider.config);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Futures Auto-Trading'),
            actions: [
              if (hasUnsavedChanges)
                IconButton(
                  icon: const Icon(Icons.save),
                  onPressed: _saveConfig,
                  tooltip: 'Save Configuration',
                ),
            ],
          ),
          body: Form(
            key: _formKey,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildStatusHeader(provider),
                  if (_uiMode == AgenticTradingUiMode.simplified) ...[
                    if (!_autoTradeEnabled &&
                        !provider.emergencyStopActivated) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          key: const ValueKey(
                              'futures-simplified-emergency-stop-button'),
                          onPressed: () {
                            provider.activateEmergencyStop(
                              userDocRef: widget.userDocRef,
                            );
                          },
                          icon: Icon(
                            Icons.emergency_outlined,
                            size: 18,
                            color: Theme.of(context).colorScheme.error,
                          ),
                          label: Text(
                            'Activate Emergency Stop',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            side: BorderSide(
                              color: Theme.of(context)
                                  .colorScheme
                                  .error
                                  .withValues(alpha: 0.45),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    _buildTemplateList(),
                    const SizedBox(height: 16),
                    _buildSimplifiedContractsCard(provider),
                    const SizedBox(height: 16),
                    _buildMarginBudgetCard(provider),
                    const SizedBox(height: 16),
                    FuturesRiskComfortCard(
                      title: '4. Risk Comfort Level',
                      currentQuantity:
                          int.tryParse(_tradeQuantityController.text) ?? 1,
                      currentStopLossPct:
                          double.tryParse(_stopLossController.text) ?? 2.0,
                      currentTakeProfitPct:
                          double.tryParse(_takeProfitController.text),
                      onSelected: (level) async {
                        setState(() {
                          _tradeQuantityController.text =
                              level.tradeQuantity.toString();
                          _stopLossController.text =
                              level.stopLossPct.toStringAsFixed(1);
                          _takeProfitController.text =
                              level.takeProfitPct.toStringAsFixed(1);
                        });
                        await _autoSaveConfig(provider);
                      },
                    ),
                    const SizedBox(height: 16),
                    FuturesUiModeBar(
                      mode: _uiMode,
                      onChanged: (next) async {
                        setState(() => _uiMode = next);
                        await _autoSaveConfig(provider);
                      },
                    ),
                  ] else ...[
                    const SizedBox(height: 12),
                    FuturesUiModeBar(
                      mode: _uiMode,
                      onChanged: (next) async {
                        setState(() => _uiMode = next);
                        await _autoSaveConfig(provider);
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildTemplateList(),
                    const SizedBox(height: 12),
                    FuturesExecutionModeBanner(
                      isPaperMode: _paperTradingMode,
                      tradingMode: _tradingMode,
                      onTradingModeChanged: (next) async {
                        setState(() => _tradingMode = next);
                        await _autoSaveConfig(provider);
                      },
                    ),
                    const SizedBox(height: 16),
                    _buildInstrumentsSection(provider),
                    const SizedBox(height: 16),
                    _buildExecutionSettings(),
                    const SizedBox(height: 16),
                    _buildRiskManagement(provider),
                    const SizedBox(height: 16),
                    _buildSection(
                      key: _signalsKey,
                      title: 'Entry Strategies',
                      icon: Icons.login,
                      subtitle: Text(
                        'Indicators, consensus threshold & signal periods',
                        style: TextStyle(
                          fontSize: 12,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      children: [
                        EntryStrategiesWidget(
                          minSignalStrengthKey: _minStrengthFieldKey,
                          requireAllIndicatorsGreen: _requireAllIndicatorsGreen,
                          onRequireStrictEntryChanged: (v) =>
                              setState(() => _requireAllIndicatorsGreen = v),
                          minSignalStrengthController:
                              _minSignalStrengthController,
                          enabledIndicators: _enabledIndicators,
                          indicatorReasons: _indicatorReasons,
                          onToggleIndicator: _onToggleIndicator,
                          onToggleAllIndicators: _onToggleAllIndicators,
                          rsiPeriodController: _rsiPeriodController,
                          rocPeriodController: _rocPeriodController,
                          smaFastController: _smaFastController,
                          smaSlowController: _smaSlowController,
                          marketIndexController: _marketIndexController,
                          onAddCustomIndicator: () {},
                          onEditCustomIndicator: (_) {},
                          onRemoveCustomIndicator: (_) {},
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _buildExitStrategies(),
                    const SizedBox(height: 16),
                    _buildSessionRules(),
                    const SizedBox(height: 16),
                    _buildNotificationSettings(),
                    const SizedBox(height: 16),
                    _buildBacktestingCard(),
                    const SizedBox(height: 16),
                    Card(
                      elevation: 0,
                      margin: EdgeInsets.zero,
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.3),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(
                          color: Theme.of(context)
                              .colorScheme
                              .outline
                              .withValues(alpha: 0.15),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Row(
                          children: [
                            Icon(
                              Icons.tune,
                              size: 20,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Prefer a streamlined view?',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Switch back to Simplified mode anytime. All custom Quant Pro parameters are preserved.',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant,
                                          fontSize: 11,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton(
                              key: const ValueKey(
                                  'futures-bottom-switch-to-simplified-button'),
                              onPressed: () async {
                                setState(() =>
                                    _uiMode = AgenticTradingUiMode.simplified);
                                await _autoSaveConfig(provider);
                              },
                              child: const Text('Simplified'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  if (_uiMode == AgenticTradingUiMode.quantPro)
                    ElevatedButton.icon(
                      onPressed: _saveConfig,
                      icon: const Icon(Icons.save),
                      label: const Text('Save All Settings'),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  static List<Map<String, dynamic>> _demoFuturesHistory() {
    final now = DateTime.now();
    return [
      {
        'symbol': '/ESH27',
        'action': 'BUY',
        'quantity': 1,
        'price': 5982.50,
        'pnl': 187.50,
        'paperMode': true,
        'timestamp':
            now.subtract(const Duration(minutes: 35)).millisecondsSinceEpoch,
      },
      {
        'symbol': '/NQH27',
        'action': 'SELL',
        'quantity': 1,
        'price': 21450.00,
        'pnl': 125.00,
        'paperMode': true,
        'timestamp':
            now.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
      },
    ];
  }

  Widget _buildStatusHeader(FuturesAutoTradingProvider provider) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final history = widget.service is DemoService
        ? _demoFuturesHistory()
        : provider.autoTradeHistory;
    final today = DateTime.now();
    final todayHistory = history.where((t) {
      final timestamp = t['timestamp'];
      if (timestamp == null) return false;
      final date = timestamp is Timestamp
          ? timestamp.toDate()
          : timestamp is int
              ? DateTime.fromMillisecondsSinceEpoch(timestamp)
              : DateTime.parse(timestamp.toString());
      return date.year == today.year &&
          date.month == today.month &&
          date.day == today.day;
    }).toList();

    double totalPnl = 0;
    for (var trade in history) {
      totalPnl += (trade['pnl'] ?? 0).toDouble();
    }

    String lastActionLabel = 'Last Trade';
    String lastTradeStr = '--:--';
    Color? lastActionColor;
    IconData lastActionIcon = Icons.history;
    if (history.isNotEmpty) {
      final last = history.first;
      final isRejected =
          last['rejected'] == true || last['status'] == 'rejected';
      final sym =
          (last['contractLabel'] ?? last['symbol'] ?? last['contractId'] ?? '')
              .toString()
              .toUpperCase();
      if (isRejected) {
        lastActionLabel = 'Last Action';
        lastTradeStr = 'REJ $sym'.trim();
        lastActionColor = colorScheme.error;
        lastActionIcon = Icons.cancel_outlined;
      } else {
        final action = (last['action'] ?? last['side'] ?? 'TRADE')
            .toString()
            .toUpperCase();
        lastTradeStr = '$action $sym'.trim();
        if (action.contains('BUY')) {
          lastActionColor = Colors.green;
        } else if (action.contains('SELL')) {
          lastActionColor = Colors.orange;
        }
      }
    }

    final activeTemplate = FuturesStrategyDefaults.defaultTemplates
        .where((t) => t.id == _selectedTemplateId)
        .firstOrNull;
    final activeTemplateName = activeTemplate?.name ?? 'Custom Strategy';
    final engineLabel =
        _tradingMode == TradingMode.reasoning ? 'AI Reasoning' : 'Systematic';
    final quoteSourceLabel = switch (_paperQuoteSource) {
      PaperQuoteSource.selectedBrokerage => (() {
          final resolved = AgenticTradingProvider.resolvePaperQuoteUser(
            userStore: Provider.of<BrokerageUserStore>(context, listen: false),
            source: _paperQuoteSource,
          );
          if (resolved == null) return 'Active Brokerage';
          return switch (resolved.source) {
            BrokerageSource.robinhood => 'Robinhood',
            BrokerageSource.schwab => 'Schwab',
            BrokerageSource.public => 'Public.com',
            _ => resolved.source.name,
          };
        })(),
      PaperQuoteSource.robinhood => 'Robinhood',
      PaperQuoteSource.schwab => 'Schwab',
      PaperQuoteSource.public => 'Public.com',
    };
    final activeContractIds = provider.config.strategyConfig.contractIds;
    final contractCount = activeContractIds.length;
    final contractPreview = activeContractIds
        .take(5)
        .map((id) => id.replaceFirst('/', '').split(':').first)
        .join(', ');
    final contractSummary = contractCount == 0
        ? 'No contracts'
        : contractCount > 5
            ? '$contractPreview +${contractCount - 5}'
            : contractPreview;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: _autoTradeEnabled
                  ? colorScheme.primary.withValues(alpha: 0.5)
                  : colorScheme.outline.withValues(alpha: 0.2),
              width: _autoTradeEnabled ? 2 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              SwitchListTile(
                key: const ValueKey('futures-auto-trading-toggle'),
                value: _autoTradeEnabled,
                onChanged: (value) async {
                  if (value && !_paperTradingMode) {
                    final candidate = _buildConfig();
                    final confirmed = await showDialog<bool>(
                      context: context,
                      builder: (dialogCtx) => AlertDialog(
                        title: const Text('Enable Live Futures Trading?'),
                        content: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Live orders will route through your connected brokerage. Review readiness before enabling:',
                              ),
                              const SizedBox(height: 8),
                              FuturesSafeStartCard(
                                config: candidate,
                                brokerageUserStore:
                                    Provider.of<BrokerageUserStore>(
                                  dialogCtx,
                                  listen: false,
                                ),
                                accountStore: Provider.of<AccountStore>(
                                  dialogCtx,
                                  listen: false,
                                ),
                                paperTradingStore:
                                    Provider.of<PaperTradingStore>(
                                  dialogCtx,
                                  listen: false,
                                ),
                              ),
                            ],
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dialogCtx, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(dialogCtx, true),
                            child: const Text('Enable Live'),
                          ),
                        ],
                      ),
                    );
                    if (confirmed != true) return;
                  }
                  setState(() => _autoTradeEnabled = value);
                  await _autoSaveConfig(provider);
                },
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        'Futures Auto-Trading',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                    ),
                    if (_hasUnsavedChanges(provider.config)) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.tertiaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Unsaved',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onTertiaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  _autoTradeEnabled
                      ? '$activeTemplateName\n$engineLabel'
                      : 'Paused • ${_paperTradingMode ? 'Paper Mode' : 'Live Mode'}',
                  style: TextStyle(
                    fontSize: 13,
                    color: _autoTradeEnabled
                        ? colorScheme.primary
                        : colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                secondary: Stack(
                  alignment: Alignment.topRight,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _autoTradeEnabled
                            ? colorScheme.primary
                            : colorScheme.onSurface.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.smart_toy,
                        color: _autoTradeEnabled
                            ? colorScheme.onPrimary
                            : colorScheme.onSurfaceVariant,
                        size: 24,
                      ),
                    ),
                    if (provider.isAutoTrading)
                      const Positioned(
                        top: 2,
                        right: 2,
                        child: _TradingDot(),
                      ),
                  ],
                ),
                tileColor: _autoTradeEnabled
                    ? colorScheme.primaryContainer.withValues(alpha: 0.15)
                    : colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.3),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
              const Divider(height: 1),
              SwitchListTile(
                key: const ValueKey('futures-paper-trading-mode-toggle'),
                value: _paperTradingMode,
                onChanged: (value) async {
                  setState(() => _paperTradingMode = value);
                  await _autoSaveConfig(provider);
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
                        color: _paperTradingMode ? Colors.blue : Colors.green,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _paperTradingMode ? 'PAPER' : 'LIVE',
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
                  _paperTradingMode
                      ? 'Simulate orders with simulated margin — no real money is used. Quotes: $quoteSourceLabel.'
                      : 'Live futures orders route through your connected brokerage.',
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
                  ),
                ),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              ),
              const Divider(height: 1),
              SwitchListTile(
                key: const ValueKey('futures-require-approval-toggle'),
                value: _requireApproval,
                activeThumbColor: Colors.amber[800],
                onChanged: (value) async {
                  setState(() => _requireApproval = value);
                  await _autoSaveConfig(provider);
                },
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
                        color:
                            _requireApproval ? Colors.amber[800] : Colors.teal,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _requireApproval ? 'REVIEW' : 'AUTO',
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
                  _requireApproval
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
              InkWell(
                key: const ValueKey('futures-safe-start-health-check-button'),
                onTap: () {
                  final current = _buildConfig();
                  showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    builder: (sheetCtx) => SafeArea(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            FuturesSafeStartCard(
                              config: current,
                              brokerageUserStore:
                                  Provider.of<BrokerageUserStore>(
                                sheetCtx,
                                listen: false,
                              ),
                              accountStore: Provider.of<AccountStore>(
                                sheetCtx,
                                listen: false,
                              ),
                              paperTradingStore: Provider.of<PaperTradingStore>(
                                sheetCtx,
                                listen: false,
                              ),
                              onRemediate: (checkId) {
                                Navigator.pop(sheetCtx);
                                setState(() {
                                  if (checkId == 'risk_guard') {
                                    _skipRiskGuard = false;
                                  } else if (checkId == 'macro_blackout') {
                                    _macroEventBlackoutEnabled = true;
                                  } else if (checkId == 'account_mode') {
                                    _paperTradingMode = true;
                                  }
                                });
                                _refreshDirtyState();
                              },
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final result = await provider.runDryRunCycle();
                                if (!sheetCtx.mounted) return;
                                await showDialog<void>(
                                  context: sheetCtx,
                                  builder: (dialogCtx) => AlertDialog(
                                    title: const Text('Futures Dry-Run'),
                                    content: Text(result.summary),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(dialogCtx),
                                        child: const Text('Close'),
                                      ),
                                    ],
                                  ),
                                );
                              },
                              icon:
                                  const Icon(Icons.science_outlined, size: 16),
                              label: const Text('Dry-Run Simulation'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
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
            ],
          ),
        ),
        const SizedBox(height: 12),
        Card(
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(
              color: colorScheme.outline.withValues(alpha: 0.15),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.monitor_heart_outlined,
                          size: 18,
                          color: colorScheme.primary,
                        ),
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
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const FuturesTradingPerformanceWidget(),
                              ),
                            ),
                            child: _buildSummaryItem(
                              lastActionLabel,
                              lastTradeStr,
                              lastActionIcon,
                              color: lastActionColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const FuturesTradingPerformanceWidget(),
                              ),
                            ),
                            child: _buildSummaryItem(
                              'Today',
                              '${todayHistory.length} ${todayHistory.length == 1 ? 'trade' : 'trades'}',
                              Icons.today,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    const FuturesTradingPerformanceWidget(),
                              ),
                            ),
                            child: _buildSummaryItem(
                              'Performance',
                              '${totalPnl > 0 ? '+' : ''}${NumberFormat.simpleCurrency().format(totalPnl)}',
                              Icons.analytics,
                              color: totalPnl == 0
                                  ? Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant
                                  : totalPnl > 0
                                      ? Colors.green
                                      : Colors.red,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.surface.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: colorScheme.outlineVariant
                              .withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.layers_outlined,
                            size: 14,
                            color: colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '$contractCount active: $contractSummary',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                color: colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Quotes: $quoteSourceLabel',
                            style: TextStyle(
                              fontSize: 11,
                              color: colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_autoTradeEnabled) ...[
                      const SizedBox(height: 14),
                      if (provider.emergencyStopActivated)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                color: colorScheme.errorContainer,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color:
                                      colorScheme.error.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.warning_amber_rounded,
                                      color: colorScheme.error, size: 24),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Emergency Stop Active',
                                          style: TextStyle(
                                            color: colorScheme.onErrorContainer,
                                            fontWeight: FontWeight.bold,
                                            fontSize: 14,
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
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: FilledButton.icon(
                                onPressed: () {
                                  provider.deactivateEmergencyStop();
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
                        )
                      else
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      'Next Run In',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Tooltip(
                                      message:
                                          'Evaluates futures signals every ${provider.config.checkIntervalMinutes}m while active.',
                                      child: Icon(
                                        Icons.info_outline,
                                        size: 14,
                                        color: colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  textBaseline: TextBaseline.alphabetic,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.baseline,
                                  children: [
                                    Text(
                                      '${provider.autoTradeCountdownSeconds ~/ 60}',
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
                                      '${(provider.autoTradeCountdownSeconds % 60).toString().padLeft(2, '0')}s',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: colorScheme.primary
                                            .withValues(alpha: 0.8),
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
                                    (provider.autoTradeCountdownSeconds /
                                        (provider.config.checkIntervalMinutes *
                                            60)),
                                minHeight: 6,
                                backgroundColor: colorScheme
                                    .surfaceContainerHighest
                                    .withValues(alpha: 0.5),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                    colorScheme.primary),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    onPressed: () {
                                      provider.updateAutoTradeCountdown(
                                          DateTime.now(), 0);
                                    },
                                    icon:
                                        const Icon(Icons.play_arrow, size: 16),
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
                                      final confirmed = await showDialog<bool>(
                                        context: context,
                                        builder: (dialogCtx) => AlertDialog(
                                          title: const Text(
                                              'Stop Futures Auto-Trading?'),
                                          content: const Text(
                                            'Automated futures checks and exits will pause until you resume.',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () => Navigator.pop(
                                                  dialogCtx, false),
                                              child: const Text('Cancel'),
                                            ),
                                            FilledButton(
                                              onPressed: () => Navigator.pop(
                                                  dialogCtx, true),
                                              style: FilledButton.styleFrom(
                                                backgroundColor:
                                                    colorScheme.error,
                                                foregroundColor:
                                                    colorScheme.onError,
                                              ),
                                              child: const Text('Stop'),
                                            ),
                                          ],
                                        ),
                                      );
                                      if (confirmed == true) {
                                        provider.activateEmergencyStop(
                                            userDocRef: widget.userDocRef);
                                      }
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
                        ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Column(
                  children: [
                    _buildPendingOrders(provider),
                    const SizedBox(height: 8),
                    Container(
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest
                            .withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color:
                              colorScheme.outlineVariant.withValues(alpha: 0.4),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ExpansionTile(
                        tilePadding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 0),
                        childrenPadding:
                            const EdgeInsets.fromLTRB(12, 0, 12, 12),
                        initiallyExpanded: false,
                        shape: const Border(),
                        collapsedShape: const Border(),
                        leading: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: colorScheme.primary.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.receipt_long_outlined,
                            size: 16,
                            color: colorScheme.primary,
                          ),
                        ),
                        title: Text(
                          'Activity Log',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurface,
                          ),
                        ),
                        trailing: Text(
                          provider.activityLog.isEmpty
                              ? 'Empty'
                              : '${provider.activityLog.length}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        children: [
                          _buildActivityLogBody(provider),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryItem(String label, String value, IconData icon,
      {Color? color}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surface.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.05)),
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
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
          Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActivityLogBody(FuturesAutoTradingProvider provider) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final filtered = provider.activityLog
        .where((entry) => _activityFilter.matches(entry))
        .toList(growable: false);
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FuturesActivityFilterChips(
            selected: _activityFilter,
            onChanged: (next) => setState(() => _activityFilter = next),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            height: 180,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border:
                  Border.all(color: colorScheme.outline.withValues(alpha: 0.1)),
            ),
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      provider.activityLog.isEmpty
                          ? 'No activity yet. Enable auto-trading or save settings to see log entries.'
                          : 'No ${_activityFilter.label.toLowerCase()} log entries.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: filtered.length,
                    separatorBuilder: (context, index) =>
                        const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final log = filtered[index];
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          log,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      );
                    },
                  ),
          ),
          if (provider.activityLog.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  key: const ValueKey('futures-clear-activity-log-button'),
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (dialogCtx) => AlertDialog(
                        title: const Text('Clear Activity Log?'),
                        content: const Text(
                          'This removes all in-memory activity log entries.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dialogCtx, false),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(dialogCtx, true),
                            child: const Text('Clear'),
                          ),
                        ],
                      ),
                    );
                    if (confirm == true) {
                      provider.clearLog();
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
        ],
      ),
    );
  }

  Widget _buildTemplateList() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final templates = FuturesStrategyDefaults.defaultTemplates;

    var displayTemplates = <FuturesStrategyTemplate>[
      ..._customTemplates,
      ...templates,
    ];
    if (_selectedTemplateId != null) {
      final selectedIndex =
          displayTemplates.indexWhere((t) => t.id == _selectedTemplateId);
      if (selectedIndex != -1) {
        final selectedTemplate = displayTemplates.removeAt(selectedIndex);
        displayTemplates.insert(0, selectedTemplate);
      }
    }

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
                      _uiMode == AgenticTradingUiMode.simplified
                          ? '1. Strategy Selection'
                          : 'Strategy Selection',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      'Curated templates for futures auto-trading',
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'About Strategy Templates',
                icon: Icon(
                  Icons.info_outline,
                  size: 20,
                  color: colorScheme.primary,
                ),
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (dialogCtx) => AlertDialog(
                    title: const Text('Futures Strategy Templates'),
                    content: const Text(
                      'Choose a starting template to pre-fill timeframe, stop-loss, take-profit, and indicator defaults. You can customize every parameter in Quant Pro mode.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogCtx),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 200,
          child: CarouselView(
            controller: _templateScrollController,
            itemExtent: 312,
            shrinkExtent: 200,
            itemSnapping: true,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.all(Radius.circular(16)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            onTap: (index) {
              if (index < displayTemplates.length) {
                _showTemplateDetailsSheet(context, displayTemplates[index]);
              } else {
                _showSaveCustomStrategyDialog();
              }
            },
            children: [
              ...displayTemplates.map((template) {
                final isSelected = _selectedTemplateId == template.id;
                return _buildTemplateCard(template, isSelected, true);
              }),
              _buildSaveStrategyCard(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSaveStrategyCard() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card(
      key: const ValueKey('futures-save-custom-strategy-card'),
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colorScheme.primaryContainer.withValues(alpha: 0.18),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: colorScheme.primary.withValues(alpha: 0.3),
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.bookmark_add_outlined,
                size: 32,
                color: colorScheme.primary,
              ),
              const SizedBox(height: 10),
              Text(
                'Save Custom Strategy',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Store your current contracts, stops, and risk rules as a reusable preset.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showSaveCustomStrategyDialog() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Save Custom Strategy'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Strategy Name',
            hintText: 'e.g. Micro ES Intraday',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final trimmed = controller.text.trim();
              Navigator.pop(dialogCtx, trimmed.isEmpty ? null : trimmed);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || !mounted) return;
    final current = _buildConfig();
    await widget.userDocRef.collection('futures_strategy_templates').add({
      'name': name,
      'config': current.toJson(),
      'createdAt': DateTime.now().toIso8601String(),
    });
    await _loadCustomTemplates();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Saved custom strategy "$name"')),
    );
  }

  void _showTemplateDetailsSheet(
      BuildContext context, FuturesStrategyTemplate template) {
    final colorScheme = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (context, scrollController) => ListView(
          controller: scrollController,
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              template.name,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
            ),
            const SizedBox(height: 8),
            Text(
              template.description,
              style: TextStyle(
                fontSize: 14,
                color: colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),

            // Strategy Configuration Stats
            Text(
              'Configuration',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
            ),
            const SizedBox(height: 12),
            _buildDetailCard(context, [
              _buildDetailRow(context, 'Interval', template.config.interval),
              _buildDetailRow(context, 'Trade Quantity',
                  template.config.tradeQuantity.toString()),
              _buildDetailRow(context, 'Max Contracts',
                  template.config.maxContracts.toString()),
              _buildDetailRow(context, 'Min Signal Strength',
                  '${template.config.minSignalStrength.toStringAsFixed(0)}%'),
            ]),
            const SizedBox(height: 16),

            // Risk Management
            Text(
              'Risk Management',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: colorScheme.onSurface,
                  ),
            ),
            const SizedBox(height: 12),
            _buildDetailCard(context, [
              _buildDetailRow(context, 'Take Profit',
                  '${template.config.takeProfitPct.toStringAsFixed(1)}%',
                  color: Colors.green),
              _buildDetailRow(context, 'Stop Loss',
                  '${template.config.stopLossPct.toStringAsFixed(1)}%',
                  color: Colors.red),
              _buildDetailRow(context, 'Trailing Stop',
                  template.config.trailingStopEnabled ? 'Enabled' : 'Disabled'),
              _buildDetailRow(context, 'Max Notional',
                  '\$${template.config.maxNotional.toStringAsFixed(0)}'),
            ]),
            const SizedBox(height: 16),

            // Contracts
            if (template.config.contractIds.isNotEmpty) ...[
              Text(
                'Selected Contracts',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: template.config.contractIds.map((contract) {
                  return Chip(
                    label: Text(contract),
                    backgroundColor:
                        colorScheme.primaryContainer.withValues(alpha: 0.3),
                    side: BorderSide(
                      color: colorScheme.primary.withValues(alpha: 0.3),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),
            ],

            // Indicator Summary
            if (template.config.enabledIndicators.isNotEmpty) ...[
              Text(
                'Enabled Indicators',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colorScheme.onSurface,
                    ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: template.config.enabledIndicators.entries
                    .where((e) => e.value)
                    .map((entry) {
                  return Chip(
                    label:
                        Text(entry.key, style: const TextStyle(fontSize: 12)),
                    backgroundColor: colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.5),
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
            ],

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(context);
                      _confirmAndApplyTemplate(context, template);
                    },
                    child: const Text('Load Template'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _confirmAndApplyTemplate(
      BuildContext context, FuturesStrategyTemplate template) {
    // Get current config to show what will change
    final currentTradingConfig = _buildConfig();
    final currentConfig = currentTradingConfig.strategyConfig;
    final newConfig = template.config;

    // Check for meaningful changes
    final significantChanges = <String>[];

    if (currentConfig.contractIds.join(',') !=
        newConfig.contractIds.join(',')) {
      significantChanges.add('Contracts: ${newConfig.contractIds.join(", ")}');
    }
    if (currentConfig.interval != newConfig.interval) {
      significantChanges.add('Interval: ${newConfig.interval}');
    }
    if (currentConfig.takeProfitPct != newConfig.takeProfitPct) {
      significantChanges
          .add('Take Profit: ${newConfig.takeProfitPct.toStringAsFixed(1)}%');
    }
    if (currentConfig.stopLossPct != newConfig.stopLossPct) {
      significantChanges
          .add('Stop Loss: ${newConfig.stopLossPct.toStringAsFixed(1)}%');
    }
    if (currentConfig.minSignalStrength != newConfig.minSignalStrength) {
      significantChanges.add(
          'Min Signal: ${newConfig.minSignalStrength.toStringAsFixed(0)}%');
    }

    if (significantChanges.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No changes to apply.')),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.playlist_add_check),
        title: Text('Load "${template.name}"?'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('The following settings will change:'),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: significantChanges.length,
                  itemBuilder: (context, index) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Icon(Icons.arrow_forward,
                              size: 14,
                              color: Theme.of(context)
                                  .colorScheme
                                  .primary
                                  .withValues(alpha: 0.6)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              significantChanges[index],
                              style: const TextStyle(fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              _applyTemplate(template);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Loaded strategy: ${template.name}'),
                  duration: const Duration(seconds: 2),
                ),
              );
            },
            child: const Text('Load'),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailCard(BuildContext context, List<Widget> children) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: colorScheme.outline.withValues(alpha: 0.1),
        ),
      ),
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            for (int i = 0; i < children.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 12,
                  color: colorScheme.outline.withValues(alpha: 0.1),
                ),
              children[i],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(BuildContext context, String label, String value,
      {Color? color}) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: color ?? colorScheme.onSurface,
          ),
        ),
      ],
    );
  }

  Widget _buildTemplateCard(
      FuturesStrategyTemplate template, bool isSelected, bool isDefault) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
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
                // Header row with Icon, Name, and Status/Type Badges
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? colorScheme.primary.withValues(alpha: 0.2)
                            : colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        _getTemplateIcon(template.id),
                        color: isSelected
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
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
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (isSelected)
                                Icon(Icons.check_circle_rounded,
                                    color: colorScheme.primary, size: 18),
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
                        '${template.config.takeProfitPct.toStringAsFixed(1)}%',
                        Colors.green,
                        icon: Icons.trending_up_rounded,
                      ),
                      const SizedBox(width: 8),
                      _buildStatBadge(
                        context,
                        'SL',
                        '${template.config.stopLossPct.toStringAsFixed(1)}%',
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
                // Features Row (ellipsized cleanly without clipping against card border)
                Row(
                  children: [
                    Flexible(
                      child: _buildFeatureChip(
                        context,
                        Icons.show_chart_rounded,
                        template.config.contractIds.isEmpty
                            ? "All Mapped"
                            : (template.config.contractIds.length > 3
                                ? "${template.config.contractIds.take(3).join(', ')} +${template.config.contractIds.length - 3}"
                                : template.config.contractIds.join(', ')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      flex: 2,
                      child: _buildFeatureChip(
                        context,
                        Icons.layers_outlined,
                        _getIndicatorsSummary(template.config),
                      ),
                    ),
                  ],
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

  String _getIndicatorsSummary(FuturesStrategyConfig config) {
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
    };

    final activeKeys = config.enabledIndicators.entries
        .where((e) => e.value)
        .map((e) => e.key)
        .toList();

    var names = activeKeys
        .map((k) => friendlyNames[k] ?? k)
        .toList(); // Map to friendly names

    if (names.isEmpty) return 'No indicators';

    if (names.length <= 3) {
      return names.join(', ');
    }
    return '${names.take(3).join(", ")} +${names.length - 3}';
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

  bool _showAllSimplifiedContracts = false;
  String _contractSizeFilter = 'micros'; // 'micros' | 'standards' | 'all'
  static const Set<String> _microRoots = {
    'MES',
    'MNQ',
    'MYM',
    'M2K',
    'MCL',
    'MNG',
    'MGC',
    '1OZ',
    'SIL',
    'SIC',
    'MHG',
    'M6E',
    'M6B',
    'M6A',
    'M6J',
    'MBT',
    'MET',
  };
  static const Map<String, String> _futureShortLabels = {
    'MES': 'S&P',
    'MNQ': 'Nasdaq',
    'MYM': 'Dow',
    'M2K': 'Russell',
    'MCL': 'Crude',
    'MNG': 'NatGas',
    'MGC': 'Gold',
    '1OZ': 'Gold 1oz',
    'SIL': 'Silver',
    'SIC': 'Ag 100',
    'MHG': 'Copper',
    'M6E': 'EUR',
    'M6B': 'GBP',
    'M6A': 'AUD',
    'M6J': 'JPY',
    'MBT': 'BTC',
    'MET': 'ETH',
    'ES': 'S&P',
    'NQ': 'Nasdaq',
    'YM': 'Dow',
    'RTY': 'Russell',
    'CL': 'Crude',
    'NG': 'NatGas',
    'GC': 'Gold',
    'SI': 'Silver',
    'HG': 'Copper',
    'ZB': '30Y',
    'ZN': '10Y',
    'ZF': '5Y',
    'ZC': 'Corn',
    'ZW': 'Wheat',
    'ZS': 'Beans',
    '6E': 'EUR',
    '6B': 'GBP',
    '6A': 'AUD',
    '6J': 'JPY',
    'BTC': 'BTC',
    'ETH': 'ETH',
  };
  static const List<({String label, List<String> symbols, bool core})>
      _futuresContractGroups = [
    (
      label: 'Equity Indexes',
      symbols: ['MES', 'MNQ', 'MYM', 'M2K', 'ES', 'NQ', 'YM', 'RTY'],
      core: true,
    ),
    (
      label: 'Energy',
      symbols: ['MCL', 'CL', 'MNG', 'NG'],
      core: true,
    ),
    (
      label: 'Metals',
      symbols: ['MGC', '1OZ', 'GC', 'SIL', 'SIC', 'SI', 'MHG', 'HG'],
      core: true,
    ),
    (
      label: 'Crypto',
      symbols: ['MBT', 'MET', 'BTC', 'ETH'],
      core: true,
    ),
    (
      label: 'FX',
      symbols: ['M6E', 'M6B', 'M6A', 'M6J', '6E', '6B', '6A', '6J'],
      core: false,
    ),
    (
      label: 'Rates',
      symbols: ['ZB', 'ZN', 'ZF'],
      core: false,
    ),
    (
      label: 'Grains',
      symbols: ['ZC', 'ZW', 'ZS'],
      core: false,
    ),
  ];

  List<String> _overBudgetRoots(List<String> currentSymbols) {
    final accountStore = Provider.of<AccountStore>(context, listen: false);
    final paperStore = Provider.of<PaperTradingStore>(context, listen: false);
    final available = _paperTradingMode
        ? paperStore.cashBalance
        : (accountStore.items.isNotEmpty
            ? (accountStore.items.first.buyingPower ?? 0.0)
            : 0.0);
    final maxNotional =
        double.tryParse(_maxNotionalController.text) ?? 250000.0;
    return FuturesEntryGuard.evaluateContractsBudget(
      contracts: currentSymbols,
      maxNotional: maxNotional,
      availableBuyingPower: available,
    ).overBudgetRoots;
  }

  void _maybeShowMarginWarning(String symbolOrRoot) {
    if (!mounted) return;
    final root = FuturesEntryGuard.extractRoot(symbolOrRoot);
    final spec = FuturesEntryGuard.estimatedContractSize(root);
    if (spec == null) return;

    final accountStore = Provider.of<AccountStore>(context, listen: false);
    final paperStore = Provider.of<PaperTradingStore>(context, listen: false);
    final available = _paperTradingMode
        ? paperStore.cashBalance
        : (accountStore.items.isNotEmpty
            ? (accountStore.items.first.buyingPower ?? 0.0)
            : 0.0);
    final maxNotional =
        double.tryParse(_maxNotionalController.text) ?? 250000.0;
    final exceedsNotional = maxNotional > 0 && spec.notional > maxNotional;
    final exceedsMargin = available > 0 && spec.margin > available;
    if (!exceedsNotional && !exceedsMargin) return;

    final microHint =
        spec.micro != null ? ' Try ${spec.micro} (~1/10 size).' : '';
    final reason = exceedsMargin
        ? 'typical margin exceeds buying power'
        : 'typical notional exceeds your Margin Budget';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            '$root added for monitoring, but its $reason.$microHint Entries may be skipped at trade time.',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
  }

  static const Map<String, String> _futureContractDescriptions = {
    // Micro Contracts
    'MES': 'Micro E-mini S&P 500 (1/10 size of ES)',
    'MNQ': 'Micro E-mini Nasdaq-100 (1/10 size of NQ)',
    'MYM': 'Micro E-mini Dow Jones (1/10 size of YM)',
    'M2K': 'Micro E-mini Russell 2000 (1/10 size of RTY)',
    'MCL': 'Micro WTI Crude Oil (1/10 size of CL)',
    'MNG': 'Micro Henry Hub Natural Gas (1/10 size of NG)',
    'MGC': 'Micro Gold (1/10 size of GC)',
    '1OZ': '1-Ounce Gold',
    'SIL': 'Micro Silver (1/5 size of SI)',
    'SIC': '100-Ounce Silver',
    'MHG': 'Micro Copper',
    'M6E': 'Micro Euro/USD FX',
    'M6B': 'Micro British Pound/USD FX',
    'M6A': 'Micro Australian Dollar/USD FX',
    'M6J': 'Micro Japanese Yen/USD FX',
    'MBT': 'Micro Bitcoin',
    'MET': 'Micro Ether',
    // Standard Contracts
    'ES': 'E-mini S&P 500',
    'NQ': 'E-mini Nasdaq-100',
    'YM': 'E-mini Dow Jones',
    'RTY': 'E-mini Russell 2000',
    'CL': 'WTI Crude Oil',
    'NG': 'Henry Hub Natural Gas',
    'GC': 'Gold',
    'SI': 'Silver',
    'HG': 'Copper',
    'ZB': '30-Year U.S. Treasury Bond',
    'ZN': '10-Year U.S. Treasury Note',
    'ZF': '5-Year U.S. Treasury Note',
    'ZC': 'Corn',
    'ZW': 'Wheat',
    'ZS': 'Soybeans',
    '6E': 'Euro/USD FX',
    '6B': 'British Pound/USD FX',
    '6A': 'Australian Dollar/USD FX',
    '6J': 'Japanese Yen/USD FX',
    'BTC': 'Bitcoin',
    'ETH': 'Ether',
  };

  void _showMonitoredContractsHelpDialog() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Monitored Contracts'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Automated futures trading only evaluates the contracts selected here. '
                'If this list is empty, auto-trading cycles and background scheduling stay paused. '
                'Tapping a root chip (like MES) automatically selects the active front-month '
                'contract outside the 5-day expiration/First-Notice roll buffer.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Text(
                'Micro vs. Standard Contracts',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Micro contracts (usually starting with "M") are a smaller fraction—typically 1/10th—of the '
                'corresponding Standard contract. They require much less margin and are generally preferred for '
                'smaller accounts or testing strategies.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Supported Symbol Guide (${_commonFutures.length} roots)',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              for (final symbol in _commonFutures)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 48,
                        child: Text(
                          symbol,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: colorScheme.primary,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          _futureContractDescriptions[symbol] ?? '',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              Text(
                'How to Read Dated Symbols',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'A chip like MESH27 combines the root symbol (MES = Micro S&P 500), '
                'a delivery month code, and the 2-digit year (27 = 2027):\n'
                'F = Jan · G = Feb · H = Mar · J = Apr · K = May · M = Jun\n'
                'N = Jul · Q = Aug · U = Sep · V = Oct · X = Nov · Z = Dec',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Tips',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '• Tap a highlighted root chip again to remove its matching dated contract(s), or tap × on an individual chip.\n'
                '• Tap "More categories" to reveal FX, Rates, and Grains.\n'
                '• Long-press any contract chip to see its full plain-English name.\n'
                '• Tapping a Strategy Template pre-fills its suggested contracts automatically.\n'
                '• Use Quant Pro mode to type custom or specific dated contract symbols (manual Save required).\n'
                '• Live brokerage quotes & execution currently support Robinhood; Paper mode uses Yahoo Finance proxies when needed.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _buildContractQuickAddWrap({
    required FuturesAutoTradingProvider provider,
    required List<String> currentSymbols,
    required bool autoSave,
    required String keyPrefix,
    bool showShortLabels = false,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final categoryGroups = _showAllSimplifiedContracts
        ? _futuresContractGroups
        : _futuresContractGroups.where((g) => g.core).toList();
    final visibleGroups = categoryGroups
        .map(
          (g) => (
            label: g.label,
            core: g.core,
            symbols: g.symbols.where((s) {
              if (_contractSizeFilter == 'all') return true;
              final isMicro = _microRoots.contains(s);
              return _contractSizeFilter == 'micros' ? isMicro : !isMicro;
            }).toList(),
          ),
        )
        .where((g) => g.symbols.isNotEmpty)
        .toList();
    final extraCount = _futuresContractGroups
        .where((g) => !g.core)
        .fold<int>(0, (total, g) => total + g.symbols.length);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<String>(
            key: ValueKey('$keyPrefix-size-filter'),
            segments: const [
              ButtonSegment<String>(
                value: 'micros',
                label: Text('Micros'),
              ),
              ButtonSegment<String>(
                value: 'standards',
                label: Text('Standards'),
              ),
              ButtonSegment<String>(
                value: 'all',
                label: Text('All'),
              ),
            ],
            selected: {_contractSizeFilter},
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              visualDensity: VisualDensity.compact,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              textStyle: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            onSelectionChanged: (selection) {
              setState(() {
                _contractSizeFilter = selection.first;
              });
            },
          ),
        ),
        const SizedBox(height: 6),
        for (final group in visibleGroups) ...[
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 4),
            child: Text(
              group.label.toUpperCase(),
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                fontSize: 10,
              ),
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final symbol in group.symbols)
                Builder(
                  builder: (context) {
                    final matchCount = currentSymbols
                        .where((s) => FuturesEntryGuard.matchesRoot(s, symbol))
                        .length;
                    final isSelected = matchCount > 0;
                    final description = _futureContractDescriptions[symbol];
                    final shortLabel =
                        showShortLabels ? _futureShortLabels[symbol] : null;
                    final baseText =
                        shortLabel != null ? '$symbol · $shortLabel' : symbol;
                    final chipText =
                        matchCount > 1 ? '$baseText ($matchCount)' : baseText;
                    return FilterChip(
                      key: ValueKey('$keyPrefix-chip-$symbol'),
                      tooltip: description != null
                          ? '$symbol: $description'
                          : symbol,
                      label: Text(chipText),
                      selected: isSelected,
                      onSelected: (_) async {
                        _toggleSymbol(symbol);
                        if (autoSave) {
                          await _autoSaveConfig(provider);
                        }
                      },
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      backgroundColor: colorScheme.surfaceContainerLow,
                      selectedColor: colorScheme.primaryContainer,
                      labelStyle: TextStyle(
                        color: isSelected
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.onSurfaceVariant,
                        fontWeight: isSelected ? FontWeight.bold : null,
                      ),
                    );
                  },
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        ActionChip(
          key: ValueKey('$keyPrefix-more-chip'),
          label: Text(
            _showAllSimplifiedContracts
                ? 'Show fewer categories'
                : 'More categories: FX, Rates & Grains (+$extraCount)',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          side: BorderSide(
            color: colorScheme.primary.withValues(alpha: 0.35),
          ),
          onPressed: () {
            setState(() {
              _showAllSimplifiedContracts = !_showAllSimplifiedContracts;
            });
          },
        ),
      ],
    );
  }

  Widget _buildActiveContractsSection({
    required FuturesAutoTradingProvider provider,
    required List<String> currentSymbols,
    required bool autoSave,
    required String keyPrefix,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final overBudget = _overBudgetRoots(currentSymbols);
    final suggestions = overBudget
        .map((r) => FuturesEntryGuard.estimatedContractSize(r)?.micro)
        .whereType<String>()
        .toSet()
        .toList();
    final marginHint = suggestions.isNotEmpty
        ? ' Consider ${suggestions.join(', ')} for lower margin.'
        : '';
    final overlaps = FuturesEntryGuard.findUnderlyingOverlaps(currentSymbols);
    final overlapSummary = overlaps
        .map((o) => '${o.contracts.join(' & ')} (${o.underlying})')
        .join(' · ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (overBudget.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Container(
              key: ValueKey('$keyPrefix-margin-warning-banner'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: colorScheme.tertiaryContainer.withValues(alpha: 0.55),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: colorScheme.onTertiaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${overBudget.join(', ')} may exceed your current Margin Budget or buying power—entries may be skipped at trade time.$marginHint',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onTertiaryContainer,
                            fontSize: 11,
                          ),
                        ),
                        if (suggestions.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          ActionChip(
                            key: ValueKey('$keyPrefix-swap-micros-chip'),
                            avatar: const Icon(Icons.swap_horiz, size: 14),
                            label: Text(
                              'Swap to ${suggestions.join(', ')}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            onPressed: () => _swapOverBudgetToMicros(
                              provider,
                              autoSave: autoSave,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (overlaps.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(
              key: ValueKey('$keyPrefix-overlap-warning-banner'),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color:
                    colorScheme.surfaceContainerHighest.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.layers_outlined,
                    size: 15,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Overlap: $overlapSummary share the same underlying market.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontSize: 11,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),
        Divider(
          height: 1,
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                'ACTIVE CONTRACTS (${currentSymbols.length})',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                  fontSize: 10,
                ),
              ),
            ),
            TextButton(
              key: ValueKey('$keyPrefix-contracts-clear'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                foregroundColor: colorScheme.error,
              ),
              onPressed: () async {
                setState(() => _contractsController.clear());
                if (autoSave) {
                  await _autoSaveConfig(provider);
                } else {
                  _refreshDirtyState();
                }
              },
              child: const Text('Clear'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ...currentSymbols.map((s) {
              final display = s.replaceFirst('/', '').split(':').first;
              final rollTarget = FuturesEntryGuard.suggestRollTarget(display);
              final needsRoll = rollTarget != null;
              return InputChip(
                key: ValueKey('$keyPrefix-active-chip-$display'),
                avatar: needsRoll
                    ? Icon(
                        Icons.schedule_rounded,
                        size: 15,
                        color: Colors.amber.shade700,
                      )
                    : null,
                tooltip: needsRoll
                    ? 'Within 5 days of expiry / First Notice. Tap to roll to $rollTarget.'
                    : null,
                label: Text(
                  needsRoll ? '$display → $rollTarget' : display,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: needsRoll ? Colors.amber.shade800 : null,
                  ),
                ),
                side: needsRoll
                    ? BorderSide(
                        color: Colors.amber.shade700.withValues(alpha: 0.5),
                      )
                    : null,
                onPressed: needsRoll
                    ? () async {
                        final updated = currentSymbols
                            .map((c) => c == s ? rollTarget : c)
                            .toSet()
                            .toList();
                        setState(() {
                          _contractsController.text = updated.join(',');
                        });
                        if (autoSave) {
                          await _autoSaveConfig(provider);
                        } else {
                          _refreshDirtyState();
                        }
                        if (mounted) {
                          ScaffoldMessenger.of(context)
                            ..hideCurrentSnackBar()
                            ..showSnackBar(
                              SnackBar(
                                behavior: SnackBarBehavior.floating,
                                content: Text(
                                  'Rolled $display → $rollTarget.',
                                ),
                              ),
                            );
                        }
                      }
                    : null,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onDeleted: () async {
                  _removeExactSymbol(s);
                  if (autoSave) {
                    await _autoSaveConfig(provider);
                  }
                },
              );
            }),
          ],
        ),
      ],
    );
  }

  Widget _buildSimplifiedContractsCard(FuturesAutoTradingProvider provider) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentSymbols = _contractsController.text
        .split(',')
        .map((s) => s.trim().toUpperCase())
        .where((s) => s.isNotEmpty)
        .toList();
    final isEmpty = currentSymbols.isEmpty;

    return Card(
      key: const ValueKey('futures-simplified-contracts-card'),
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isEmpty
              ? colorScheme.error.withValues(alpha: 0.45)
              : colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.show_chart_rounded,
                  size: 18,
                  color: isEmpty ? colorScheme.error : colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '2. Monitored Contracts',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey(
                      'futures-simplified-contracts-info-button'),
                  tooltip: 'About Monitored Contracts',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: Icon(
                    Icons.info_outline,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                  onPressed: _showMonitoredContractsHelpDialog,
                ),
                const SizedBox(width: 4),
                Semantics(
                  label: isEmpty
                      ? 'No contracts selected, required'
                      : '${currentSymbols.length} ${currentSymbols.length == 1 ? 'contract' : 'contracts'} active',
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isEmpty
                          ? colorScheme.errorContainer
                          : colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      isEmpty ? 'Required' : '${currentSymbols.length} active',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isEmpty
                            ? colorScheme.onErrorContainer
                            : colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              isEmpty
                  ? 'Select at least 1 contract to enable automated trading. Micros (MES, MNQ) use lower margin than standards (ES, NQ).'
                  : 'Tap chips to add or remove contracts. Changes save automatically.',
              style: theme.textTheme.bodySmall?.copyWith(
                color:
                    isEmpty ? colorScheme.error : colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            _buildContractQuickAddWrap(
              provider: provider,
              currentSymbols: currentSymbols,
              autoSave: true,
              keyPrefix: 'futures-simplified-contract',
              showShortLabels: true,
            ),
            if (currentSymbols.isNotEmpty)
              _buildActiveContractsSection(
                provider: provider,
                currentSymbols: currentSymbols,
                autoSave: true,
                keyPrefix: 'futures-simplified',
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInstrumentsSection(FuturesAutoTradingProvider provider) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final currentSymbols = _contractsController.text
        .split(',')
        .map((s) => s.trim().toUpperCase())
        .where((s) => s.isNotEmpty)
        .toList();

    return _buildSection(
      key: _instrumentsKey,
      title: 'Monitored Contracts',
      icon: Icons.show_chart,
      subtitle: Text(
        'Quick-add micros, standards & custom symbols',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Quick Add Popular Futures',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            IconButton(
              key: const ValueKey('futures-quant-contracts-info-button'),
              tooltip: 'About Monitored Contracts',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(
                minWidth: 32,
                minHeight: 32,
              ),
              icon: Icon(
                Icons.info_outline,
                size: 18,
                color: colorScheme.primary,
              ),
              onPressed: _showMonitoredContractsHelpDialog,
            ),
          ],
        ),
        const SizedBox(height: 8),
        _buildContractQuickAddWrap(
          provider: provider,
          currentSymbols: currentSymbols,
          autoSave: false,
          keyPrefix: 'futures-quant-contract',
        ),
        const SizedBox(height: 16),
        _buildNumberField(
          controller: _contractsController,
          label: 'Custom Contract Symbols',
          hint: 'e.g. 1OZJ26, MHGZ25, GCJ26',
          icon: Icons.add_circle_outline,
          helperText: 'Comma-separated symbols to monitor',
          keyboardType: TextInputType.text,
          skipValidation: true,
        ),
        const SizedBox(height: 16),
        if (currentSymbols.isNotEmpty)
          _buildActiveContractsSection(
            provider: provider,
            currentSymbols: currentSymbols,
            autoSave: false,
            keyPrefix: 'futures-quant',
          )
        else
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24),
            width: double.infinity,
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainerLow.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colorScheme.outline.withValues(alpha: 0.1),
                style: BorderStyle.solid,
              ),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.show_chart_outlined,
                  size: 32,
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                ),
                const SizedBox(height: 8),
                Text(
                  'No instruments selected',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                ),
                Text(
                  'Select from quick add or enter custom symbols',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Future<void> _openApprovalsAndHandleGate({int initialTabIndex = 0}) async {
    final category = await Navigator.push<AutoTradeGateCategory>(
      context,
      MaterialPageRoute(
        builder: (context) => FuturesApprovalsWidget(
          user: widget.user,
          userDocRef: widget.userDocRef,
          service: widget.service,
          initialTabIndex: initialTabIndex,
        ),
      ),
    );
    if (!mounted || category == null) return;
    final targetKey = switch (category) {
      AutoTradeGateCategory.signalStrength ||
      AutoTradeGateCategory.consensus =>
        _signalsKey,
      AutoTradeGateCategory.marketHours => _sessionKey,
      AutoTradeGateCategory.cooldown ||
      AutoTradeGateCategory.riskGuard ||
      AutoTradeGateCategory.macroRiskOff ||
      AutoTradeGateCategory.macroBlackout ||
      AutoTradeGateCategory.quoteDeviation ||
      AutoTradeGateCategory.duplicatePosition ||
      AutoTradeGateCategory.emergencyStop =>
        _riskKey,
      _ => _executionKey,
    };
    final focusKey = switch (category) {
      AutoTradeGateCategory.signalStrength => _minStrengthFieldKey,
      AutoTradeGateCategory.cooldown => _cooldownFieldKey,
      AutoTradeGateCategory.macroRiskOff => _macroRiskOffFieldKey,
      AutoTradeGateCategory.macroBlackout => _macroBlackoutFieldKey,
      _ => targetKey,
    };
    setState(() {
      _uiMode = AgenticTradingUiMode.quantPro;
      _autoExpandTargetKey = targetKey;
      _autoExpandNonce++;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future<void>.delayed(const Duration(milliseconds: 280));
      if (!mounted) return;
      final scrollKey = focusKey.currentContext != null ? focusKey : targetKey;
      final ctx = scrollKey.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeInOut,
          alignment: 0.12,
        );
      }
    });
  }

  Widget _buildExecutionSettings() {
    return _buildSection(
      key: _executionKey,
      title: 'Execution Settings',
      icon: Icons.play_circle_outline,
      subtitle: Text(
        'Order qty, interval, quotes, pin & guards',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: _buildNumberField(
                controller: _tradeQuantityController,
                label: 'Order Qty',
                icon: Icons.shopping_cart,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildNumberField(
                controller: _checkIntervalController,
                label: 'Interval (min)',
                icon: Icons.timer,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<PaperQuoteSource>(
          initialValue: _paperQuoteSource,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Paper Quote Source',
            isDense: true,
            border: OutlineInputBorder(),
          ),
          items: const [
            DropdownMenuItem(
              value: PaperQuoteSource.selectedBrokerage,
              child: Text('Active Account (Auto)'),
            ),
            DropdownMenuItem(
              value: PaperQuoteSource.robinhood,
              child: Text('Robinhood'),
            ),
            DropdownMenuItem(
              value: PaperQuoteSource.schwab,
              child: Text('Schwab'),
            ),
            DropdownMenuItem(
              value: PaperQuoteSource.public,
              child: Text('Public.com'),
            ),
          ],
          onChanged: (v) {
            if (v != null) {
              setState(() => _paperQuoteSource = v);
              _refreshDirtyState();
            }
          },
        ),
        const SizedBox(height: 8),
        Builder(builder: (pinCtx) {
          final userStore =
              Provider.of<BrokerageUserStore>(pinCtx, listen: false);
          final pinOptions = <String>{
            '',
            ...userStore.items
                .map((u) => u.source.name)
                .where((name) => name.isNotEmpty),
            if (_liveAccountPin != null && _liveAccountPin!.isNotEmpty)
              _liveAccountPin!,
          }.toList();
          return DropdownButtonFormField<String>(
            initialValue: _liveAccountPin ?? '',
            decoration: const InputDecoration(
              labelText: 'Live Account Pin',
              prefixIcon: Icon(Icons.pin_outlined),
              border: OutlineInputBorder(),
              isDense: true,
            ),
            items: pinOptions
                .map(
                  (val) => DropdownMenuItem<String>(
                    value: val,
                    child: Text(
                      val.isEmpty ? 'Active Account (Auto)' : val.toUpperCase(),
                    ),
                  ),
                )
                .toList(),
            onChanged: (v) {
              setState(() {
                _liveAccountPin = (v == null || v.isEmpty) ? null : v;
              });
              _refreshDirtyState();
            },
          );
        }),
        const SizedBox(height: 8),
        _buildSwitchListTile(
          'Auto-Demote to Paper on Drift',
          'Revert live trading to Paper if drawdown breaches 2σ',
          _autoDemoteToPaperOnDrift,
          (value) {
            setState(() => _autoDemoteToPaperOnDrift = value);
            _refreshDirtyState();
          },
          icon: Icons.health_and_safety_outlined,
        ),
        _buildSwitchListTile(
          'Skip RiskGuard (Expert)',
          'Bypass advanced sector and correlation risk checks',
          _skipRiskGuard,
          (value) => setState(() => _skipRiskGuard = value),
          icon: Icons.security_outlined,
        ),
        _buildSwitchListTile(
          'Multi-Interval Analysis',
          'Require signals on multiple timeframes for entry/exit confirmation',
          _multiIntervalAnalysis,
          (value) => setState(() => _multiIntervalAnalysis = value),
          icon: Icons.graphic_eq_outlined,
        ),
      ],
    );
  }

  Widget _buildRiskManagement(FuturesAutoTradingProvider provider) {
    return _buildSection(
      key: _riskKey,
      title: 'Risk Management',
      icon: Icons.security,
      subtitle: Text(
        'Caps, margin budget & macro event protection',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: _buildNumberField(
                controller: _maxContractsController,
                label: 'Max Qty',
                icon: Icons.layers,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              key: _cooldownFieldKey,
              child: _buildNumberField(
                controller: _cooldownController,
                label: 'Cooldown (m)',
                icon: Icons.update,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildMarginBudgetCard(provider),
        const SizedBox(height: 16),
        _buildNumberField(
          controller: _maxDailyLossController,
          label: 'Max Daily Loss (\$)',
          icon: Icons.trending_down,
          helperText: 'Auto-disable when daily realized/unrealized loss hit',
        ),
        const SizedBox(height: 16),
        const Divider(height: 1),
        const SizedBox(height: 12),
        Text(
          'Macro & Event Protection',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 8),
        Wrap(
          key: _macroRiskOffFieldKey,
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final policy in MacroRiskOffPolicy.values)
              ChoiceChip(
                label: Text(policy.label),
                selected: _macroRiskOffPolicy == policy,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                onSelected: (_) {
                  setState(() => _macroRiskOffPolicy = policy);
                  _refreshDirtyState();
                },
              ),
          ],
        ),
        if (_macroRiskOffPolicy == MacroRiskOffPolicy.reduceSize) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Expanded(child: Text('Risk-Off Size Reduction')),
              Text('${(_riskOffSizeReduction * 100).round()}%'),
            ],
          ),
          Slider(
            value: _riskOffSizeReduction.clamp(0.1, 0.9),
            min: 0.1,
            max: 0.9,
            divisions: 8,
            onChanged: (v) {
              setState(() => _riskOffSizeReduction = v);
              _refreshDirtyState();
            },
          ),
        ],
        KeyedSubtree(
          key: _macroBlackoutFieldKey,
          child: _buildSwitchListTile(
            'Macro Event Blackout',
            'Pause entries -${_macroPreEventMinutes}m / +${_macroPostEventMinutes}m around CPI, FOMC, NFP',
            _macroEventBlackoutEnabled,
            (value) {
              setState(() => _macroEventBlackoutEnabled = value);
              _refreshDirtyState();
            },
            icon: Icons.event_busy_outlined,
          ),
        ),
      ],
    );
  }

  Widget _buildExitStrategies() {
    return _buildSection(
      title: 'Exit Strategies',
      icon: Icons.logout,
      subtitle: Text(
        'Stop-loss, take-profit, trailing & ATR scale-outs',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: _buildNumberField(
                controller: _stopLossController,
                label: 'Stop Loss',
                icon: Icons.keyboard_arrow_down,
                suffixText: '%',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildNumberField(
                controller: _takeProfitController,
                label: 'Take Profit',
                icon: Icons.keyboard_arrow_up,
                suffixText: '%',
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildSwitchListTile(
          'Trailing Stop Loss',
          'Dynamically adjust stop price as position moves in profit',
          _trailingStopEnabled,
          (value) => setState(() => _trailingStopEnabled = value),
          extraContent: _buildNumberField(
            controller: _trailingStopAtrController,
            label: 'Trailing Distance (ATR x)',
            icon: Icons.linear_scale,
            suffixText: 'x ATR',
          ),
        ),
        const SizedBox(height: 12),
        const Divider(height: 1),
        const SizedBox(height: 12),
        Text(
          'Dynamic ATR Stops & Partial Exits',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
        const SizedBox(height: 8),
        _buildSwitchListTile(
          'Dynamic ATR TP/SL',
          'SL ${_atrStopMultiplier.toStringAsFixed(1)}× ATR · TP ${_atrProfitMultiplier.toStringAsFixed(1)}× ATR',
          _dynamicAtrStopsEnabled,
          (value) {
            setState(() => _dynamicAtrStopsEnabled = value);
            _refreshDirtyState();
          },
          icon: Icons.auto_graph_outlined,
        ),
        if (_dynamicAtrStopsEnabled) ...[
          Row(
            children: [
              Expanded(
                child: Text('Stop: ${_atrStopMultiplier.toStringAsFixed(1)}×'),
              ),
              Expanded(
                flex: 2,
                child: Slider(
                  value: _atrStopMultiplier.clamp(0.5, 5.0),
                  min: 0.5,
                  max: 5.0,
                  divisions: 9,
                  onChanged: (v) {
                    setState(() => _atrStopMultiplier = v);
                    _refreshDirtyState();
                  },
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child:
                    Text('Target: ${_atrProfitMultiplier.toStringAsFixed(1)}×'),
              ),
              Expanded(
                flex: 2,
                child: Slider(
                  value: _atrProfitMultiplier.clamp(0.5, 10.0),
                  min: 0.5,
                  max: 10.0,
                  divisions: 19,
                  onChanged: (v) {
                    setState(() => _atrProfitMultiplier = v);
                    _refreshDirtyState();
                  },
                ),
              ),
            ],
          ),
        ],
        _buildSwitchListTile(
          'Partial Exits (Scale-Out)',
          _exitStages.isEmpty
              ? 'Adds default 50% / 50% exit stages'
              : '${_exitStages.length} staged exit${_exitStages.length == 1 ? '' : 's'} active',
          _enablePartialExits,
          (value) {
            setState(() {
              _enablePartialExits = value;
              if (value && _exitStages.isEmpty) {
                _exitStages = [
                  ExitStage(profitTargetPercent: 2.0, quantityPercent: 50),
                  ExitStage(profitTargetPercent: 4.0, quantityPercent: 50),
                ];
              }
            });
            _refreshDirtyState();
          },
          icon: Icons.call_split_outlined,
        ),
      ],
    );
  }

  Widget _buildSessionRules() {
    return _buildSection(
      key: _sessionKey,
      title: 'Session Rules',
      icon: Icons.event_available,
      subtitle: Text(
        'Trading windows, overnight & weekend holds',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        _buildSwitchListTile(
          'Enforce Trading Window',
          'Only trade during specific hours',
          _enforceWindow,
          (value) => setState(() => _enforceWindow = value),
          icon: Icons.access_time,
          extraContent: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _buildNumberField(
                      controller: _windowStartController,
                      label: 'Start (HH:mm)',
                      hint: '09:30',
                      icon: Icons.login,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildNumberField(
                      controller: _windowEndController,
                      label: 'End (HH:mm)',
                      hint: '16:00',
                      icon: Icons.logout,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildSwitchListTile(
                'Auto-Exit Before Close',
                'Automatically close all positions X minutes before session end',
                _autoExitEnabled,
                (value) => setState(() => _autoExitEnabled = value),
                extraContent: _buildNumberField(
                  controller: _autoExitBufferController,
                  label: 'Exit Buffer (min)',
                  icon: Icons.timer_outlined,
                  suffixText: 'min',
                ),
              ),
            ],
          ),
        ),
        _buildSwitchListTile(
          'Allow Overnight Hold',
          'Keep positions open after market close',
          _allowOvernight,
          (value) => setState(() => _allowOvernight = value),
          icon: Icons.nights_stay,
        ),
        _buildSwitchListTile(
          'Allow Weekend Trading',
          'Execute trades on Saturdays and Sundays',
          _allowWeekend,
          (value) => setState(() => _allowWeekend = value),
          icon: Icons.weekend,
        ),
        _buildSwitchListTile(
          'Contract Rollover Support',
          'Automatically switch to front-month contract and migrate logic',
          _allowContractRollover,
          (value) => setState(() => _allowContractRollover = value),
          icon: Icons.calendar_today,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.grid_on_outlined, size: 18),
          title: const Text(
            'Signal Collinearity Heatmap',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: const Text(
            'Check overlapping factor clusters across indicators',
            style: TextStyle(fontSize: 11),
          ),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: () {
            final provider = Provider.of<FuturesAutoTradingProvider>(
              context,
              listen: false,
            );
            FactorCollinearityHeatmapWidget.showSheet(
              context,
              enabledIndicators:
                  provider.config.strategyConfig.enabledIndicators,
              symbol: provider.config.strategyConfig.marketIndexSymbol,
            );
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.public_outlined, size: 18),
          title: const Text(
            'Macro Regime Assessment',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: Builder(
            builder: (ctx) {
              final cached = Provider.of<FuturesAutoTradingProvider>(ctx)
                  .cachedMacroAssessment;
              final status = cached?['regime'] ?? cached?['status'];
              return Text(
                status != null
                    ? 'Cached regime: $status (tap to refresh)'
                    : 'Tap to fetch live macro regime assessment',
                style: const TextStyle(fontSize: 11),
              );
            },
          ),
          trailing: const Icon(Icons.refresh, size: 18),
          onTap: () async {
            final provider = Provider.of<FuturesAutoTradingProvider>(
              context,
              listen: false,
            );
            final messenger = ScaffoldMessenger.of(context);
            await provider.loadCachedMacroAssessment();
            final data = await provider.fetchMacroAssessment();
            if (!mounted) return;
            messenger.showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text(
                  data != null
                      ? 'Macro assessment updated (${data['regime'] ?? data['status'] ?? 'OK'})'
                      : 'Unable to refresh macro assessment.',
                ),
              ),
            );
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.analytics_outlined, size: 18),
          title: const Text(
            'Execution Drift Audit',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: Builder(
            builder: (ctx) {
              final report = Provider.of<FuturesAutoTradingProvider>(ctx)
                  .latestDriftReport;
              return Text(
                report != null
                    ? '${report.statusLabel} (Δ win ${report.winRateDeltaPercent.toStringAsFixed(1)}%)'
                    : 'Compare realized fills vs baseline thresholds',
                style: const TextStyle(fontSize: 11),
              );
            },
          ),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: () async {
            final provider = Provider.of<FuturesAutoTradingProvider>(
              context,
              listen: false,
            );
            final messenger = ScaffoldMessenger.of(context);
            final report = await provider.evaluateDriftAndAutoDemote(
              baseline: const DriftBaselineMetrics(
                label: 'Futures Baseline',
                winRatePercent: 55.0,
                profitFactor: 1.4,
                maxDrawdownPercent: 10.0,
              ),
              userDocRef: widget.userDocRef,
            );
            if (!mounted) return;
            messenger.showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text(
                  report != null
                      ? 'Drift check: ${report.statusLabel} '
                          '(${report.realized.completedTrades} closed trades)'
                      : 'No closed futures trades to evaluate yet.',
                ),
              ),
            );
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.summarize_outlined, size: 18),
          title: const Text(
            'Daily Summary & Exit Status',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: const Text(
            'Log summary & inspect last session-close exit record',
            style: TextStyle(fontSize: 11),
          ),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: () async {
            final provider = Provider.of<FuturesAutoTradingProvider>(
              context,
              listen: false,
            );
            final messenger = ScaffoldMessenger.of(context);
            await provider.sendDailySummary(widget.userDocRef);
            final latest = await provider.loadLatestSessionCloseExitStatus(
              widget.userDocRef,
            );
            if (!mounted) return;
            final statusText = latest?['status']?.toString() ?? 'none recorded';
            messenger.showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                content: Text(
                  'Summary logged · Last session-close exit: $statusText',
                ),
              ),
            );
          },
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.history_toggle_off, size: 18),
          title: const Text(
            'Background Activity & Journal',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: const Text(
            'Inspect on-device execution & audit records',
            style: TextStyle(fontSize: 11),
          ),
          trailing: const Icon(Icons.chevron_right, size: 18),
          onTap: _showBackgroundDiagnosticsSheet,
        ),
      ],
    );
  }

  Future<void> _showBackgroundDiagnosticsSheet() async {
    final entries =
        await AgenticTradingRunJournal.recent(trigger: 'foreground', limit: 25);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Background Activity & Run Journal',
                style: Theme.of(sheetCtx).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 4),
              Text(
                'On-device cycle and execution audit records',
                style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(sheetCtx).colorScheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 12),
              if (entries.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: Text('No local journal events recorded yet.'),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, index) {
                      final entry = entries[index];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(entry['event']?.toString() ?? 'event'),
                        subtitle: Text(
                          [
                            if (entry['reason'] != null)
                              entry['reason'].toString(),
                            if (entry['at'] != null) entry['at'].toString(),
                          ].join(' • '),
                        ),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildNotificationSettings() {
    return _buildSection(
      title: 'Notifications',
      icon: Icons.notifications_outlined,
      subtitle: Text(
        'Alerts for entries, exits & daily summary',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        _buildSwitchListTile(
          'Entry Signals',
          'Notify when a futures entry order is placed or queued',
          _notifyOnBuy,
          (v) {
            setState(() => _notifyOnBuy = v);
            _refreshDirtyState();
          },
          icon: Icons.trending_up,
        ),
        _buildSwitchListTile(
          'Take-Profit Exits',
          'Notify when a position hits a profit target',
          _notifyOnTakeProfit,
          (v) {
            setState(() => _notifyOnTakeProfit = v);
            _refreshDirtyState();
          },
          icon: Icons.check_circle_outline,
        ),
        _buildSwitchListTile(
          'Stop-Loss Exits',
          'Notify when a protective stop-loss triggers',
          _notifyOnStopLoss,
          (v) {
            setState(() => _notifyOnStopLoss = v);
            _refreshDirtyState();
          },
          icon: Icons.shield_outlined,
        ),
        _buildSwitchListTile(
          'Daily Summary',
          'Send a daily summary of futures auto-trading activity',
          _notifyDailySummary,
          (v) {
            setState(() => _notifyDailySummary = v);
            _refreshDirtyState();
          },
          icon: Icons.summarize_outlined,
        ),
      ],
    );
  }

  Widget _buildMarginBudgetCard(FuturesAutoTradingProvider provider) {
    final accountStore = Provider.of<AccountStore>(context, listen: false);
    final paperStore = Provider.of<PaperTradingStore>(context, listen: false);
    final avail = _paperTradingMode
        ? paperStore.cashBalance
        : (accountStore.items.isNotEmpty
            ? (accountStore.items.first.buyingPower ?? 0.0)
            : 0.0);
    final selectedContracts = _contractsController.text
        .split(',')
        .map((s) => s.trim().toUpperCase())
        .where((s) => s.isNotEmpty)
        .toList();
    return FuturesMarginBudgetCard(
      title: _uiMode == AgenticTradingUiMode.simplified
          ? '3. Margin Budget'
          : 'Margin Budget',
      availableBuyingPower: avail,
      maxNotional: double.tryParse(_maxNotionalController.text) ?? 250000.0,
      maxContracts: int.tryParse(_maxContractsController.text) ?? 3,
      showBalances: accountStore.showBalances,
      selectedContracts: selectedContracts,
      onSwapToMicros: () => _swapOverBudgetToMicros(
        provider,
        autoSave: _uiMode == AgenticTradingUiMode.simplified,
      ),
      onMaxNotionalChanged: (value) {
        setState(() {
          _maxNotionalController.text = value.round().toString();
        });
        _refreshDirtyState();
      },
      onMaxNotionalChangeEnd: (value) async {
        setState(() {
          _maxNotionalController.text = value.round().toString();
        });
        await _autoSaveConfig(provider);
      },
    );
  }

  Widget _buildBacktestingCard() {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return _buildSection(
      title: 'Backtesting',
      icon: Icons.history_edu_rounded,
      subtitle: Text(
        'Test strategy parameters on historical data',
        style: TextStyle(
          fontSize: 12,
          color: colorScheme.onSurfaceVariant,
        ),
      ),
      children: [
        Text(
          'Test your current futures configuration against historical data to verify strategy performance.',
          style: TextStyle(fontSize: 13, color: colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: OutlinedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const FuturesSignalsPage(),
              ),
            ),
            icon: const Icon(Icons.candlestick_chart_outlined, size: 20),
            label: const Text('View Futures Signals'),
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
            onPressed: () async {
              final fConfig = _buildConfig();
              final fs = fConfig.strategyConfig;
              final brokerageUserStore =
                  Provider.of<BrokerageUserStore>(context, listen: false);
              final brokerageUser = brokerageUserStore.items.isNotEmpty
                  ? brokerageUserStore
                      .items[brokerageUserStore.currentUserIndex]
                  : null;
              final firstId =
                  fs.contractIds.isNotEmpty ? fs.contractIds.first : null;
              Map<String, dynamic>? overrides;
              double? multiplier;
              if (firstId != null &&
                  brokerageUser != null &&
                  widget.service != null) {
                try {
                  var resolvedId = firstId;
                  try {
                    final contract = await widget.service!
                        .getFuturesContractBySymbol(brokerageUser, firstId);
                    final cid = contract?['id']?.toString();
                    if (cid != null && cid.isNotEmpty) {
                      resolvedId = cid;
                    }
                    final rawMult = double.tryParse(
                        contract?['multiplier']?.toString() ?? '');
                    if (rawMult != null && rawMult > 0) {
                      multiplier = rawMult;
                    }
                  } catch (_) {
                    // Fallback to using firstId directly if it's already a UUID.
                  }
                  final span = (fs.interval == '1d' || fs.interval == '1wk')
                      ? ChartDateSpan.year
                      : (fs.interval == '1h'
                          ? ChartDateSpan.month
                          : ChartDateSpan.day);
                  final rhHist = await widget.service!.getFuturesHistoricals(
                    brokerageUser,
                    resolvedId,
                    chartDateSpanFilter: span,
                  );
                  final payload =
                      FuturesAutoTradingProvider.buildHistoricalsCachePayload(
                    rhHist,
                  );
                  if (payload != null) {
                    overrides = {firstId: payload};
                  }
                } catch (_) {
                  // Best-effort override; backend falls back to market-data.
                }
                if (multiplier == null) {
                  final cleanRoot = firstId.toUpperCase().replaceAll('/', '');
                  if (cleanRoot.startsWith('MES')) {
                    multiplier = 5;
                  } else if (cleanRoot.startsWith('MNQ')) {
                    multiplier = 2;
                  } else if (cleanRoot.startsWith('MYM')) {
                    multiplier = 0.5;
                  } else if (cleanRoot.startsWith('M2K')) {
                    multiplier = 5;
                  } else if (cleanRoot.startsWith('MCL')) {
                    multiplier = 100;
                  } else if (cleanRoot.startsWith('MGC')) {
                    multiplier = 10;
                  } else if (cleanRoot.startsWith('1OZ')) {
                    multiplier = 1;
                  } else if (cleanRoot.startsWith('SIL')) {
                    multiplier = 1000;
                  } else if (cleanRoot.startsWith('MHG')) {
                    multiplier = 2500;
                  } else if (cleanRoot.startsWith('ES')) {
                    multiplier = 50;
                  } else if (cleanRoot.startsWith('NQ')) {
                    multiplier = 20;
                  }
                }
              }
              final prefilled = AgenticTradingConfig(
                paperTradingMode: fConfig.paperTradingMode,
                requireApproval: fConfig.requireApproval,
                checkIntervalMinutes: fConfig.checkIntervalMinutes,
                autoTradeCooldownMinutes: fConfig.autoTradeCooldownMinutes,
                strategyConfig: TradeStrategyConfig(
                  interval: fs.interval,
                  enabledIndicators:
                      Map<String, bool>.from(fs.enabledIndicators),
                  tradeQuantity: fs.tradeQuantity,
                  takeProfitPercent: fs.takeProfitPct,
                  stopLossPercent: fs.stopLossPct,
                  trailingStopEnabled: fs.trailingStopEnabled,
                  rsiPeriod: fs.rsiPeriod,
                  rocPeriod: fs.rocPeriod,
                  smaPeriodFast: fs.smaPeriodFast,
                  smaPeriodSlow: fs.smaPeriodSlow,
                  marketIndexSymbol: fs.marketIndexSymbol,
                  minSignalStrength: fs.minSignalStrength,
                  requireAllIndicatorsGreen: fs.requireAllIndicatorsGreen,
                  symbolFilter: List<String>.from(fs.contractIds),
                ),
              );
              if (!mounted) return;
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => BacktestingWidget(
                    user: widget.user,
                    userDocRef: widget.userDocRef,
                    brokerageUser: brokerageUser,
                    service: widget.service,
                    prefilledSymbol: firstId,
                    prefilledConfig: prefilled,
                    prefilledMarketDataOverrides: overrides,
                    prefilledContractMultiplier: multiplier,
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
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const FuturesTradingPerformanceWidget(),
              ),
            ),
            icon: const Icon(Icons.bar_chart, size: 16),
            label: const Text('Review Trade Performance'),
          ),
        ),
      ],
    );
  }

  Widget _buildPendingOrders(FuturesAutoTradingProvider provider) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    if (provider.pendingOrders.isEmpty) {
      return Card(
        elevation: 0,
        margin: const EdgeInsets.only(bottom: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
        child: ListTile(
          dense: true,
          leading: Icon(
            Icons.history,
            size: 18,
            color: colorScheme.onSurfaceVariant,
          ),
          title: const Text(
            'Futures Audit Log',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: Builder(
            builder: (context) {
              final isDemoMode = widget.service is DemoService;
              final skipSummary = AutoTradeGateAuditService.summarize(
                isDemoMode
                    ? AutoTradeGateAuditService.futuresDemoDecisions()
                    : provider.gateDecisions,
                window: AutoTradeAuditWindow.last7d,
                paperModeFilter:
                    isDemoMode ? null : provider.config.paperTradingMode,
              );
              final text = skipSummary.blockedCount > 0
                  ? '${skipSummary.blockedCount} skipped'
                      '${skipSummary.topBlocker != null ? ' (Top: ${skipSummary.topBlocker!.shortLabel})' : ''}'
                      ' · Review proposals & history'
                  : 'Review proposals, executions & skipped cycles';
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
          onTap: () => _openApprovalsAndHandleGate(initialTabIndex: 1),
        ),
      );
    }

    final sortedOrders = List<Map<String, dynamic>>.from(provider.pendingOrders)
      ..sort((a, b) {
        final tA = DateTime.tryParse(a['timestamp']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        final tB = DateTime.tryParse(b['timestamp']?.toString() ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0);
        return tB.compareTo(tA);
      });
    final latestOrder = sortedOrders.first;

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
                '${sortedOrders.length}',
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
              label: const Text(
                'All & History',
                style: TextStyle(fontSize: 12),
              ),
              onPressed: () => _openApprovalsAndHandleGate(),
            ),
          ],
        ),
        const SizedBox(height: 6),
        if (provider.emergencyStopActivated)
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
        FuturesPendingOrderCard(
          order: latestOrder,
          defaultPaperMode: _paperTradingMode,
          emergencyStopActive: provider.emergencyStopActivated,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => FuturesProposalDetailWidget(
                order: latestOrder,
                userDocRef: widget.userDocRef,
                service: widget.service,
                isPending: true,
                defaultPaperMode: _paperTradingMode,
              ),
            ),
          ),
          onReject: () =>
              provider.rejectPendingOrder(latestOrder, widget.userDocRef),
          onApprove: () => provider.approvePendingOrder(
            order: latestOrder,
            context: context,
            brokerageService: widget.service,
            userDocRef: widget.userDocRef,
          ),
        ),
        if (sortedOrders.length > 1)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () => _openApprovalsAndHandleGate(),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
              ),
              child: Text(
                '+ ${sortedOrders.length - 1} more pending →',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _buildSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
    bool initiallyExpanded = false,
    Widget? subtitle,
    Key? key,
  }) {
    final colorScheme = Theme.of(context).colorScheme;

    return Card(
      key: key,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outline.withValues(alpha: 0.1)),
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
          key: (key != null && key == _autoExpandTargetKey)
              ? ValueKey('expand_${title}_$_autoExpandNonce')
              : null,
          initiallyExpanded:
              initiallyExpanded || (key != null && key == _autoExpandTargetKey),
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

  IconData _getTemplateIcon(String id) {
    switch (id) {
      case 'balanced':
        return Icons.balance;
      case 'aggressive':
        return Icons.rocket_launch;
      case 'conservative':
        return Icons.shield;
      case 'scalping':
        return Icons.bolt;
      case 'day_trading':
        return Icons.wb_sunny;
      default:
        return Icons.settings_suggest;
    }
  }
}

class _TradingDot extends StatefulWidget {
  const _TradingDot();

  @override
  State<_TradingDot> createState() => _TradingDotState();
}

class _TradingDotState extends State<_TradingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
        duration: const Duration(milliseconds: 1500), vsync: this)
      ..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.3, end: 1.0).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _animation,
      child: Container(
        width: 12,
        height: 12,
        decoration: const BoxDecoration(
          color: Colors.green,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
