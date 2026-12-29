import 'dart:convert';
import 'dart:math' as dart_math;
import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:robinhood_options_mobile/model/trade_strategies.dart';
import 'package:share_plus/share_plus.dart';
import 'package:csv/csv.dart';
import 'package:community_charts_flutter/community_charts_flutter.dart'
    as charts;
import 'package:robinhood_options_mobile/model/agentic_trading_config.dart';
import 'package:robinhood_options_mobile/model/custom_indicator_config.dart';
import 'package:robinhood_options_mobile/model/backtesting_provider.dart';
import 'package:robinhood_options_mobile/model/backtesting_models.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/widgets/chart_time_series_widget.dart';
import 'package:robinhood_options_mobile/widgets/custom_indicator_page.dart';
import 'package:robinhood_options_mobile/services/strategy_portfolio_blender_service.dart';
import 'package:robinhood_options_mobile/widgets/shared/strategy_portfolio_blender_card.dart';
import 'package:robinhood_options_mobile/widgets/shared/entry_strategies_widget.dart';
import 'package:robinhood_options_mobile/widgets/shared/exit_strategies_widget.dart';
import 'package:robinhood_options_mobile/widgets/shared/strategy_list_widget.dart';
import 'package:robinhood_options_mobile/widgets/shared/regime_gate_calibration_card.dart';
import 'package:robinhood_options_mobile/widgets/shared/strategy_details_bottom_sheet.dart';
import 'package:robinhood_options_mobile/widgets/backtest_optimization_tab.dart';
import 'package:robinhood_options_mobile/widgets/portfolio/analytics/regime_attribution_card.dart';

import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/main.dart';
import 'package:robinhood_options_mobile/widgets/trade_signals_page.dart';

/// Main backtesting interface widget
part 'backtest/backtest_result_page.dart';

class BacktestingWidget extends StatefulWidget {
  final User? user;
  final DocumentReference<User>? userDocRef;
  final BrokerageUser? brokerageUser;
  final IBrokerageService? service;
  final String? prefilledSymbol;
  final AgenticTradingConfig? prefilledConfig;
  final TradeStrategyConfig? prefilledStrategyConfig;
  final Map<String, dynamic>? prefilledMarketDataOverrides;
  final double? prefilledContractMultiplier;

  const BacktestingWidget(
      {super.key,
      this.user,
      this.userDocRef,
      this.brokerageUser,
      this.service,
      this.prefilledSymbol,
      this.prefilledConfig,
      this.prefilledStrategyConfig,
      this.prefilledMarketDataOverrides,
      this.prefilledContractMultiplier});

  @override
  State<BacktestingWidget> createState() => _BacktestingWidgetState();
}

class _BacktestingWidgetState extends State<BacktestingWidget>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final GlobalKey<BacktestRunTabState> _runTabKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);

    // Initialize provider
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<BacktestingProvider>(context, listen: false);
      provider.initialize(widget.userDocRef);
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Backtesting'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.play_arrow), text: 'Run'),
            Tab(icon: Icon(Icons.history), text: 'History'),
            Tab(icon: Icon(Icons.bookmark), text: 'Templates'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          BacktestRunTab(
            key: _runTabKey,
            user: widget.user,
            userDocRef: widget.userDocRef,
            brokerageUser: widget.brokerageUser,
            service: widget.service,
            tabController: _tabController,
            prefilledSymbol: widget.prefilledSymbol,
            prefilledConfig: widget.prefilledConfig,
            prefilledStrategyConfig: widget.prefilledStrategyConfig,
            prefilledMarketDataOverrides: widget.prefilledMarketDataOverrides,
            prefilledContractMultiplier: widget.prefilledContractMultiplier,
          ),
          _BacktestHistoryTab(
            user: widget.user,
            userDocRef: widget.userDocRef,
            brokerageUser: widget.brokerageUser,
            service: widget.service,
            runTabKey: _runTabKey,
            tabController: _tabController,
          ),
          _BacktestTemplatesTab(
            tabController: _tabController,
            runTabKey: _runTabKey,
            user: widget.user,
            userDocRef: widget.userDocRef,
            brokerageUser: widget.brokerageUser,
            service: widget.service,
          ),
        ],
      ),
    );
  }
}

/// Tab for running new backtests
class BacktestRunTab extends StatefulWidget {
  final User? user;
  final DocumentReference<User>? userDocRef;
  final BrokerageUser? brokerageUser;
  final IBrokerageService? service;
  final TabController? tabController;
  final String? prefilledSymbol;
  final AgenticTradingConfig? prefilledConfig;
  final TradeStrategyConfig? prefilledStrategyConfig;
  final Map<String, dynamic>? prefilledMarketDataOverrides;
  final double? prefilledContractMultiplier;

  const BacktestRunTab({
    super.key,
    this.user,
    this.userDocRef,
    this.brokerageUser,
    this.service,
    this.tabController,
    this.prefilledSymbol,
    this.prefilledConfig,
    this.prefilledStrategyConfig,
    this.prefilledMarketDataOverrides,
    this.prefilledContractMultiplier,
  });

  @override
  State<BacktestRunTab> createState() => BacktestRunTabState();
}

class BacktestRunTabState extends State<BacktestRunTab> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _symbolController;
  final _initialCapitalController = TextEditingController(text: '10000');
  final _tradeQuantityController = TextEditingController(text: '1');
  final _commissionPerOrderController = TextEditingController(text: '0');
  final _commissionPerShareController = TextEditingController(text: '0');
  final _slippageBpsController = TextEditingController(text: '0');
  bool _nextBarOpenFill = false;
  bool _intraBarStopsEnabled = false;
  final _takeProfitController = TextEditingController(text: '10');
  final _stopLossController = TextEditingController(text: '5');
  final _trailingStopController = TextEditingController(text: '5');
  final _rsiPeriodController = TextEditingController(text: '14');
  final _rocPeriodController = TextEditingController(text: '9');
  final _smaFastController = TextEditingController(text: '10');
  final _smaSlowController = TextEditingController(text: '30');
  final _marketIndexController = TextEditingController(text: 'SPY');

  // Advanced Settings
  final _minSignalStrengthController = TextEditingController(text: '50');
  final _timeBasedExitController = TextEditingController(text: '120');
  final _marketCloseExitController = TextEditingController(text: '15');
  final _riskPerTradeController = TextEditingController(text: '1.0');
  final _atrMultiplierController = TextEditingController(text: '2.0');
  final _maxPositionSizeController = TextEditingController(text: '100');
  final _maxPortfolioConcentrationController =
      TextEditingController(text: '50');
  final _totalCapitalBudgetPercentController =
      TextEditingController(text: '50');
  final _dailyTradeLimitController = TextEditingController(text: '5');
  final _rsiExitThresholdController = TextEditingController(text: '70');
  final _signalStrengthExitThresholdController =
      TextEditingController(text: '30');
  final _gexExitThresholdController = TextEditingController(text: '0');

  // 5-Tier Sequential Exit Stop Priority Queue
  final _trailingPeakStopPercentController = TextEditingController(text: '20');
  final _minDteStopDaysController = TextEditingController(text: '14');
  final _stalledSessionsStopLimitController = TextEditingController(text: '10');
  final _catastrophicStopPercentController = TextEditingController(text: '50');

  // Volatility-Adaptive Dynamic ATR Stops & Profit Ratchet
  final _atrStopMultiplierController = TextEditingController(text: '1.5');
  final _atrProfitMultiplierController = TextEditingController(text: '3.0');

  DateTime _startDate = DateTime.now().subtract(const Duration(days: 365));
  DateTime _endDate = DateTime.now();
  String _interval = '1d';
  bool _trailingStopEnabled = false;

  TradeStrategyTemplate? _loadedTemplate;

  // Advanced State
  bool _requireAllIndicatorsGreen = false;
  bool _timeBasedExitEnabled = false;
  bool _marketCloseExitEnabled = false;
  bool _enablePartialExits = false;
  bool _enableDynamicPositionSizing = true;
  bool _rsiExitEnabled = false;
  bool _signalStrengthExitEnabled = false;
  bool _gexExitEnabled = false;
  bool _enableGexGammaFlipGate = false;
  bool _enableSmartMoneyGate = false;
  bool _enableEarningsBlackoutGate = false;
  bool _enableGexStructuralStops = false;
  bool _enableTrailingPeakStop = false;
  bool _enableTimeThetaStop = false;
  bool _enableMacroRegimeStop = false;
  bool _enableCatastrophicStop = false;
  bool _dynamicAtrStopsEnabled = false;
  bool _atrRatchetEnabled = true;
  List<ExitStage> _exitStages = [];
  List<CustomIndicatorConfig> _customIndicators = [];

  final Map<String, bool> _enabledIndicators = {
    'priceMovement': false,
    'momentum': false,
    'marketDirection': false,
    'volume': false,
    'macd': false,
    'bollingerBands': false,
    'stochastic': false,
    'atr': false,
    'obv': false,
    'vwap': false,
    'adx': false,
    'williamsR': false,
    'ichimoku': false,
    'cci': false,
    'parabolicSar': false,
    'roc': false,
    'chaikinMoneyFlow': false,
    'fibonacciRetracements': false,
    'pivotPoints': false,
    'gammaExposure': false,
  };
  final Map<String, String> _indicatorReasons = {};

  @override
  void initState() {
    super.initState();
    _symbolController = TextEditingController(
      text: widget.prefilledSymbol ?? 'SPY',
    );

    if (widget.prefilledConfig != null) {
      final config = widget.prefilledConfig!;
      if (config.strategyConfig.initialCapital != null) {
        _initialCapitalController.text =
            config.strategyConfig.initialCapital.toString();
      }
      _tradeQuantityController.text =
          config.strategyConfig.tradeQuantity.toString();
      _takeProfitController.text =
          config.strategyConfig.takeProfitPercent.toString();
      _stopLossController.text =
          config.strategyConfig.stopLossPercent.toString();
      _trailingStopEnabled = config.strategyConfig.trailingStopEnabled;
      _trailingStopController.text =
          config.strategyConfig.trailingStopPercent.toString();
      _rocPeriodController.text = config.strategyConfig.rocPeriod.toString();
      _rsiPeriodController.text = config.strategyConfig.rsiPeriod.toString();
      _smaFastController.text = config.strategyConfig.smaPeriodFast.toString();
      _smaSlowController.text = config.strategyConfig.smaPeriodSlow.toString();
      _marketIndexController.text = config.strategyConfig.marketIndexSymbol;
      _enabledIndicators.addAll(config.strategyConfig.enabledIndicators);
      _indicatorReasons.addAll(config.strategyConfig.indicatorReasons);

      // Advanced Init
      _minSignalStrengthController.text =
          config.strategyConfig.minSignalStrength.toString();
      _requireAllIndicatorsGreen =
          config.strategyConfig.requireAllIndicatorsGreen;
      _timeBasedExitEnabled = config.strategyConfig.timeBasedExitEnabled;
      _timeBasedExitController.text =
          config.strategyConfig.timeBasedExitMinutes.toString();
      _marketCloseExitEnabled = config.strategyConfig.marketCloseExitEnabled;
      _marketCloseExitController.text =
          config.strategyConfig.marketCloseExitMinutes.toString();
      _enablePartialExits = config.strategyConfig.enablePartialExits;
      _enableDynamicPositionSizing =
          config.strategyConfig.enableDynamicPositionSizing;
      _riskPerTradeController.text =
          (config.strategyConfig.riskPerTrade * 100).toString();
      _atrMultiplierController.text =
          config.strategyConfig.atrMultiplier.toString();
      _maxPositionSizeController.text =
          config.strategyConfig.maxPositionSize.toString();
      _maxPortfolioConcentrationController.text =
          (config.strategyConfig.maxPortfolioConcentration * 100)
              .toStringAsFixed(
                  (config.strategyConfig.maxPortfolioConcentration * 100) % 1 ==
                          0
                      ? 0
                      : 1);
      _totalCapitalBudgetPercentController.text =
          (config.strategyConfig.totalCapitalBudgetPercent * 100)
              .toStringAsFixed(
                  (config.strategyConfig.totalCapitalBudgetPercent * 100) % 1 ==
                          0
                      ? 0
                      : 1);
      _dailyTradeLimitController.text =
          config.strategyConfig.dailyTradeLimit.toString();
      _exitStages = List.from(config.strategyConfig.exitStages);
      _customIndicators = List.from(config.strategyConfig.customIndicators);

      _rsiExitEnabled = config.strategyConfig.rsiExitEnabled;
      _rsiExitThresholdController.text =
          config.strategyConfig.rsiExitThreshold.toString();
      _signalStrengthExitEnabled =
          config.strategyConfig.signalStrengthExitEnabled;
      _signalStrengthExitThresholdController.text =
          config.strategyConfig.signalStrengthExitThreshold.toString();
      _gexExitEnabled = config.strategyConfig.gexExitEnabled;
      _enableGexGammaFlipGate = config.strategyConfig.enableGexGammaFlipGate;
      _enableSmartMoneyGate = config.strategyConfig.enableSmartMoneyGate;
      _enableEarningsBlackoutGate =
          config.strategyConfig.enableEarningsBlackoutGate;
      _gexExitThresholdController.text =
          (config.strategyConfig.gexExitThreshold / 1e6).toString();

      _enableGexStructuralStops =
          config.strategyConfig.enableGexStructuralStops;
      _enableTrailingPeakStop = config.strategyConfig.enableTrailingPeakStop;
      _trailingPeakStopPercentController.text =
          config.strategyConfig.trailingPeakStopPercent.toString();
      _enableTimeThetaStop = config.strategyConfig.enableTimeThetaStop;
      _minDteStopDaysController.text =
          config.strategyConfig.minDteStopDays.toString();
      _stalledSessionsStopLimitController.text =
          config.strategyConfig.stalledSessionsStopLimit.toString();
      _enableMacroRegimeStop = config.strategyConfig.enableMacroRegimeStop;
      _enableCatastrophicStop = config.strategyConfig.enableCatastrophicStop;
      _catastrophicStopPercentController.text =
          config.strategyConfig.catastrophicStopPercent.toString();
      _dynamicAtrStopsEnabled = config.strategyConfig.dynamicAtrStopsEnabled;
      _atrStopMultiplierController.text =
          config.strategyConfig.atrStopMultiplier.toString();
      _atrProfitMultiplierController.text =
          config.strategyConfig.atrProfitMultiplier.toString();
      _atrRatchetEnabled = config.strategyConfig.atrRatchetEnabled;
    }

    if (widget.prefilledStrategyConfig != null) {
      final config = widget.prefilledStrategyConfig!;
      if (config.symbolFilter.isNotEmpty) {
        if (config.symbolFilter.isNotEmpty) {
          _symbolController.text = config.symbolFilter.join(', ');
        } else if (_symbolController.text.trim().isEmpty) {
          _symbolController.text = 'SPY';
        }
      } else if (widget.prefilledSymbol != null &&
          widget.prefilledSymbol!.isNotEmpty) {
        _symbolController.text = widget.prefilledSymbol!;
      }
      _initialCapitalController.text = config.initialCapital.toString();
      _tradeQuantityController.text = config.tradeQuantity.toString();
      _takeProfitController.text = config.takeProfitPercent.toString();
      _stopLossController.text = config.stopLossPercent.toString();
      _trailingStopEnabled = config.trailingStopEnabled;
      _trailingStopController.text = config.trailingStopPercent.toString();
      _rsiPeriodController.text = config.rsiPeriod.toString();
      _rocPeriodController.text = config.rocPeriod.toString();
      _smaFastController.text = config.smaPeriodFast.toString();
      _smaSlowController.text = config.smaPeriodSlow.toString();
      _marketIndexController.text = config.marketIndexSymbol;

      _minSignalStrengthController.text = config.minSignalStrength.toString();
      _requireAllIndicatorsGreen = config.requireAllIndicatorsGreen;
      _timeBasedExitEnabled = config.timeBasedExitEnabled;
      _timeBasedExitController.text = config.timeBasedExitMinutes.toString();
      _marketCloseExitEnabled = config.marketCloseExitEnabled;
      _marketCloseExitController.text =
          config.marketCloseExitMinutes.toString();
      _enablePartialExits = config.enablePartialExits;
      _enableDynamicPositionSizing = config.enableDynamicPositionSizing;
      _riskPerTradeController.text = (config.riskPerTrade * 100).toString();
      _atrMultiplierController.text = config.atrMultiplier.toString();
      _maxPositionSizeController.text = config.maxPositionSize.toString();
      _maxPortfolioConcentrationController.text =
          (config.maxPortfolioConcentration * 100).toStringAsFixed(
              (config.maxPortfolioConcentration * 100) % 1 == 0 ? 0 : 1);
      _totalCapitalBudgetPercentController.text =
          (config.totalCapitalBudgetPercent * 100).toStringAsFixed(
              (config.totalCapitalBudgetPercent * 100) % 1 == 0 ? 0 : 1);
      _dailyTradeLimitController.text = config.dailyTradeLimit.toString();
      _exitStages = List.from(config.exitStages);
      _customIndicators = List.from(config.customIndicators);

      _rsiExitEnabled = config.rsiExitEnabled;
      _rsiExitThresholdController.text = config.rsiExitThreshold.toString();
      _signalStrengthExitEnabled = config.signalStrengthExitEnabled;
      _signalStrengthExitThresholdController.text =
          config.signalStrengthExitThreshold.toString();
      _gexExitEnabled = config.gexExitEnabled;
      _enableGexGammaFlipGate = config.enableGexGammaFlipGate;
      _enableSmartMoneyGate = config.enableSmartMoneyGate;
      _enableEarningsBlackoutGate = config.enableEarningsBlackoutGate;
      _gexExitThresholdController.text =
          (config.gexExitThreshold / 1e6).toString();

      _enableGexStructuralStops = config.enableGexStructuralStops;
      _enableTrailingPeakStop = config.enableTrailingPeakStop;
      _trailingPeakStopPercentController.text =
          config.trailingPeakStopPercent.toString();
      _enableTimeThetaStop = config.enableTimeThetaStop;
      _minDteStopDaysController.text = config.minDteStopDays.toString();
      _stalledSessionsStopLimitController.text =
          config.stalledSessionsStopLimit.toString();
      _enableMacroRegimeStop = config.enableMacroRegimeStop;
      _enableCatastrophicStop = config.enableCatastrophicStop;
      _catastrophicStopPercentController.text =
          config.catastrophicStopPercent.toString();
      _dynamicAtrStopsEnabled = config.dynamicAtrStopsEnabled;
      _atrStopMultiplierController.text = config.atrStopMultiplier.toString();
      _atrProfitMultiplierController.text =
          config.atrProfitMultiplier.toString();
      _atrRatchetEnabled = config.atrRatchetEnabled;
      _commissionPerOrderController.text = config.commissionPerOrder.toString();
      _commissionPerShareController.text = config.commissionPerShare.toString();
      _slippageBpsController.text = config.slippageBps.toString();
      _nextBarOpenFill = config.fillMode == 'nextOpen';
      _intraBarStopsEnabled = config.intraBarStopsEnabled;

      if (config.startDate != null) _startDate = config.startDate!;
      if (config.endDate != null) _endDate = config.endDate!;
      _interval = config.interval;

      _enabledIndicators.clear();
      _enabledIndicators.addAll(config.enabledIndicators);
    }
  }

  @override
  void dispose() {
    _symbolController.dispose();
    _initialCapitalController.dispose();
    _tradeQuantityController.dispose();
    _commissionPerOrderController.dispose();
    _commissionPerShareController.dispose();
    _slippageBpsController.dispose();
    _takeProfitController.dispose();
    _stopLossController.dispose();
    _trailingStopController.dispose();
    _rsiPeriodController.dispose();
    _rocPeriodController.dispose();
    _smaFastController.dispose();
    _smaSlowController.dispose();
    _marketIndexController.dispose();
    _minSignalStrengthController.dispose();
    _timeBasedExitController.dispose();
    _marketCloseExitController.dispose();
    _riskPerTradeController.dispose();
    _atrMultiplierController.dispose();
    _maxPositionSizeController.dispose();
    _maxPortfolioConcentrationController.dispose();
    _totalCapitalBudgetPercentController.dispose();
    _dailyTradeLimitController.dispose();
    _rsiExitThresholdController.dispose();
    _signalStrengthExitThresholdController.dispose();
    _gexExitThresholdController.dispose();
    _trailingPeakStopPercentController.dispose();
    _minDteStopDaysController.dispose();
    _stalledSessionsStopLimitController.dispose();
    _catastrophicStopPercentController.dispose();
    _atrStopMultiplierController.dispose();
    _atrProfitMultiplierController.dispose();
    super.dispose();
  }

  void _resetToDefaults() {
    setState(() {
      _loadedTemplate = null;
      _symbolController.text = widget.prefilledSymbol ?? 'SPY';
      _initialCapitalController.text = '10000';
      _tradeQuantityController.text = '1';
      _takeProfitController.text = '10';
      _stopLossController.text = '5';
      _trailingStopController.text = '5';
      _rsiPeriodController.text = '14';
      _rocPeriodController.text = '9';
      _smaFastController.text = '10';
      _smaSlowController.text = '30';
      _marketIndexController.text = 'SPY';
      _minSignalStrengthController.text = '50';
      _timeBasedExitController.text = '120';
      _marketCloseExitController.text = '15';
      _riskPerTradeController.text = '1.0';
      _atrMultiplierController.text = '2.0';
      _maxPositionSizeController.text = '100';
      _maxPortfolioConcentrationController.text = '50';
      _totalCapitalBudgetPercentController.text = '50';
      _dailyTradeLimitController.text = '5';
      _rsiExitThresholdController.text = '70';
      _signalStrengthExitThresholdController.text = '30';
      _gexExitThresholdController.text = '0';
      _trailingPeakStopPercentController.text = '20';
      _minDteStopDaysController.text = '14';
      _stalledSessionsStopLimitController.text = '10';
      _catastrophicStopPercentController.text = '50';
      _atrStopMultiplierController.text = '1.5';
      _atrProfitMultiplierController.text = '3.0';

      _startDate = DateTime.now().subtract(const Duration(days: 365));
      _endDate = DateTime.now();
      _interval = '1d';
      _trailingStopEnabled = false;
      _requireAllIndicatorsGreen = false;
      _timeBasedExitEnabled = false;
      _marketCloseExitEnabled = false;
      _enablePartialExits = false;
      _enableDynamicPositionSizing = false;
      _rsiExitEnabled = false;
      _signalStrengthExitEnabled = false;
      _gexExitEnabled = false;
      _enableGexGammaFlipGate = false;
      _enableSmartMoneyGate = false;
      _enableEarningsBlackoutGate = false;
      _enableGexStructuralStops = false;
      _enableTrailingPeakStop = false;
      _enableTimeThetaStop = false;
      _enableMacroRegimeStop = false;
      _enableCatastrophicStop = false;
      _dynamicAtrStopsEnabled = false;
      _atrRatchetEnabled = true;
      _exitStages.clear();

      // Reset indicators
      for (final key in _enabledIndicators.keys) {
        _enabledIndicators[key] = true;
      }
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Configuration reset to defaults')),
    );
  }

  /// Get current configuration from UI state
  TradeStrategyConfig getStrategyConfig() {
    // Parse symbols
    final symbols = _symbolController.text
        .split(',')
        .map((e) => e.trim().toUpperCase())
        .where((e) => e.isNotEmpty)
        .toList();

    return TradeStrategyConfig(
      startDate: _startDate,
      endDate: _endDate,
      symbolFilter: symbols.isEmpty ? ['SPY'] : symbols,
      initialCapital:
          double.tryParse(_initialCapitalController.text) ?? 10000.0,
      tradeQuantity: int.tryParse(_tradeQuantityController.text) ?? 1,
      takeProfitPercent: double.tryParse(_takeProfitController.text) ?? 10.0,
      stopLossPercent: double.tryParse(_stopLossController.text) ?? 5.0,
      trailingStopEnabled: _trailingStopEnabled,
      trailingStopPercent: double.tryParse(_trailingStopController.text) ?? 5.0,
      rsiPeriod: int.tryParse(_rsiPeriodController.text) ?? 14,
      rocPeriod: int.tryParse(_rocPeriodController.text) ?? 9,
      smaPeriodFast: int.tryParse(_smaFastController.text) ?? 10,
      smaPeriodSlow: int.tryParse(_smaSlowController.text) ?? 30,
      marketIndexSymbol:
          _marketIndexController.text.trim().toUpperCase().isEmpty
              ? 'SPY'
              : _marketIndexController.text.trim().toUpperCase(),
      interval: _interval,
      enabledIndicators: Map.from(_enabledIndicators),
      indicatorReasons: Map.from(_indicatorReasons),
      minSignalStrength:
          double.tryParse(_minSignalStrengthController.text) ?? 50.0,
      requireAllIndicatorsGreen: _requireAllIndicatorsGreen,
      timeBasedExitEnabled: _timeBasedExitEnabled,
      timeBasedExitMinutes: int.tryParse(_timeBasedExitController.text) ?? 120,
      marketCloseExitEnabled: _marketCloseExitEnabled,
      marketCloseExitMinutes:
          int.tryParse(_marketCloseExitController.text) ?? 15,
      enablePartialExits: _enablePartialExits,
      enableDynamicPositionSizing: _enableDynamicPositionSizing,
      // riskPerTrade is stored as percent in controller (1.0) but decimal in config (0.01)
      riskPerTrade:
          (double.tryParse(_riskPerTradeController.text) ?? 1.0) / 100.0,
      atrMultiplier: double.tryParse(_atrMultiplierController.text) ?? 2.0,
      maxPositionSize: int.tryParse(_maxPositionSizeController.text) ?? 100,
      maxPortfolioConcentration:
          ((double.tryParse(_maxPortfolioConcentrationController.text) ??
                      50.0) /
                  100.0)
              .clamp(0.01, 1.0),
      totalCapitalBudgetPercent:
          ((double.tryParse(_totalCapitalBudgetPercentController.text) ??
                      50.0) /
                  100.0)
              .clamp(0.01, 1.0),
      dailyTradeLimit: int.tryParse(_dailyTradeLimitController.text) ?? 5,
      rsiExitEnabled: _rsiExitEnabled,
      rsiExitThreshold:
          double.tryParse(_rsiExitThresholdController.text) ?? 70.0,
      signalStrengthExitEnabled: _signalStrengthExitEnabled,
      signalStrengthExitThreshold:
          double.tryParse(_signalStrengthExitThresholdController.text) ?? 30.0,
      gexExitEnabled: _gexExitEnabled,
      enableGexGammaFlipGate: _enableGexGammaFlipGate,
      enableSmartMoneyGate: _enableSmartMoneyGate,
      enableEarningsBlackoutGate: _enableEarningsBlackoutGate,
      gexExitThreshold:
          (double.tryParse(_gexExitThresholdController.text) ?? 0.0) * 1e6,
      enableGexStructuralStops: _enableGexStructuralStops,
      enableTrailingPeakStop: _enableTrailingPeakStop,
      trailingPeakStopPercent:
          double.tryParse(_trailingPeakStopPercentController.text) ?? 20.0,
      enableTimeThetaStop: _enableTimeThetaStop,
      minDteStopDays: int.tryParse(_minDteStopDaysController.text) ?? 14,
      stalledSessionsStopLimit:
          int.tryParse(_stalledSessionsStopLimitController.text) ?? 10,
      enableMacroRegimeStop: _enableMacroRegimeStop,
      enableCatastrophicStop: _enableCatastrophicStop,
      catastrophicStopPercent:
          double.tryParse(_catastrophicStopPercentController.text) ?? 50.0,
      dynamicAtrStopsEnabled: _dynamicAtrStopsEnabled,
      atrStopMultiplier:
          double.tryParse(_atrStopMultiplierController.text) ?? 1.5,
      atrProfitMultiplier:
          double.tryParse(_atrProfitMultiplierController.text) ?? 3.0,
      atrRatchetEnabled: _atrRatchetEnabled,
      commissionPerOrder:
          double.tryParse(_commissionPerOrderController.text) ?? 0.0,
      commissionPerShare:
          double.tryParse(_commissionPerShareController.text) ?? 0.0,
      slippageBps: double.tryParse(_slippageBpsController.text) ?? 0.0,
      fillMode: _nextBarOpenFill ? 'nextOpen' : 'close',
      intraBarStopsEnabled: _intraBarStopsEnabled,
      exitStages: List.from(_exitStages),
      customIndicators: List.from(_customIndicators),
    );
  }

  void loadConfig(TradeStrategyConfig config) {
    setState(() {
      if (config.symbolFilter.isNotEmpty) {
        _symbolController.text = config.symbolFilter.join(', ');
      } else if (_symbolController.text.trim().isEmpty) {
        _symbolController.text = 'SPY';
      }
      _initialCapitalController.text =
          (config.initialCapital ?? 10000.0).toString();
      _tradeQuantityController.text = config.tradeQuantity.toString();
      _takeProfitController.text = config.takeProfitPercent.toString();
      _stopLossController.text = config.stopLossPercent.toString();
      _trailingStopController.text = config.trailingStopPercent.toString();
      _rocPeriodController.text = config.rocPeriod.toString();
      _rsiPeriodController.text = config.rsiPeriod.toString();
      _smaFastController.text = config.smaPeriodFast.toString();
      _smaSlowController.text = config.smaPeriodSlow.toString();
      _marketIndexController.text = config.marketIndexSymbol;
      if (config.startDate != null) _startDate = config.startDate!;
      if (config.endDate != null) _endDate = config.endDate!;
      _interval = config.interval;
      _trailingStopEnabled = config.trailingStopEnabled;
      _enabledIndicators.clear();
      _enabledIndicators.addAll(config.enabledIndicators);

      _minSignalStrengthController.text = config.minSignalStrength.toString();
      _requireAllIndicatorsGreen = config.requireAllIndicatorsGreen;
      _timeBasedExitEnabled = config.timeBasedExitEnabled;
      _timeBasedExitController.text = config.timeBasedExitMinutes.toString();
      _marketCloseExitEnabled = config.marketCloseExitEnabled;
      _marketCloseExitController.text =
          config.marketCloseExitMinutes.toString();
      _enablePartialExits = config.enablePartialExits;
      _enableDynamicPositionSizing = config.enableDynamicPositionSizing;
      _riskPerTradeController.text = (config.riskPerTrade * 100).toString();
      _atrMultiplierController.text = config.atrMultiplier.toString();
      _maxPositionSizeController.text = config.maxPositionSize.toString();
      _maxPortfolioConcentrationController.text =
          (config.maxPortfolioConcentration * 100).toStringAsFixed(
              (config.maxPortfolioConcentration * 100) % 1 == 0 ? 0 : 1);
      _totalCapitalBudgetPercentController.text =
          (config.totalCapitalBudgetPercent * 100).toStringAsFixed(
              (config.totalCapitalBudgetPercent * 100) % 1 == 0 ? 0 : 1);
      _dailyTradeLimitController.text = config.dailyTradeLimit.toString();
      _exitStages = List.from(config.exitStages);
      _customIndicators = List.from(config.customIndicators);

      _rsiExitEnabled = config.rsiExitEnabled;
      _rsiExitThresholdController.text = config.rsiExitThreshold.toString();
      _signalStrengthExitEnabled = config.signalStrengthExitEnabled;
      _signalStrengthExitThresholdController.text =
          config.signalStrengthExitThreshold.toString();
      _gexExitEnabled = config.gexExitEnabled;
      _enableGexGammaFlipGate = config.enableGexGammaFlipGate;
      _enableSmartMoneyGate = config.enableSmartMoneyGate;
      _enableEarningsBlackoutGate = config.enableEarningsBlackoutGate;
      _gexExitThresholdController.text =
          (config.gexExitThreshold / 1e6).toString();

      _enableGexStructuralStops = config.enableGexStructuralStops;
      _enableTrailingPeakStop = config.enableTrailingPeakStop;
      _trailingPeakStopPercentController.text =
          config.trailingPeakStopPercent.toString();
      _enableTimeThetaStop = config.enableTimeThetaStop;
      _minDteStopDaysController.text = config.minDteStopDays.toString();
      _stalledSessionsStopLimitController.text =
          config.stalledSessionsStopLimit.toString();
      _enableMacroRegimeStop = config.enableMacroRegimeStop;
      _enableCatastrophicStop = config.enableCatastrophicStop;
      _catastrophicStopPercentController.text =
          config.catastrophicStopPercent.toString();
      _dynamicAtrStopsEnabled = config.dynamicAtrStopsEnabled;
      _atrStopMultiplierController.text = config.atrStopMultiplier.toString();
      _atrProfitMultiplierController.text =
          config.atrProfitMultiplier.toString();
      _atrRatchetEnabled = config.atrRatchetEnabled;
    });

    // Switch to Run tab
    widget.tabController?.animateTo(0);

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('Configuration loaded from optimization result')),
    );
  }

  void _loadFromTemplate(TradeStrategyTemplate template) {
    setState(() {
      _loadedTemplate = template;
      if (template.config.symbolFilter.isNotEmpty) {
        _symbolController.text = template.config.symbolFilter.join(', ');
      } else if (_symbolController.text.trim().isEmpty) {
        _symbolController.text = 'SPY';
      }
      _initialCapitalController.text =
          (template.config.initialCapital ?? 10000.0).toString();
      _tradeQuantityController.text = template.config.tradeQuantity.toString();
      _takeProfitController.text = template.config.takeProfitPercent.toString();
      _stopLossController.text = template.config.stopLossPercent.toString();
      _trailingStopController.text =
          template.config.trailingStopPercent.toString();
      _rsiPeriodController.text = template.config.rsiPeriod.toString();
      _smaFastController.text = template.config.smaPeriodFast.toString();
      _smaSlowController.text = template.config.smaPeriodSlow.toString();
      _marketIndexController.text = template.config.marketIndexSymbol;
      if (template.config.startDate != null) {
        _startDate = template.config.startDate!;
      }
      if (template.config.endDate != null) {
        _endDate = template.config.endDate!;
      }
      _interval = template.config.interval;
      _trailingStopEnabled = template.config.trailingStopEnabled;
      _enabledIndicators.clear();
      _enabledIndicators.addAll(template.config.enabledIndicators);
      _indicatorReasons.clear();
      _indicatorReasons.addAll(template.config.indicatorReasons);

      _minSignalStrengthController.text =
          template.config.requireAllIndicatorsGreen
              ? '100'
              : template.config.minSignalStrength.toString();
      _requireAllIndicatorsGreen = template.config.requireAllIndicatorsGreen;
      _timeBasedExitEnabled = template.config.timeBasedExitEnabled;
      _timeBasedExitController.text =
          template.config.timeBasedExitMinutes.toString();
      _marketCloseExitEnabled = template.config.marketCloseExitEnabled;
      _marketCloseExitController.text =
          template.config.marketCloseExitMinutes.toString();
      _enablePartialExits = template.config.enablePartialExits;
      _enableDynamicPositionSizing =
          template.config.enableDynamicPositionSizing;
      _riskPerTradeController.text =
          (template.config.riskPerTrade * 100).toString();
      _atrMultiplierController.text = template.config.atrMultiplier.toString();
      _maxPositionSizeController.text =
          template.config.maxPositionSize.toString();
      _maxPortfolioConcentrationController.text =
          (template.config.maxPortfolioConcentration * 100).toStringAsFixed(
              (template.config.maxPortfolioConcentration * 100) % 1 == 0
                  ? 0
                  : 1);
      _totalCapitalBudgetPercentController.text =
          (template.config.totalCapitalBudgetPercent * 100).toStringAsFixed(
              (template.config.totalCapitalBudgetPercent * 100) % 1 == 0
                  ? 0
                  : 1);
      _dailyTradeLimitController.text =
          template.config.dailyTradeLimit.toString();
      _exitStages = List.from(template.config.exitStages);
      _customIndicators = List.from(template.config.customIndicators);

      _rsiExitEnabled = template.config.rsiExitEnabled;
      _rsiExitThresholdController.text =
          template.config.rsiExitThreshold.toString();
      _signalStrengthExitEnabled = template.config.signalStrengthExitEnabled;
      _signalStrengthExitThresholdController.text =
          template.config.signalStrengthExitThreshold.toString();
      _gexExitEnabled = template.config.gexExitEnabled;
      _enableGexGammaFlipGate = template.config.enableGexGammaFlipGate;
      _enableSmartMoneyGate = template.config.enableSmartMoneyGate;
      _enableEarningsBlackoutGate = template.config.enableEarningsBlackoutGate;
      _gexExitThresholdController.text =
          (template.config.gexExitThreshold / 1e6).toString();

      _enableGexStructuralStops = template.config.enableGexStructuralStops;
      _enableTrailingPeakStop = template.config.enableTrailingPeakStop;
      _trailingPeakStopPercentController.text =
          template.config.trailingPeakStopPercent.toString();
      _enableTimeThetaStop = template.config.enableTimeThetaStop;
      _minDteStopDaysController.text =
          template.config.minDteStopDays.toString();
      _stalledSessionsStopLimitController.text =
          template.config.stalledSessionsStopLimit.toString();
      _enableMacroRegimeStop = template.config.enableMacroRegimeStop;
      _enableCatastrophicStop = template.config.enableCatastrophicStop;
      _catastrophicStopPercentController.text =
          template.config.catastrophicStopPercent.toString();
      _dynamicAtrStopsEnabled = template.config.dynamicAtrStopsEnabled;
      _atrStopMultiplierController.text =
          template.config.atrStopMultiplier.toString();
      _atrProfitMultiplierController.text =
          template.config.atrProfitMultiplier.toString();
      _atrRatchetEnabled = template.config.atrRatchetEnabled;
    });
  }

  void _addCustomIndicator() async {
    final result = await Navigator.push<CustomIndicatorConfig>(
      context,
      MaterialPageRoute(
        builder: (context) => const CustomIndicatorPage(),
      ),
    );

    if (result != null) {
      setState(() {
        _customIndicators.add(result);
      });
    }
  }

  void _editCustomIndicator(CustomIndicatorConfig indicator) async {
    final result = await Navigator.push<CustomIndicatorConfig>(
      context,
      MaterialPageRoute(
        builder: (context) => CustomIndicatorPage(indicator: indicator),
      ),
    );

    if (result != null) {
      setState(() {
        final index = _customIndicators.indexWhere((i) => i.id == indicator.id);
        if (index != -1) {
          _customIndicators[index] = result;
        }
      });
    }
  }

  void _removeCustomIndicator(CustomIndicatorConfig indicator) {
    setState(() {
      _customIndicators.removeWhere((i) => i.id == indicator.id);
    });
  }

  Widget _buildStatusHeader(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 24),
      color: colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.science, color: colorScheme.primary),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Backtesting Engine',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'Test strategies on historical data',
                        style: TextStyle(
                          color: colorScheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh),
                  tooltip: 'Reset to Defaults',
                  onPressed: () async {
                    final confirm = await showDialog<bool>(
                        context: context,
                        builder: (context) => AlertDialog(
                                title: const Text('Reset Configuration'),
                                content: const Text(
                                    'Are you sure you want to reset all settings to default values?'),
                                actions: [
                                  TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, false),
                                      child: const Text('Cancel')),
                                  TextButton(
                                      onPressed: () =>
                                          Navigator.pop(context, true),
                                      child: const Text('Reset')),
                                ]));
                    if (confirm == true) _resetToDefaults();
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.bookmark_border),
                  tooltip: 'Save as Template',
                  onPressed: () => _showSaveTemplateDialog(context),
                ),
              ],
            ),
            if (_loadedTemplate != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                        color: colorScheme.primary.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.bookmark,
                          size: 16, color: colorScheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Using Template: ${_loadedTemplate!.name}',
                          style: TextStyle(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w500,
                            fontSize: 13,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      InkWell(
                        onTap: () {
                          setState(() {
                            _loadedTemplate = null;
                          });
                        },
                        child: Icon(Icons.close,
                            size: 16, color: colorScheme.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (_loadedTemplate == null) const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _symbolController,
                    decoration: InputDecoration(
                      labelText: 'Symbols',
                      hintText: 'SPY, QQQ, IWM',
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      filled: true,
                      fillColor: colorScheme.surface,
                    ),
                    textCapitalization: TextCapitalization.characters,
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Please enter at least one symbol';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: '1d', label: Text('1D')),
                    ButtonSegment(value: '1h', label: Text('1H')),
                    ButtonSegment(value: '15m', label: Text('15m')),
                  ],
                  selected: {_interval},
                  onSelectionChanged: (Set<String> value) {
                    setState(() => _interval = value.first);
                  },
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: WidgetStateProperty.all(EdgeInsets.zero),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: () async {
                final range = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                  initialDateRange:
                      DateTimeRange(start: _startDate, end: _endDate),
                );
                if (range != null) {
                  setState(() {
                    _startDate = range.start;
                    _endDate = range.end;
                  });
                }
              },
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colorScheme.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.calendar_today,
                        size: 18, color: colorScheme.onSurfaceVariant),
                    const SizedBox(width: 12),
                    Text(
                      '${DateFormat('MMM dd, yyyy').format(_startDate)} - ${DateFormat('MMM dd, yyyy').format(_endDate)}',
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    const Spacer(),
                    Text(
                      '${_endDate.difference(_startDate).inDays} ${_endDate.difference(_startDate).inDays == 1 ? 'day' : 'days'}',
                      style: TextStyle(
                        fontSize: 12,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildDateRangeChip('1M', const Duration(days: 30)),
                  const SizedBox(width: 8),
                  _buildDateRangeChip('3M', const Duration(days: 90)),
                  const SizedBox(width: 8),
                  _buildDateRangeChip('6M', const Duration(days: 180)),
                  const SizedBox(width: 8),
                  _buildDateRangeChip('YTD', null, isYtd: true),
                  const SizedBox(width: 8),
                  _buildDateRangeChip('1Y', const Duration(days: 365)),
                  const SizedBox(width: 8),
                  _buildDateRangeChip('5Y', const Duration(days: 365 * 5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateRangeChip(String label, Duration? duration,
      {bool isYtd = false}) {
    return InkWell(
      onTap: () {
        setState(() {
          _endDate = DateTime.now();
          if (isYtd) {
            _startDate = DateTime(_endDate.year, 1, 1);
          } else if (duration != null) {
            _startDate = _endDate.subtract(duration);
          }
        });
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
            width: 1,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label, {
    String? helperText,
    String? suffixText,
    IconData? prefixIcon,
    TextInputType keyboardType = TextInputType.number,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        helperText: helperText,
        helperMaxLines: 2,
        suffixText: suffixText,
        prefixIcon: prefixIcon != null ? Icon(prefixIcon) : null,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
          ),
        ),
        filled: true,
        fillColor: Theme.of(context).colorScheme.surface,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
      ),
      keyboardType: keyboardType,
      validator: validator ??
          (value) {
            if (value?.isEmpty ?? true) return 'Required';
            if (keyboardType == TextInputType.number) {
              if (double.tryParse(value!.replaceAll(',', '')) == null) {
                return 'Invalid number';
              }
            }
            return null;
          },
    );
  }

  Widget _buildSwitchListTile(
    String title,
    String subtitle,
    bool value,
    ValueChanged<bool> onChanged, {
    bool isSecondary = false,
  }) {
    return SwitchListTile(
      title: Text(title,
          style: TextStyle(
              fontWeight: isSecondary ? FontWeight.normal : FontWeight.w600,
              fontSize: isSecondary ? 14 : 16)),
      subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
      value: value,
      onChanged: onChanged,
      contentPadding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildStartButton(BacktestingProvider provider) {
    return SizedBox(
      height: 56,
      child: FilledButton.icon(
        onPressed: provider.isRunning ? null : _runBacktest,
        icon: provider.isRunning
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.play_arrow_rounded, size: 28),
        label: Text(
          provider.isRunning ? 'Running Simulation...' : 'Start Simulation',
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
        style: FilledButton.styleFrom(
          elevation: 2,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
    );
  }

  TradeStrategyConfig _createConfigFromState() => getStrategyConfig();

  Future<void> _runBacktest() async {
    if (!_formKey.currentState!.validate()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please fix the highlighted fields above before running a simulation.',
          ),
        ),
      );
      return;
    }

    final config = _createConfigFromState();

    final hasEnabledIndicator =
        config.enabledIndicators.values.any((enabled) => enabled) ||
            config.customIndicators.isNotEmpty;
    if (!hasEnabledIndicator) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Please enable at least one entry indicator before running a simulation.',
          ),
        ),
      );
      return;
    }

    final provider = Provider.of<BacktestingProvider>(context, listen: false);
    final result = await provider.runBacktest(
      config,
      templateId: _loadedTemplate?.id,
      templateName: _loadedTemplate?.name,
      marketDataOverrides: widget.prefilledMarketDataOverrides,
      contractMultiplier: widget.prefilledContractMultiplier,
      commissionPerOrder:
          double.tryParse(_commissionPerOrderController.text) ?? 0.0,
      commissionPerShare:
          double.tryParse(_commissionPerShareController.text) ?? 0.0,
      slippageBps: double.tryParse(_slippageBpsController.text) ?? 0.0,
      fillMode: _nextBarOpenFill ? 'nextOpen' : 'close',
      intraBarStopsEnabled: _intraBarStopsEnabled,
    );

    if (result != null && mounted) {
      // Navigate to result page
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (context) => BacktestResultPage(
              result: result,
              user: widget.user,
              userDocRef: widget.userDocRef,
              brokerageUser: widget.brokerageUser,
              service: widget.service,
              onApplyConfig: (config) {
                loadConfig(config);
                Navigator.pop(context);
              }),
        ),
      );
    } else if (provider.errorMessage != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Backtest error: ${provider.errorMessage}'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        FocusScope.of(context).unfocus();
      },
      child: Consumer<BacktestingProvider>(
        builder: (context, provider, child) {
          // Handle pending template loading
          if (provider.pendingTemplate != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _loadFromTemplate(provider.pendingTemplate!);
                // Clear pending template to prevent reload loops
                provider.clearPendingTemplate();
              }
            });
          }

          return SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.all(16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildStatusHeader(context),
                  _BacktestConfigSection(
                    title: 'Execution Settings',
                    icon: Icons.tune,
                    initiallyExpanded: true,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildTextField(
                              _initialCapitalController,
                              'Initial Capital',
                              prefixIcon: Icons.attach_money,
                              helperText: 'Starting Value',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildTextField(
                              _tradeQuantityController,
                              'Base Quantity',
                              prefixIcon: Icons.pie_chart,
                              helperText: 'Shares if sizing disabled',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildTextField(
                              _commissionPerOrderController,
                              'Comm. / Order',
                              prefixIcon: Icons.receipt_long,
                              helperText: 'Fixed \$ per order',
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildTextField(
                              _commissionPerShareController,
                              'Comm. / Share',
                              helperText: '\$ per share',
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _buildTextField(
                              _slippageBpsController,
                              'Slippage',
                              suffixText: 'bps',
                              helperText: '0–500 bps',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      _buildSwitchListTile(
                        'Next-Bar Open Fill',
                        'Fill entries at bar i+1 open to avoid look-ahead bias',
                        _nextBarOpenFill,
                        (val) => setState(() => _nextBarOpenFill = val),
                      ),
                      _buildSwitchListTile(
                        'Intra-Bar OHLC Stops',
                        'Check stops on bar low before targets on bar high',
                        _intraBarStopsEnabled,
                        (val) => setState(() => _intraBarStopsEnabled = val),
                      ),
                    ],
                  ),
                  _BacktestConfigSection(
                    title: 'Risk Management',
                    icon: Icons.shield,
                    initiallyExpanded: true,
                    children: [
                      _buildSwitchListTile(
                        'Dynamic Position Sizing',
                        'Calculate size based on ATR & Risk %',
                        _enableDynamicPositionSizing,
                        (val) =>
                            setState(() => _enableDynamicPositionSizing = val),
                      ),
                      if (_enableDynamicPositionSizing) ...[
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _buildTextField(
                                  _riskPerTradeController, 'Risk per Trade',
                                  suffixText: '%'),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _buildTextField(
                                  _atrMultiplierController, 'ATR Multiplier',
                                  suffixText: 'x'),
                            ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTextField(
                              _maxPositionSizeController,
                              'Max Position Size',
                              helperText: 'Max shares per trade',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildTextField(
                              _dailyTradeLimitController,
                              'Daily Trade Limit',
                              helperText: 'Max entries per day',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: _buildTextField(
                              _maxPortfolioConcentrationController,
                              'Max Concentration',
                              suffixText: '%',
                              helperText: 'Max % in one trade',
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _buildTextField(
                              _totalCapitalBudgetPercentController,
                              'Capital Budget',
                              suffixText: '%',
                              helperText: 'Max % of capital',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  _BacktestConfigSection(
                    title: 'Entry Strategies',
                    icon: Icons.login,
                    initiallyExpanded: true,
                    children: [
                      EntryStrategiesWidget(
                        requireAllIndicatorsGreen: _requireAllIndicatorsGreen,
                        onRequireStrictEntryChanged: (val) {
                          setState(() {
                            _requireAllIndicatorsGreen = val;
                            if (val) {
                              _minSignalStrengthController.text = '100';
                            }
                          });
                        },
                        minSignalStrengthController:
                            _minSignalStrengthController,
                        enabledIndicators: _enabledIndicators,
                        indicatorReasons: _indicatorReasons,
                        onToggleIndicator: (key, val) =>
                            setState(() => _enabledIndicators[key] = val),
                        onToggleAllIndicators: () {
                          setState(() {
                            final allEnabled = _enabledIndicators.values
                                .every((enabled) => enabled);
                            _enabledIndicators
                                .updateAll((key, value) => !allEnabled);
                          });
                        },
                        rsiPeriodController: _rsiPeriodController,
                        rocPeriodController: _rocPeriodController,
                        smaFastController: _smaFastController,
                        smaSlowController: _smaSlowController,
                        marketIndexController: _marketIndexController,
                        customIndicators: _customIndicators,
                        onAddCustomIndicator: _addCustomIndicator,
                        onEditCustomIndicator: _editCustomIndicator,
                        onRemoveCustomIndicator: _removeCustomIndicator,
                        collinearitySymbol:
                            _symbolController.text.trim().isEmpty
                                ? 'SPY'
                                : _symbolController.text.trim().toUpperCase(),
                      ),
                      const SizedBox(height: 16),
                      RegimeGateTogglesSection(
                        enableGexGammaFlipGate: _enableGexGammaFlipGate,
                        enableSmartMoneyGate: _enableSmartMoneyGate,
                        enableEarningsBlackoutGate: _enableEarningsBlackoutGate,
                        onGexGammaFlipChanged: (val) =>
                            setState(() => _enableGexGammaFlipGate = val),
                        onSmartMoneyChanged: (val) =>
                            setState(() => _enableSmartMoneyGate = val),
                        onEarningsBlackoutChanged: (val) =>
                            setState(() => _enableEarningsBlackoutGate = val),
                      ),
                    ],
                  ),
                  _BacktestConfigSection(
                    title: 'Exit Strategies',
                    icon: Icons.logout,
                    initiallyExpanded: true,
                    children: [
                      ExitStrategiesWidget(
                        takeProfitController: _takeProfitController,
                        stopLossController: _stopLossController,
                        trailingStopController: _trailingStopController,
                        timeBasedExitController: _timeBasedExitController,
                        marketCloseExitController: _marketCloseExitController,
                        rsiExitThresholdController: _rsiExitThresholdController,
                        signalStrengthExitThresholdController:
                            _signalStrengthExitThresholdController,
                        gexExitThresholdController: _gexExitThresholdController,
                        trailingStopEnabled: _trailingStopEnabled,
                        timeBasedExitEnabled: _timeBasedExitEnabled,
                        marketCloseExitEnabled: _marketCloseExitEnabled,
                        partialExitsEnabled: _enablePartialExits,
                        rsiExitEnabled: _rsiExitEnabled,
                        signalStrengthExitEnabled: _signalStrengthExitEnabled,
                        gexExitEnabled: _gexExitEnabled,
                        exitStages: _exitStages,
                        onTrailingStopChanged: (val) =>
                            setState(() => _trailingStopEnabled = val),
                        onTimeBasedExitChanged: (val) =>
                            setState(() => _timeBasedExitEnabled = val),
                        onMarketCloseExitChanged: (val) =>
                            setState(() => _marketCloseExitEnabled = val),
                        onPartialExitsChanged: (val) =>
                            setState(() => _enablePartialExits = val),
                        onRsiExitChanged: (val) =>
                            setState(() => _rsiExitEnabled = val),
                        onSignalStrengthExitChanged: (val) =>
                            setState(() => _signalStrengthExitEnabled = val),
                        onGexExitChanged: (val) =>
                            setState(() => _gexExitEnabled = val),
                        onExitStagesChanged: (stages) =>
                            setState(() => _exitStages = stages),
                        enableGexStructuralStops: _enableGexStructuralStops,
                        enableTrailingPeakStop: _enableTrailingPeakStop,
                        trailingPeakStopPercentController:
                            _trailingPeakStopPercentController,
                        enableTimeThetaStop: _enableTimeThetaStop,
                        minDteStopDaysController: _minDteStopDaysController,
                        stalledSessionsStopLimitController:
                            _stalledSessionsStopLimitController,
                        enableMacroRegimeStop: _enableMacroRegimeStop,
                        enableCatastrophicStop: _enableCatastrophicStop,
                        catastrophicStopPercentController:
                            _catastrophicStopPercentController,
                        onGexStructuralStopsChanged: (val) =>
                            setState(() => _enableGexStructuralStops = val),
                        onTrailingPeakStopChanged: (val) =>
                            setState(() => _enableTrailingPeakStop = val),
                        onTimeThetaStopChanged: (val) =>
                            setState(() => _enableTimeThetaStop = val),
                        onMacroRegimeStopChanged: (val) =>
                            setState(() => _enableMacroRegimeStop = val),
                        onCatastrophicStopChanged: (val) =>
                            setState(() => _enableCatastrophicStop = val),
                        dynamicAtrStopsEnabled: _dynamicAtrStopsEnabled,
                        atrStopMultiplierController:
                            _atrStopMultiplierController,
                        atrProfitMultiplierController:
                            _atrProfitMultiplierController,
                        atrRatchetEnabled: _atrRatchetEnabled,
                        onDynamicAtrStopsChanged: (val) =>
                            setState(() => _dynamicAtrStopsEnabled = val),
                        onAtrRatchetChanged: (val) =>
                            setState(() => _atrRatchetEnabled = val),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _buildStartButton(provider),
                  const SizedBox(height: 16),
                  Center(
                    child: TextButton.icon(
                      onPressed: () => _showSaveTemplateDialog(context),
                      icon: const Icon(Icons.bookmark_border),
                      label: const Text('Save Configuration as Template'),
                    ),
                  ),
                  const SizedBox(height: 32),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showSaveTemplateDialog(BuildContext context) {
    if (!_formKey.currentState!.validate()) return;

    final symbol = _symbolController.text.trim().toUpperCase();
    final defaultName = '$symbol $_interval Strategy';
    final nameController = TextEditingController(text: defaultName);
    final descriptionController = TextEditingController();

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Save as Template'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Template Name',
                border: OutlineInputBorder(),
              ),
              autofocus: true,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: descriptionController,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          if (_loadedTemplate != null &&
              !_loadedTemplate!.id.startsWith('default_'))
            TextButton(
              onPressed: () async {
                if (nameController.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Please enter a template name')),
                  );
                  return;
                }

                final config = _createConfigFromState();

                final provider =
                    Provider.of<BacktestingProvider>(context, listen: false);
                try {
                  // Update existing template
                  final template = TradeStrategyTemplate(
                    id: _loadedTemplate!.id,
                    name: nameController.text.trim(),
                    description: descriptionController.text.trim(),
                    config: config,
                    createdAt: _loadedTemplate!.createdAt,
                    lastUsedAt: DateTime.now(),
                  );
                  await provider.saveTemplate(template);

                  if (context.mounted) {
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Template updated successfully')),
                    );
                    setState(() {
                      _loadedTemplate = template;
                    });
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error updating template: $e')),
                    );
                  }
                }
              },
              child: const Text('Update Existing'),
            ),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter a template name')),
                );
                return;
              }

              final config = _createConfigFromState();

              final provider =
                  Provider.of<BacktestingProvider>(context, listen: false);
              try {
                final newId = await provider.saveConfigAsTemplate(
                  name: nameController.text.trim(),
                  description: descriptionController.text.trim(),
                  config: config,
                );

                if (context.mounted) {
                  Navigator.pop(dialogContext);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Template saved successfully')),
                  );
                  final newTemplate =
                      provider.templates.firstWhere((t) => t.id == newId);
                  setState(() {
                    _loadedTemplate = newTemplate;
                  });
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error saving template: $e')),
                  );
                }
              }
            },
            child: const Text('Save as New'),
          ),
        ],
      ),
    );
  }
}

/// Detail page showing backtest results

class _BacktestHistoryTab extends StatefulWidget {
  final User? user;
  final DocumentReference<User>? userDocRef;
  final BrokerageUser? brokerageUser;
  final IBrokerageService? service;
  final GlobalKey<BacktestRunTabState>? runTabKey;
  final TabController? tabController;

  const _BacktestHistoryTab({
    this.user,
    this.userDocRef,
    this.brokerageUser,
    this.service,
    this.runTabKey,
    this.tabController,
  });

  @override
  State<_BacktestHistoryTab> createState() => _BacktestHistoryTabState();
}

class _BacktestHistoryTabState extends State<_BacktestHistoryTab> {
  String _searchQuery = '';
  String _filterType = 'All'; // All, Profit, Loss
  String _sortBy = 'Date'; // Date, Return, Trades
  DateTime? _filterStartDate;
  DateTime? _filterEndDate;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<BacktestingProvider>(
      builder: (context, provider, child) {
        if (provider.backtestHistory.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.history, size: 64, color: Colors.grey),
                const SizedBox(height: 16),
                const Text('No backtest history yet'),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      showDragHandle: true,
                      builder: (ctx) => const Padding(
                        padding: EdgeInsets.fromLTRB(16, 0, 16, 24),
                        child: SingleChildScrollView(
                          child: StrategyPortfolioBlenderCard(
                            isDemoData: true,
                          ),
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Icons.auto_graph_rounded, size: 18),
                  label: const Text('Preview Strategy Blender (Demo)'),
                ),
              ],
            ),
          );
        }

        // Apply filters
        var filteredHistory = provider.backtestHistory.where((result) {
          final displaySymbol = result.config.symbolFilter.isNotEmpty
              ? result.config.symbolFilter.first
              : "Multi";
          final matchesSearch =
              displaySymbol.toLowerCase().contains(_searchQuery.toLowerCase());

          final isProfit = result.totalReturn >= 0;
          final matchesFilter = _filterType == 'All' ||
              (_filterType == 'Profit' && isProfit) ||
              (_filterType == 'Loss' && !isProfit);

          final matchesDate = (_filterStartDate == null ||
                  (result.config.startDate != null &&
                      result.config.startDate!.isAfter(_filterStartDate!
                          .subtract(const Duration(days: 1))))) &&
              (_filterEndDate == null ||
                  (result.config.endDate != null &&
                      result.config.endDate!.isBefore(
                          _filterEndDate!.add(const Duration(days: 1)))));

          return matchesSearch && matchesFilter && matchesDate;
        }).toList();

        // Apply Sort
        if (_sortBy != 'Date') {
          filteredHistory.sort((a, b) {
            switch (_sortBy) {
              case 'Return':
                return b.totalReturn.compareTo(a.totalReturn);
              case 'Trades':
                return b.trades.length.compareTo(a.trades.length);
              case 'Sharpe Ratio':
                return b.sharpeRatio.compareTo(a.sharpeRatio);
              case 'Win Rate':
                return b.winRate.compareTo(a.winRate);
              default:
                return 0;
            }
          });
        } else {
          // Default to newest first (assuming list is chronological, so reverse it)
          // If list is already newest first, this reverses it to oldest first.
          // Usually history lists are append-only (oldest at 0).
          // So reversing gives newest at top.
          filteredHistory = filteredHistory.reversed.toList();
        }

        return Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12.0),
              decoration: BoxDecoration(
                color: Theme.of(context).cardColor,
                border: Border(
                  bottom: BorderSide(
                    color: Theme.of(context).dividerColor,
                    width: 0.5,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          decoration: InputDecoration(
                            hintText: 'Search Symbol',
                            prefixIcon: const Icon(Icons.search),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide.none,
                            ),
                            filled: true,
                            fillColor: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.3),
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 0),
                            isDense: true,
                          ),
                          onChanged: (value) {
                            setState(() {
                              _searchQuery = value;
                            });
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.sort),
                        tooltip: 'Sort By',
                        initialValue: _sortBy,
                        onSelected: (newValue) {
                          setState(() {
                            _sortBy = newValue;
                          });
                        },
                        itemBuilder: (context) => [
                          'Date',
                          'Return',
                          'Trades',
                          'Sharpe Ratio',
                          'Win Rate'
                        ].map((String value) {
                          return PopupMenuItem<String>(
                            value: value,
                            child: Row(
                              children: [
                                Icon(
                                  value == 'Return' ||
                                          value == 'Sharpe Ratio' ||
                                          value == 'Win Rate'
                                      ? Icons.trending_up
                                      : (value == 'Trades'
                                          ? Icons.analytics_outlined
                                          : Icons.calendar_today),
                                  size: 18,
                                  color: _sortBy == value
                                      ? Theme.of(context).colorScheme.primary
                                      : null,
                                ),
                                const SizedBox(width: 12),
                                Text(
                                  value,
                                  style: TextStyle(
                                    fontWeight: _sortBy == value
                                        ? FontWeight.bold
                                        : null,
                                    color: _sortBy == value
                                        ? Theme.of(context).colorScheme.primary
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        Wrap(
                          spacing: 8,
                          children: ['All', 'Profit', 'Loss'].map((type) {
                            final isSelected = _filterType == type;
                            return FilterChip(
                              label: Text(type),
                              selected: isSelected,
                              onSelected: (selected) {
                                if (selected) {
                                  setState(() {
                                    _filterType = type;
                                  });
                                }
                              },
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              labelStyle: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            );
                          }).toList(),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          height: 24,
                          width: 1,
                          color: Theme.of(context).dividerColor,
                        ),
                        const SizedBox(width: 12),
                        ActionChip(
                          avatar: const Icon(
                            Icons.auto_graph_rounded,
                            size: 14,
                          ),
                          label: const Text('Blend Runs'),
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            final history = provider.backtestHistory;
                            final saved = history.length >= 2
                                ? [
                                    for (var i = 0; i < history.length; i++)
                                      StrategyEquitySeries.fromBacktestResult(
                                        history[i],
                                        id: history[i].id ?? 'run_$i',
                                      ),
                                  ]
                                : null;
                            showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              useSafeArea: true,
                              showDragHandle: true,
                              builder: (ctx) => Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  0,
                                  16,
                                  24,
                                ),
                                child: SingleChildScrollView(
                                  child: StrategyPortfolioBlenderCard(
                                    strategies: saved,
                                    isDemoData: saved == null,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 12),
                        ActionChip(
                          avatar: const Icon(Icons.date_range, size: 14),
                          label: Text(
                            _filterStartDate == null
                                ? 'Start Date'
                                : DateFormat('MMM dd, yyyy')
                                    .format(_filterStartDate!),
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _filterStartDate ?? DateTime.now(),
                              firstDate: DateTime(2000),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null) {
                              setState(() => _filterStartDate = picked);
                            }
                          },
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                        ),
                        const SizedBox(width: 4),
                        const Text('-', style: TextStyle(color: Colors.grey)),
                        const SizedBox(width: 4),
                        ActionChip(
                          avatar: const Icon(Icons.date_range, size: 14),
                          label: Text(
                            _filterEndDate == null
                                ? 'End Date'
                                : DateFormat('MMM dd, yyyy')
                                    .format(_filterEndDate!),
                            style: const TextStyle(fontSize: 12),
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: _filterEndDate ?? DateTime.now(),
                              firstDate: DateTime(2000),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null) {
                              setState(() => _filterEndDate = picked);
                            }
                          },
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                        ),
                        if (_filterStartDate != null ||
                            _filterEndDate != null) ...[
                          const SizedBox(width: 4),
                          IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            tooltip: 'Clear Date Filter',
                            onPressed: () {
                              setState(() {
                                _filterStartDate = null;
                                _filterEndDate = null;
                              });
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: filteredHistory.length,
                itemBuilder: (context, index) {
                  final result = filteredHistory[index];
                  final isProfit = result.totalReturn >= 0;
                  // For deletion, we need the original index in the provider's list
                  final originalIndex =
                      provider.backtestHistory.indexOf(result);

                  return Dismissible(
                    key: Key('backtest_${originalIndex}_${result.hashCode}'),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.delete, color: Colors.white),
                    ),
                    confirmDismiss: (direction) async {
                      return await showDialog(
                        context: context,
                        builder: (BuildContext context) {
                          return AlertDialog(
                            title: const Text('Delete Backtest'),
                            content: const Text(
                                'Are you sure you want to delete this backtest from history?'),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(context).pop(false),
                                child: const Text('Cancel'),
                              ),
                              ElevatedButton(
                                onPressed: () =>
                                    Navigator.of(context).pop(true),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.red,
                                  foregroundColor: Colors.white,
                                ),
                                child: const Text('Delete'),
                              ),
                            ],
                          );
                        },
                      );
                    },
                    onDismissed: (direction) {
                      final messenger = ScaffoldMessenger.of(context);
                      messenger.showSnackBar(
                        const SnackBar(content: Text('Backtest deleted')),
                      );
                      provider.deleteBacktestFromHistory(originalIndex);
                    },
                    child: Card(
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: InkWell(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => BacktestResultPage(
                                result: result,
                                user: widget.user,
                                userDocRef: widget.userDocRef,
                                brokerageUser: widget.brokerageUser,
                                service: widget.service,
                                onApplyConfig: (config) {
                                  if (widget.runTabKey?.currentState != null) {
                                    widget.runTabKey!.currentState!
                                        .loadConfig(config);
                                  }
                                  if (widget.tabController != null) {
                                    widget.tabController!.animateTo(0);
                                  }
                                  Navigator.pop(context);
                                },
                              ),
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: (result.totalReturnPercent == 0
                                              ? Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant
                                              : isProfit
                                                  ? Colors.green
                                                  : Colors.red)
                                          .withValues(alpha: 0.1),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Icon(
                                      result.totalReturnPercent == 0
                                          ? Icons.trending_flat
                                          : isProfit
                                              ? Icons.trending_up
                                              : Icons.trending_down,
                                      color: result.totalReturnPercent == 0
                                          ? Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant
                                          : isProfit
                                              ? Colors.green
                                              : Colors.red,
                                      size: 24,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                result.config.symbolFilter
                                                        .isEmpty
                                                    ? "Multi"
                                                    : result.config.symbolFilter
                                                                .length ==
                                                            1
                                                        ? result.config
                                                            .symbolFilter.first
                                                        : result
                                                                    .config
                                                                    .symbolFilter
                                                                    .length <=
                                                                3
                                                            ? result.config
                                                                .symbolFilter
                                                                .join(', ')
                                                            : '${result.config.symbolFilter.first} +${result.config.symbolFilter.length - 1}',
                                                style: const TextStyle(
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Chip(
                                              label: Text(
                                                result.config.interval,
                                                style: const TextStyle(
                                                    fontSize: 11),
                                              ),
                                              padding: EdgeInsets.zero,
                                              visualDensity:
                                                  VisualDensity.compact,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${result.config.startDate != null ? DateFormat('MMM dd, yyyy').format(result.config.startDate!) : 'N/A'} - ${result.config.endDate != null ? DateFormat('MMM dd, yyyy').format(result.config.endDate!) : 'N/A'}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '${result.totalReturnPercent > 0 ? '+' : ''}${result.totalReturnPercent.toStringAsFixed(2)}%',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.bold,
                                      color: result.totalReturnPercent == 0
                                          ? Theme.of(context)
                                              .colorScheme
                                              .onSurfaceVariant
                                          : isProfit
                                              ? Colors.green
                                              : Colors.red,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                children: [
                                  _buildHistoryMetric(
                                    Icons.analytics_outlined,
                                    '${result.totalTrades} ${result.totalTrades == 1 ? 'trade' : 'trades'}',
                                  ),
                                  const SizedBox(width: 16),
                                  _buildHistoryMetric(
                                    Icons.percent,
                                    '${(result.winRate * 100).toStringAsFixed(1)}% wins',
                                  ),
                                  const SizedBox(width: 16),
                                  _buildHistoryMetric(
                                    Icons.show_chart,
                                    'SR ${result.sharpeRatio.toStringAsFixed(2)}',
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHistoryMetric(IconData icon, String text) {
    final mutedColor = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: mutedColor),
        const SizedBox(width: 4),
        Text(
          text,
          style: TextStyle(
            fontSize: 12,
            color: mutedColor,
          ),
        ),
      ],
    );
  }
}

/// Tab for managing backtest templates
class _BacktestTemplatesTab extends StatefulWidget {
  final TabController? tabController;
  final GlobalKey<BacktestRunTabState>? runTabKey;
  final User? user;
  final DocumentReference<User>? userDocRef;
  final BrokerageUser? brokerageUser;
  final IBrokerageService? service;

  const _BacktestTemplatesTab({
    this.tabController,
    this.runTabKey,
    this.user,
    this.userDocRef,
    this.brokerageUser,
    this.service,
  });

  @override
  State<_BacktestTemplatesTab> createState() => _BacktestTemplatesTabState();
}

class _BacktestTemplatesTabState extends State<_BacktestTemplatesTab> {
  @override
  Widget build(BuildContext context) {
    return Consumer<BacktestingProvider>(
      builder: (context, provider, child) {
        if (provider.templates.isEmpty) {
          return const Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.bookmark_border, size: 64, color: Colors.grey),
                SizedBox(height: 16),
                Text('No saved templates'),
              ],
            ),
          );
        }

        return StrategyListWidget(
          strategies: provider.templates,
          allowDelete: true,
          onSelect: (TradeStrategyTemplate template) {
            _showTemplateDetailsSheet(context, template);
          },
          onDelete: (TradeStrategyTemplate template) async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (BuildContext dialogContext) {
                return AlertDialog(
                  title: const Text('Delete Template'),
                  content: Text(
                      'Are you sure you want to delete the template "${template.name}"?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(dialogContext).pop(false),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.of(dialogContext).pop(true),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Delete'),
                    ),
                  ],
                );
              },
            );

            if (confirmed == true) {
              await provider.deleteTemplate(template.id);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Template deleted')),
                );
              }
            }
          },
        );
      },
    );
  }

  void _showTemplateDetailsSheet(
      BuildContext context, TradeStrategyTemplate template) {
    TradeStrategyConfig? currentConfig;
    if (widget.runTabKey?.currentState != null) {
      currentConfig = widget.runTabKey!.currentState!.getStrategyConfig();
    }

    StrategyDetailsBottomSheet.showWithConfirmation(
      context: context,
      template: template,
      currentConfig: currentConfig,
      onConfirmLoad: (t) async {
        // Load template into Run tab via provider
        final provider =
            Provider.of<BacktestingProvider>(context, listen: false);

        // Set pending template and update usage
        provider.setPendingTemplate(t);
        await provider.updateTemplateUsage(t.id);

        // Switch to Run tab
        if (widget.tabController != null) {
          widget.tabController!.animateTo(0);
        }

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Loaded template: ${t.name}'),
            ),
          );
        }
      },
      onSearch: () {
        if (widget.user != null && widget.userDocRef != null) {
          final initialIndicators = template.config.enabledIndicators.entries
              .where((e) => e.value)
              .fold<Map<String, String>>({}, (prev, element) {
            prev[element.key] = "BUY";
            // _indicatorNames[element.key] ?? element.key.toUpperCase();
            return prev;
          });

          Navigator.pop(context); // Close sheet
          Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (context) => TradeSignalsPage(
                        user: widget.user,
                        userDocRef: widget.userDocRef,
                        brokerageUser: widget.brokerageUser,
                        service: widget.service,
                        analytics: MyApp.analytics,
                        observer: MyApp.observer,
                        generativeService: GenerativeService(),
                        initialIndicators: initialIndicators,
                        strategyTemplate: template,
                      )));
        } else {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Please log in for signal search.')),
          );
        }
      },
    );
  }
}

/// Data class for equity chart points
class EquityPoint {
  final DateTime timestamp;
  final double equity;

  EquityPoint(this.timestamp, this.equity);
}

class _TradeMarker {
  _TradeMarker(
      {required this.timestamp, required this.equity, required this.color});

  final DateTime timestamp;
  final double equity;
  final charts.Color color;
}

class _BacktestConfigSection extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;
  final bool initiallyExpanded;

  const _BacktestConfigSection({
    required this.title,
    required this.icon,
    required this.children,
    this.initiallyExpanded = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: Material(
          type: MaterialType.transparency,
          child: ExpansionTile(
            initiallyExpanded: initiallyExpanded,
            title: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            leading: Icon(
              icon,
              color: Theme.of(context).colorScheme.primary,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
            children: children,
          ),
        ),
      ),
    );
  }
}
