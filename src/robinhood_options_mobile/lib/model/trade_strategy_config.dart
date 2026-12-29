import 'exit_stage.dart';
import 'custom_indicator_config.dart';

/// How automated BUY entries respond when the macro regime is RISK_OFF.
enum MacroRiskOffPolicy {
  ignore,
  reduceSize,
  blockEntries;

  String get label {
    switch (this) {
      case MacroRiskOffPolicy.ignore:
        return 'Ignore';
      case MacroRiskOffPolicy.reduceSize:
        return 'Reduce Size';
      case MacroRiskOffPolicy.blockEntries:
        return 'Block Entries';
    }
  }

  String get description {
    switch (this) {
      case MacroRiskOffPolicy.ignore:
        return 'Continue opening BUY orders normally even during defensive (Risk-Off) market conditions.';
      case MacroRiskOffPolicy.reduceSize:
        return 'Scale down BUY position sizes by a set percentage during defensive (Risk-Off) market conditions to manage risk.';
      case MacroRiskOffPolicy.blockEntries:
        return 'Halt all new automated BUY orders while the broad market is in a defensive (Risk-Off) regime.';
    }
  }
}

/// Trade sizing calculation mode.
enum PositionSizingMode {
  fixedShares,
  targetDollar,
  dynamicRisk;

  String get label {
    switch (this) {
      case PositionSizingMode.fixedShares:
        return 'Fixed Shares';
      case PositionSizingMode.targetDollar:
        return 'Target Dollar';
      case PositionSizingMode.dynamicRisk:
        return 'Dynamic Risk %';
    }
  }

  String get description {
    switch (this) {
      case PositionSizingMode.fixedShares:
        return 'Trade an exact number of shares per order.';
      case PositionSizingMode.targetDollar:
        return 'Trade an exact dollar amount per order (shares = floor(targetDollar / price)).';
      case PositionSizingMode.dynamicRisk:
        return 'Risk a fixed percentage of account equity per trade based on ATR volatility stop distance.';
    }
  }
}

/// Trade sizing calculation mode (per-order sizing).
typedef TradeSizingMode = PositionSizingMode;

/// Position limit mode (binary option for cumulative position ceiling).
enum PositionLimitMode {
  maxShares,
  maxPercent;

  String get label {
    switch (this) {
      case PositionLimitMode.maxShares:
        return 'Max Shares';
      case PositionLimitMode.maxPercent:
        return 'Max Portfolio %';
    }
  }

  String get description {
    switch (this) {
      case PositionLimitMode.maxShares:
        return 'Cap maximum cumulative shares held in any single stock.';
      case PositionLimitMode.maxPercent:
        return 'Cap maximum percentage of portfolio equity held in any single stock.';
    }
  }
}

class TradeStrategyConfig {
  final DateTime? startDate;
  final DateTime? endDate;
  final double? initialCapital;
  final String interval; // '1d', '1h', '15m'
  final Map<String, bool> enabledIndicators;
  final Map<String, String> indicatorReasons;
  final int tradeQuantity;
  final double takeProfitPercent;
  final double stopLossPercent;
  final bool trailingStopEnabled;
  final double trailingStopPercent;
  final int rsiPeriod;
  final int rocPeriod;
  final int smaPeriodFast;
  final int smaPeriodSlow;
  final String marketIndexSymbol;
  final int maxPositionSize;
  final double maxPortfolioConcentration;
  final double totalCapitalBudgetPercent;
  final int dailyTradeLimit;

  // Advanced Auto-Trading Alignment
  final double minSignalStrength;
  final bool requireAllIndicatorsGreen;
  final bool timeBasedExitEnabled;
  final int timeBasedExitMinutes;
  final bool marketCloseExitEnabled;
  final int marketCloseExitMinutes;
  final bool enablePartialExits;
  final List<ExitStage> exitStages;
  final PositionSizingMode positionSizingMode;
  final PositionLimitMode positionLimitMode;
  final double targetDollarAllocation;
  final bool enableDynamicPositionSizing;
  final double riskPerTrade;
  final double atrMultiplier;
  final List<CustomIndicatorConfig> customIndicators;
  final List<String> symbolFilter;

  TradeSizingMode get tradeSizingMode => positionSizingMode;
  bool get isMaxSharesPositionLimit =>
      positionLimitMode == PositionLimitMode.maxShares;
  bool get isMaxPercentPositionLimit =>
      positionLimitMode == PositionLimitMode.maxPercent;

  bool get isDynamicSizing =>
      positionSizingMode == PositionSizingMode.dynamicRisk ||
      enableDynamicPositionSizing;
  bool get isTargetDollar =>
      positionSizingMode == PositionSizingMode.targetDollar;
  bool get isFixedShares =>
      positionSizingMode == PositionSizingMode.fixedShares &&
      !enableDynamicPositionSizing;

  // Advanced Risk Controls
  final bool enableSectorLimits;
  final double maxSectorExposure;
  final bool enableCorrelationChecks;
  final double maxCorrelation;
  final bool enableVolatilityFilters;
  final double minVolatility;
  final double maxVolatility;
  final bool enableDrawdownProtection;
  final double maxDrawdown;
  final bool reduceSizeOnRiskOff;
  final MacroRiskOffPolicy macroRiskOffPolicy;
  final double riskOffSizeReduction;

  // Technical Exits
  final bool rsiExitEnabled;
  final double rsiExitThreshold;
  final bool signalStrengthExitEnabled;
  final double signalStrengthExitThreshold;
  final bool gexExitEnabled;
  final bool enableGexGammaFlipGate;
  final bool enableSmartMoneyGate;
  final bool enableEarningsBlackoutGate;
  final double gexExitThreshold;

  // 5-Tier GEX Sequential Stop Queue
  final bool enableGexStructuralStops; // Stop 1: Spot < nTrans
  final bool enableTrailingPeakStop; // Stop 2: Drawdown from peak gain
  final double trailingPeakStopPercent; // default: 20.0% giveback of max gain
  final bool
      enableTimeThetaStop; // Stop 3: DTE < minDteStopDays or stalled sessions
  final int minDteStopDays; // default: 14 days
  final int stalledSessionsStopLimit; // default: 10 sessions
  final bool enableMacroRegimeStop; // Stop 4: Bearish / Defensive macro regime
  final bool enableCatastrophicStop; // Stop 5: Hard catastrophic stop
  final double catastrophicStopPercent; // default: 50.0%

  // Volatility-Adaptive Dynamic ATR Stops & Profit Ratchet
  final bool dynamicAtrStopsEnabled;
  final double atrStopMultiplier; // default: 1.5x ATR stop distance
  final double atrProfitMultiplier; // default: 3.0x ATR profit target
  final bool
      atrRatchetEnabled; // default: true (compression widen / expansion tighten)

  // Backtest Execution Realism & Friction
  final double commissionPerOrder;
  final double commissionPerShare;
  final double slippageBps;
  final String fillMode; // 'close' | 'nextOpen'
  final bool intraBarStopsEnabled;

  // Added copyWith method to support usage in AgenticTradingConfig
  TradeStrategyConfig copyWith({
    DateTime? startDate,
    DateTime? endDate,
    double? initialCapital,
    String? interval,
    Map<String, bool>? enabledIndicators,
    Map<String, String>? indicatorReasons,
    int? tradeQuantity,
    double? takeProfitPercent,
    double? stopLossPercent,
    bool? trailingStopEnabled,
    double? trailingStopPercent,
    int? rsiPeriod,
    int? rocPeriod,
    int? smaPeriodFast,
    int? smaPeriodSlow,
    String? marketIndexSymbol,
    int? maxPositionSize,
    double? maxPortfolioConcentration,
    double? totalCapitalBudgetPercent,
    int? dailyTradeLimit,
    double? minSignalStrength,
    bool? requireAllIndicatorsGreen,
    bool? timeBasedExitEnabled,
    int? timeBasedExitMinutes,
    bool? marketCloseExitEnabled,
    int? marketCloseExitMinutes,
    bool? enablePartialExits,
    List<ExitStage>? exitStages,
    PositionSizingMode? positionSizingMode,
    PositionLimitMode? positionLimitMode,
    double? targetDollarAllocation,
    bool? enableDynamicPositionSizing,
    double? riskPerTrade,
    double? atrMultiplier,
    List<CustomIndicatorConfig>? customIndicators,
    List<String>? symbolFilter,
    bool? enableSectorLimits,
    double? maxSectorExposure,
    bool? enableCorrelationChecks,
    double? maxCorrelation,
    bool? enableVolatilityFilters,
    double? minVolatility,
    double? maxVolatility,
    bool? enableDrawdownProtection,
    double? maxDrawdown,
    bool? reduceSizeOnRiskOff,
    MacroRiskOffPolicy? macroRiskOffPolicy,
    double? riskOffSizeReduction,
    bool? rsiExitEnabled,
    double? rsiExitThreshold,
    bool? signalStrengthExitEnabled,
    double? signalStrengthExitThreshold,
    bool? gexExitEnabled,
    bool? enableGexGammaFlipGate,
    bool? enableSmartMoneyGate,
    bool? enableEarningsBlackoutGate,
    double? gexExitThreshold,
    bool? enableGexStructuralStops,
    bool? enableTrailingPeakStop,
    double? trailingPeakStopPercent,
    bool? enableTimeThetaStop,
    int? minDteStopDays,
    int? stalledSessionsStopLimit,
    bool? enableMacroRegimeStop,
    bool? enableCatastrophicStop,
    double? catastrophicStopPercent,
    bool? dynamicAtrStopsEnabled,
    double? atrStopMultiplier,
    double? atrProfitMultiplier,
    bool? atrRatchetEnabled,
    double? commissionPerOrder,
    double? commissionPerShare,
    double? slippageBps,
    String? fillMode,
    bool? intraBarStopsEnabled,
  }) {
    return TradeStrategyConfig(
      startDate: startDate ?? this.startDate,
      endDate: endDate ?? this.endDate,
      initialCapital: initialCapital ?? this.initialCapital,
      interval: interval ?? this.interval,
      enabledIndicators:
          enabledIndicators ?? Map<String, bool>.from(this.enabledIndicators),
      indicatorReasons:
          indicatorReasons ?? Map<String, String>.from(this.indicatorReasons),
      tradeQuantity: tradeQuantity ?? this.tradeQuantity,
      takeProfitPercent: takeProfitPercent ?? this.takeProfitPercent,
      stopLossPercent: stopLossPercent ?? this.stopLossPercent,
      trailingStopEnabled: trailingStopEnabled ?? this.trailingStopEnabled,
      trailingStopPercent: trailingStopPercent ?? this.trailingStopPercent,
      rocPeriod: rocPeriod ?? this.rocPeriod,
      rsiPeriod: rsiPeriod ?? this.rsiPeriod,
      smaPeriodFast: smaPeriodFast ?? this.smaPeriodFast,
      smaPeriodSlow: smaPeriodSlow ?? this.smaPeriodSlow,
      marketIndexSymbol: marketIndexSymbol ?? this.marketIndexSymbol,
      maxPositionSize: maxPositionSize ?? this.maxPositionSize,
      maxPortfolioConcentration:
          maxPortfolioConcentration ?? this.maxPortfolioConcentration,
      totalCapitalBudgetPercent:
          totalCapitalBudgetPercent ?? this.totalCapitalBudgetPercent,
      dailyTradeLimit: dailyTradeLimit ?? this.dailyTradeLimit,
      minSignalStrength: minSignalStrength ?? this.minSignalStrength,
      requireAllIndicatorsGreen:
          requireAllIndicatorsGreen ?? this.requireAllIndicatorsGreen,
      timeBasedExitEnabled: timeBasedExitEnabled ?? this.timeBasedExitEnabled,
      timeBasedExitMinutes: timeBasedExitMinutes ?? this.timeBasedExitMinutes,
      marketCloseExitEnabled:
          marketCloseExitEnabled ?? this.marketCloseExitEnabled,
      marketCloseExitMinutes:
          marketCloseExitMinutes ?? this.marketCloseExitMinutes,
      enablePartialExits: enablePartialExits ?? this.enablePartialExits,
      exitStages: exitStages ?? List.from(this.exitStages),
      positionSizingMode: positionSizingMode ?? this.positionSizingMode,
      positionLimitMode: positionLimitMode ?? this.positionLimitMode,
      targetDollarAllocation:
          targetDollarAllocation ?? this.targetDollarAllocation,
      enableDynamicPositionSizing:
          enableDynamicPositionSizing ?? this.enableDynamicPositionSizing,
      riskPerTrade: riskPerTrade ?? this.riskPerTrade,
      atrMultiplier: atrMultiplier ?? this.atrMultiplier,
      customIndicators: customIndicators ?? List.from(this.customIndicators),
      symbolFilter: symbolFilter ?? List.from(this.symbolFilter),
      enableSectorLimits: enableSectorLimits ?? this.enableSectorLimits,
      maxSectorExposure: maxSectorExposure ?? this.maxSectorExposure,
      enableCorrelationChecks:
          enableCorrelationChecks ?? this.enableCorrelationChecks,
      maxCorrelation: maxCorrelation ?? this.maxCorrelation,
      enableVolatilityFilters:
          enableVolatilityFilters ?? this.enableVolatilityFilters,
      minVolatility: minVolatility ?? this.minVolatility,
      maxVolatility: maxVolatility ?? this.maxVolatility,
      enableDrawdownProtection:
          enableDrawdownProtection ?? this.enableDrawdownProtection,
      maxDrawdown: maxDrawdown ?? this.maxDrawdown,
      reduceSizeOnRiskOff: reduceSizeOnRiskOff,
      macroRiskOffPolicy: macroRiskOffPolicy ??
          (reduceSizeOnRiskOff != null
              ? (reduceSizeOnRiskOff
                  ? MacroRiskOffPolicy.reduceSize
                  : MacroRiskOffPolicy.ignore)
              : this.macroRiskOffPolicy),
      riskOffSizeReduction: riskOffSizeReduction ?? this.riskOffSizeReduction,
      rsiExitEnabled: rsiExitEnabled ?? this.rsiExitEnabled,
      rsiExitThreshold: rsiExitThreshold ?? this.rsiExitThreshold,
      signalStrengthExitEnabled:
          signalStrengthExitEnabled ?? this.signalStrengthExitEnabled,
      signalStrengthExitThreshold:
          signalStrengthExitThreshold ?? this.signalStrengthExitThreshold,
      gexExitEnabled: gexExitEnabled ?? this.gexExitEnabled,
      enableGexGammaFlipGate:
          enableGexGammaFlipGate ?? this.enableGexGammaFlipGate,
      enableSmartMoneyGate: enableSmartMoneyGate ?? this.enableSmartMoneyGate,
      enableEarningsBlackoutGate:
          enableEarningsBlackoutGate ?? this.enableEarningsBlackoutGate,
      gexExitThreshold: gexExitThreshold ?? this.gexExitThreshold,
      enableGexStructuralStops:
          enableGexStructuralStops ?? this.enableGexStructuralStops,
      enableTrailingPeakStop:
          enableTrailingPeakStop ?? this.enableTrailingPeakStop,
      trailingPeakStopPercent:
          trailingPeakStopPercent ?? this.trailingPeakStopPercent,
      enableTimeThetaStop: enableTimeThetaStop ?? this.enableTimeThetaStop,
      minDteStopDays: minDteStopDays ?? this.minDteStopDays,
      stalledSessionsStopLimit:
          stalledSessionsStopLimit ?? this.stalledSessionsStopLimit,
      enableMacroRegimeStop:
          enableMacroRegimeStop ?? this.enableMacroRegimeStop,
      enableCatastrophicStop:
          enableCatastrophicStop ?? this.enableCatastrophicStop,
      catastrophicStopPercent:
          catastrophicStopPercent ?? this.catastrophicStopPercent,
      dynamicAtrStopsEnabled:
          dynamicAtrStopsEnabled ?? this.dynamicAtrStopsEnabled,
      atrStopMultiplier: atrStopMultiplier ?? this.atrStopMultiplier,
      atrProfitMultiplier: atrProfitMultiplier ?? this.atrProfitMultiplier,
      atrRatchetEnabled: atrRatchetEnabled ?? this.atrRatchetEnabled,
      commissionPerOrder: commissionPerOrder ?? this.commissionPerOrder,
      commissionPerShare: commissionPerShare ?? this.commissionPerShare,
      slippageBps: slippageBps ?? this.slippageBps,
      fillMode: fillMode ?? this.fillMode,
      intraBarStopsEnabled: intraBarStopsEnabled ?? this.intraBarStopsEnabled,
    );
  }

  TradeStrategyConfig({
    this.startDate,
    this.endDate,
    this.initialCapital = 10000.0,
    this.interval = '1d',
    Map<String, bool>? enabledIndicators,
    Map<String, String>? indicatorReasons,
    this.tradeQuantity = 1,
    this.takeProfitPercent = 10.0,
    this.stopLossPercent = 5.0,
    this.trailingStopEnabled = false,
    this.rocPeriod = 9,
    this.trailingStopPercent = 5.0,
    this.rsiPeriod = 14,
    this.smaPeriodFast = 10,
    this.smaPeriodSlow = 30,
    this.marketIndexSymbol = 'SPY',
    this.maxPositionSize = 100,
    this.maxPortfolioConcentration = 0.5,
    this.totalCapitalBudgetPercent = 0.5,
    this.dailyTradeLimit = 5,
    this.minSignalStrength = 50.0,
    this.requireAllIndicatorsGreen = false,
    this.timeBasedExitEnabled = false,
    this.timeBasedExitMinutes = 120,
    this.marketCloseExitEnabled = false,
    this.marketCloseExitMinutes = 15,
    this.enablePartialExits = false,
    this.exitStages = const [],
    PositionSizingMode? positionSizingMode,
    this.positionLimitMode = PositionLimitMode.maxShares,
    this.targetDollarAllocation = 500.0,
    bool enableDynamicPositionSizing = false,
    this.riskPerTrade = 0.01,
    this.atrMultiplier = 2.0,
    this.customIndicators = const [],
    this.symbolFilter = const [],
    this.enableSectorLimits = false,
    this.maxSectorExposure = 0.2,
    this.enableCorrelationChecks = false,
    this.maxCorrelation = 0.8,
    this.enableVolatilityFilters = false,
    this.minVolatility = 0.1,
    this.maxVolatility = 0.5,
    this.enableDrawdownProtection = false,
    this.maxDrawdown = 0.05,
    bool? reduceSizeOnRiskOff,
    MacroRiskOffPolicy? macroRiskOffPolicy,
    this.riskOffSizeReduction = 0.5,
    this.rsiExitEnabled = false,
    this.rsiExitThreshold = 80.0,
    this.signalStrengthExitEnabled = false,
    this.signalStrengthExitThreshold = 40.0,
    this.gexExitEnabled = false,
    this.enableGexGammaFlipGate = false,
    this.enableSmartMoneyGate = false,
    this.enableEarningsBlackoutGate = false,
    this.gexExitThreshold = 0.0,
    this.enableGexStructuralStops = false,
    this.enableTrailingPeakStop = false,
    this.trailingPeakStopPercent = 20.0,
    this.enableTimeThetaStop = false,
    this.minDteStopDays = 14,
    this.stalledSessionsStopLimit = 10,
    this.enableMacroRegimeStop = false,
    this.enableCatastrophicStop = false,
    this.catastrophicStopPercent = 50.0,
    this.dynamicAtrStopsEnabled = false,
    this.atrStopMultiplier = 1.5,
    this.atrProfitMultiplier = 3.0,
    this.atrRatchetEnabled = true,
    this.commissionPerOrder = 0.0,
    this.commissionPerShare = 0.0,
    this.slippageBps = 0.0,
    this.fillMode = 'close',
    this.intraBarStopsEnabled = false,
  })  : positionSizingMode = positionSizingMode ??
            (enableDynamicPositionSizing
                ? PositionSizingMode.dynamicRisk
                : PositionSizingMode.fixedShares),
        enableDynamicPositionSizing = positionSizingMode != null
            ? (positionSizingMode == PositionSizingMode.dynamicRisk)
            : enableDynamicPositionSizing,
        macroRiskOffPolicy = macroRiskOffPolicy ??
            ((reduceSizeOnRiskOff ?? false)
                ? MacroRiskOffPolicy.reduceSize
                : MacroRiskOffPolicy.ignore),
        reduceSizeOnRiskOff = macroRiskOffPolicy != null
            ? macroRiskOffPolicy == MacroRiskOffPolicy.reduceSize
            : (reduceSizeOnRiskOff ?? false),
        enabledIndicators = {
          // Default indicator settings need to be off for safety,
          //some strategies don't explicitly enable indicators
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
          'roc': false,
          'cci': false,
          'parabolicSar': false,
          'chaikinMoneyFlow': false,
          'fibonacciRetracements': false,
          'pivotPoints': false,
          'gammaExposure': false,
        }..addAll(enabledIndicators ?? {}),
        indicatorReasons = indicatorReasons ?? {};

  Map<String, dynamic> toJson() => {
        if (startDate != null) 'startDate': startDate!.toIso8601String(),
        if (endDate != null) 'endDate': endDate!.toIso8601String(),
        'initialCapital': initialCapital,
        'interval': interval,
        'enabledIndicators': enabledIndicators,
        'indicatorReasons': indicatorReasons,
        'tradeQuantity': tradeQuantity,
        'takeProfitPercent': takeProfitPercent,
        'stopLossPercent': stopLossPercent,
        'trailingStopEnabled': trailingStopEnabled,
        'rocPeriod': rocPeriod,
        'trailingStopPercent': trailingStopPercent,
        'rsiPeriod': rsiPeriod,
        'smaPeriodFast': smaPeriodFast,
        'smaPeriodSlow': smaPeriodSlow,
        'marketIndexSymbol': marketIndexSymbol,
        'maxPositionSize': maxPositionSize,
        'maxPortfolioConcentration': maxPortfolioConcentration,
        'totalCapitalBudgetPercent': totalCapitalBudgetPercent,
        'dailyTradeLimit': dailyTradeLimit,
        'minSignalStrength': minSignalStrength,
        'requireAllIndicatorsGreen': requireAllIndicatorsGreen,
        'timeBasedExitEnabled': timeBasedExitEnabled,
        'timeBasedExitMinutes': timeBasedExitMinutes,
        'marketCloseExitEnabled': marketCloseExitEnabled,
        'marketCloseExitMinutes': marketCloseExitMinutes,
        'enablePartialExits': enablePartialExits,
        'exitStages': exitStages.map((e) => e.toJson()).toList(),
        'positionSizingMode': positionSizingMode.name,
        'positionLimitMode': positionLimitMode.name,
        'targetDollarAllocation': targetDollarAllocation,
        'enableDynamicPositionSizing': enableDynamicPositionSizing,
        'riskPerTrade': riskPerTrade,
        'atrMultiplier': atrMultiplier,
        'customIndicators': customIndicators.map((e) => e.toJson()).toList(),
        'symbolFilter': symbolFilter,
        'enableSectorLimits': enableSectorLimits,
        'maxSectorExposure': maxSectorExposure,
        'enableCorrelationChecks': enableCorrelationChecks,
        'maxCorrelation': maxCorrelation,
        'enableVolatilityFilters': enableVolatilityFilters,
        'minVolatility': minVolatility,
        'maxVolatility': maxVolatility,
        'enableDrawdownProtection': enableDrawdownProtection,
        'maxDrawdown': maxDrawdown,
        'reduceSizeOnRiskOff': reduceSizeOnRiskOff,
        'macroRiskOffPolicy': macroRiskOffPolicy.name,
        'riskOffSizeReduction': riskOffSizeReduction,
        'rsiExitEnabled': rsiExitEnabled,
        'rsiExitThreshold': rsiExitThreshold,
        'signalStrengthExitEnabled': signalStrengthExitEnabled,
        'signalStrengthExitThreshold': signalStrengthExitThreshold,
        'gexExitEnabled': gexExitEnabled,
        'enableGexGammaFlipGate': enableGexGammaFlipGate,
        'enableSmartMoneyGate': enableSmartMoneyGate,
        'enableEarningsBlackoutGate': enableEarningsBlackoutGate,
        'gexExitThreshold': gexExitThreshold,
        'enableGexStructuralStops': enableGexStructuralStops,
        'enableTrailingPeakStop': enableTrailingPeakStop,
        'trailingPeakStopPercent': trailingPeakStopPercent,
        'enableTimeThetaStop': enableTimeThetaStop,
        'minDteStopDays': minDteStopDays,
        'stalledSessionsStopLimit': stalledSessionsStopLimit,
        'enableMacroRegimeStop': enableMacroRegimeStop,
        'enableCatastrophicStop': enableCatastrophicStop,
        'catastrophicStopPercent': catastrophicStopPercent,
        'dynamicAtrStopsEnabled': dynamicAtrStopsEnabled,
        'atrStopMultiplier': atrStopMultiplier,
        'atrProfitMultiplier': atrProfitMultiplier,
        'atrRatchetEnabled': atrRatchetEnabled,
        'commissionPerOrder': commissionPerOrder,
        'commissionPerShare': commissionPerShare,
        'slippageBps': slippageBps,
        'fillMode': fillMode,
        'intraBarStopsEnabled': intraBarStopsEnabled,
      };

  factory TradeStrategyConfig.fromJson(Map<String, dynamic> json) =>
      TradeStrategyConfig(
        startDate: json['startDate'] != null
            ? DateTime.parse(json['startDate'] as String)
            : null,
        endDate: json['endDate'] != null
            ? DateTime.parse(json['endDate'] as String)
            : null,
        initialCapital: (json['initialCapital'] as num?)?.toDouble() ?? 10000.0,
        interval: json['interval'] as String? ?? '1d',
        enabledIndicators: _parseEnabledIndicators(json['enabledIndicators']),
        indicatorReasons: json['indicatorReasons'] != null
            ? Map<String, String>.from(json['indicatorReasons'] as Map)
            : {},
        tradeQuantity: json['tradeQuantity'] as int? ?? 1,
        takeProfitPercent:
            (json['takeProfitPercent'] as num?)?.toDouble() ?? 10.0,
        stopLossPercent: (json['stopLossPercent'] as num?)?.toDouble() ?? 5.0,
        trailingStopEnabled: json['trailingStopEnabled'] as bool? ?? false,
        rocPeriod: json['rocPeriod'] as int? ?? 9,
        trailingStopPercent:
            (json['trailingStopPercent'] as num?)?.toDouble() ?? 5.0,
        rsiPeriod: json['rsiPeriod'] as int? ?? 14,
        smaPeriodFast: json['smaPeriodFast'] as int? ?? 10,
        smaPeriodSlow: json['smaPeriodSlow'] as int? ?? 30,
        marketIndexSymbol: json['marketIndexSymbol'] as String? ?? 'SPY',
        maxPositionSize: json['maxPositionSize'] as int? ?? 100,
        maxPortfolioConcentration:
            (json['maxPortfolioConcentration'] as num?)?.toDouble() ?? 0.5,
        totalCapitalBudgetPercent:
            (json['totalCapitalBudgetPercent'] as num?)?.toDouble() ?? 0.5,
        dailyTradeLimit: json['dailyTradeLimit'] as int? ?? 5,
        minSignalStrength:
            (json['minSignalStrength'] as num?)?.toDouble() ?? 50.0,
        requireAllIndicatorsGreen:
            json['requireAllIndicatorsGreen'] as bool? ?? false,
        timeBasedExitEnabled: json['timeBasedExitEnabled'] as bool? ?? false,
        timeBasedExitMinutes: json['timeBasedExitMinutes'] as int? ?? 120,
        marketCloseExitEnabled:
            json['marketCloseExitEnabled'] as bool? ?? false,
        marketCloseExitMinutes: json['marketCloseExitMinutes'] as int? ?? 15,
        enablePartialExits: json['enablePartialExits'] as bool? ?? false,
        exitStages: (json['exitStages'] as List<dynamic>?)
                ?.map((e) =>
                    ExitStage.fromJson(Map<String, dynamic>.from(e as Map)))
                .toList() ??
            [],
        positionSizingMode: _parsePositionSizingMode(
            json['positionSizingMode'], json['enableDynamicPositionSizing']),
        positionLimitMode: _parsePositionLimitMode(json['positionLimitMode']),
        targetDollarAllocation:
            (json['targetDollarAllocation'] as num?)?.toDouble() ?? 500.0,
        enableDynamicPositionSizing:
            json['enableDynamicPositionSizing'] as bool? ?? false,
        riskPerTrade: (json['riskPerTrade'] as num?)?.toDouble() ?? 0.01,
        atrMultiplier: (json['atrMultiplier'] as num?)?.toDouble() ?? 2.0,
        customIndicators: (json['customIndicators'] as List<dynamic>?)
                ?.map((e) => CustomIndicatorConfig.fromJson(
                    Map<String, dynamic>.from(e as Map)))
                .toList() ??
            [],
        symbolFilter: (json['symbolFilter'] as List<dynamic>?)
                ?.map((e) => e as String)
                .toList() ??
            [],
        enableSectorLimits: json['enableSectorLimits'] as bool? ?? false,
        maxSectorExposure:
            (json['maxSectorExposure'] as num?)?.toDouble() ?? 0.2,
        enableCorrelationChecks:
            json['enableCorrelationChecks'] as bool? ?? false,
        maxCorrelation: (json['maxCorrelation'] as num?)?.toDouble() ?? 0.8,
        enableVolatilityFilters:
            json['enableVolatilityFilters'] as bool? ?? false,
        minVolatility: (json['minVolatility'] as num?)?.toDouble() ?? 0.1,
        maxVolatility: (json['maxVolatility'] as num?)?.toDouble() ?? 0.5,
        enableDrawdownProtection:
            json['enableDrawdownProtection'] as bool? ?? false,
        maxDrawdown: (json['maxDrawdown'] as num?)?.toDouble() ?? 0.05,
        reduceSizeOnRiskOff: json['reduceSizeOnRiskOff'] as bool? ?? false,
        macroRiskOffPolicy: _parseMacroRiskOffPolicy(
            json['macroRiskOffPolicy'], json['reduceSizeOnRiskOff']),
        riskOffSizeReduction:
            (json['riskOffSizeReduction'] as num?)?.toDouble() ?? 0.5,
        rsiExitEnabled: json['rsiExitEnabled'] as bool? ?? false,
        rsiExitThreshold:
            (json['rsiExitThreshold'] as num?)?.toDouble() ?? 80.0,
        signalStrengthExitEnabled:
            json['signalStrengthExitEnabled'] as bool? ?? false,
        signalStrengthExitThreshold:
            (json['signalStrengthExitThreshold'] as num?)?.toDouble() ?? 40.0,
        gexExitEnabled: json['gexExitEnabled'] as bool? ?? false,
        enableGexGammaFlipGate:
            json['enableGexGammaFlipGate'] as bool? ?? false,
        enableSmartMoneyGate: json['enableSmartMoneyGate'] as bool? ?? false,
        enableEarningsBlackoutGate:
            json['enableEarningsBlackoutGate'] as bool? ?? false,
        gexExitThreshold: (json['gexExitThreshold'] as num?)?.toDouble() ?? 0.0,
        enableGexStructuralStops:
            json['enableGexStructuralStops'] as bool? ?? false,
        enableTrailingPeakStop:
            json['enableTrailingPeakStop'] as bool? ?? false,
        trailingPeakStopPercent:
            (json['trailingPeakStopPercent'] as num?)?.toDouble() ?? 20.0,
        enableTimeThetaStop: json['enableTimeThetaStop'] as bool? ?? false,
        minDteStopDays: json['minDteStopDays'] as int? ?? 14,
        stalledSessionsStopLimit:
            json['stalledSessionsStopLimit'] as int? ?? 10,
        enableMacroRegimeStop: json['enableMacroRegimeStop'] as bool? ?? false,
        enableCatastrophicStop:
            json['enableCatastrophicStop'] as bool? ?? false,
        catastrophicStopPercent:
            (json['catastrophicStopPercent'] as num?)?.toDouble() ?? 50.0,
        dynamicAtrStopsEnabled:
            json['dynamicAtrStopsEnabled'] as bool? ?? false,
        atrStopMultiplier:
            (json['atrStopMultiplier'] as num?)?.toDouble() ?? 1.5,
        atrProfitMultiplier:
            (json['atrProfitMultiplier'] as num?)?.toDouble() ?? 3.0,
        atrRatchetEnabled: json['atrRatchetEnabled'] as bool? ?? true,
        commissionPerOrder:
            (json['commissionPerOrder'] as num?)?.toDouble() ?? 0.0,
        commissionPerShare:
            (json['commissionPerShare'] as num?)?.toDouble() ?? 0.0,
        slippageBps: (json['slippageBps'] as num?)?.toDouble() ?? 0.0,
        fillMode: json['fillMode'] == 'nextOpen' ? 'nextOpen' : 'close',
        intraBarStopsEnabled: json['intraBarStopsEnabled'] as bool? ?? false,
      );

  Map<String, String> getDifferences(TradeStrategyConfig other) {
    final diffs = <String, String>{};

    void check<T>(String name, T currentVal, T newVal) {
      if (currentVal != newVal) {
        diffs[name] = 'From: $currentVal\nTo: $newVal';
      }
    }

    check('Min Signal Strength', other.minSignalStrength, minSignalStrength);
    check('Require All Indicators Green', other.requireAllIndicatorsGreen,
        requireAllIndicatorsGreen);

    // Indicators
    final allKeys = {
      ...enabledIndicators.keys,
      ...other.enabledIndicators.keys
    };
    final changedIndicators = <String>[];
    for (var key in allKeys) {
      final current = other.enabledIndicators[key] ?? false;
      final next = enabledIndicators[key] ?? false;
      if (current != next) {
        changedIndicators.add('$key: $current -> $next');
      }
    }
    if (changedIndicators.isNotEmpty) {
      diffs['Enabled Indicators'] = changedIndicators.join('\n');
    }

    check('Interval', other.interval, interval);
    check('Take Profit %', other.takeProfitPercent, takeProfitPercent);
    check('Stop Loss %', other.stopLossPercent, stopLossPercent);
    check('Trailing Stop Enabled', other.trailingStopEnabled,
        trailingStopEnabled);
    check('Trailing Stop %', other.trailingStopPercent, trailingStopPercent);
    check('RSI Period', other.rsiPeriod, rsiPeriod);
    check('ROC Period', other.rocPeriod, rocPeriod);
    check('SMA Fast', other.smaPeriodFast, smaPeriodFast);
    check('SMA Slow', other.smaPeriodSlow, smaPeriodSlow);
    check('Initial Capital', other.initialCapital, initialCapital);
    check('Trade Quantity', other.tradeQuantity, tradeQuantity);
    check('Max Pos Size', other.maxPositionSize, maxPositionSize);
    check('Max Concentration', other.maxPortfolioConcentration,
        maxPortfolioConcentration);
    check('Daily Trade Limit', other.dailyTradeLimit, dailyTradeLimit);

    // Technical Exits
    check('RSI Exit', other.rsiExitEnabled, rsiExitEnabled);
    check('RSI Threshold', other.rsiExitThreshold, rsiExitThreshold);
    check('Strength Exit', other.signalStrengthExitEnabled,
        signalStrengthExitEnabled);
    check('Strength Threshold', other.signalStrengthExitThreshold,
        signalStrengthExitThreshold);
    check('GEX Exit', other.gexExitEnabled, gexExitEnabled);
    check(
      'GEX Gamma Flip Gate',
      other.enableGexGammaFlipGate,
      enableGexGammaFlipGate,
    );
    check(
      'Smart Money Gate',
      other.enableSmartMoneyGate,
      enableSmartMoneyGate,
    );
    check(
      'Earnings Blackout Gate',
      other.enableEarningsBlackoutGate,
      enableEarningsBlackoutGate,
    );
    check('GEX Threshold', other.gexExitThreshold, gexExitThreshold);

    // Advanced Logic
    check('Trade Sizing Mode', other.positionSizingMode.label,
        positionSizingMode.label);
    check('Position Limit Mode', other.positionLimitMode.label,
        positionLimitMode.label);
    check('Target Dollar Allocation', other.targetDollarAllocation,
        targetDollarAllocation);
    check('Dynamic Sizing', other.enableDynamicPositionSizing,
        enableDynamicPositionSizing);
    check('Risk Per Trade', other.riskPerTrade, riskPerTrade);
    check('ATR Multiplier', other.atrMultiplier, atrMultiplier);

    // Filters
    if (symbolFilter.join(',') != other.symbolFilter.join(',')) {
      diffs['Symbol Filter'] =
          'From: ${other.symbolFilter.join(', ')}\nTo: ${symbolFilter.join(', ')}';
    }

    // Exits
    check('Time Based Exit', other.timeBasedExitEnabled, timeBasedExitEnabled);
    check(
        'Time Exit Minutes', other.timeBasedExitMinutes, timeBasedExitMinutes);
    check('Close Exit', other.marketCloseExitEnabled, marketCloseExitEnabled);
    check('Close Exit Minutes', other.marketCloseExitMinutes,
        marketCloseExitMinutes);
    check('Partial Exits', other.enablePartialExits, enablePartialExits);

    // Risk Controls
    check('Sector Limits', other.enableSectorLimits, enableSectorLimits);
    check('Max Sector Exposure', other.maxSectorExposure, maxSectorExposure);
    check('Total Capital Budget %', other.totalCapitalBudgetPercent,
        totalCapitalBudgetPercent);
    check('Correlation Checks', other.enableCorrelationChecks,
        enableCorrelationChecks);
    check('Max Correlation', other.maxCorrelation, maxCorrelation);
    check('Volatility Filters', other.enableVolatilityFilters,
        enableVolatilityFilters);
    check('Min Volatility', other.minVolatility, minVolatility);
    check('Max Volatility', other.maxVolatility, maxVolatility);
    check('Drawdown Protection', other.enableDrawdownProtection,
        enableDrawdownProtection);
    check('Max Drawdown', other.maxDrawdown, maxDrawdown);
    check('Macro Risk-Off Policy', other.macroRiskOffPolicy.label,
        macroRiskOffPolicy.label);
    check('Risk-Off Size Reduction', other.riskOffSizeReduction,
        riskOffSizeReduction);

    // 5-Tier GEX Sequential Stop Queue
    check('GEX Structural Stops', other.enableGexStructuralStops,
        enableGexStructuralStops);
    check('Trailing Peak Stop', other.enableTrailingPeakStop,
        enableTrailingPeakStop);
    check('Trailing Peak %', other.trailingPeakStopPercent,
        trailingPeakStopPercent);
    check('Time/Theta Stop', other.enableTimeThetaStop, enableTimeThetaStop);
    check('Min DTE Days', other.minDteStopDays, minDteStopDays);
    check('Stalled Sessions Limit', other.stalledSessionsStopLimit,
        stalledSessionsStopLimit);
    check('Macro Regime Stop', other.enableMacroRegimeStop,
        enableMacroRegimeStop);
    check('Catastrophic Stop', other.enableCatastrophicStop,
        enableCatastrophicStop);
    check('Catastrophic Stop %', other.catastrophicStopPercent,
        catastrophicStopPercent);

    // Volatility-Adaptive Dynamic ATR Stops & Profit Ratchet
    check('Dynamic ATR Stops', other.dynamicAtrStopsEnabled,
        dynamicAtrStopsEnabled);
    check('ATR Stop Multiplier', other.atrStopMultiplier, atrStopMultiplier);
    check('ATR Profit Multiplier', other.atrProfitMultiplier,
        atrProfitMultiplier);
    check('ATR Volatility Ratchet', other.atrRatchetEnabled, atrRatchetEnabled);
    check('Commission / Order', other.commissionPerOrder, commissionPerOrder);
    check('Commission / Share', other.commissionPerShare, commissionPerShare);
    check('Slippage (bps)', other.slippageBps, slippageBps);
    check('Fill Mode', other.fillMode, fillMode);
    check('Intra-Bar Stops', other.intraBarStopsEnabled, intraBarStopsEnabled);

    return diffs;
  }

  static Map<String, bool> _parseEnabledIndicators(dynamic jsonMap) {
    final defaults = {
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
      'roc': false,
      'cci': false,
      'parabolicSar': false,
      'chaikinMoneyFlow': false,
      'fibonacciRetracements': false,
      'pivotPoints': false,
      'gammaExposure': false,
    };

    if (jsonMap == null) return defaults;

    final loaded = Map<String, bool>.from(jsonMap as Map);

    // Ensure all keys exist
    defaults.forEach((key, value) {
      if (!loaded.containsKey(key)) {
        loaded[key] = value;
      }
    });

    return loaded;
  }

  static MacroRiskOffPolicy _parseMacroRiskOffPolicy(
      dynamic rawPolicy, dynamic rawReduceFlag) {
    if (rawPolicy is String) {
      for (final value in MacroRiskOffPolicy.values) {
        if (value.name == rawPolicy) {
          return value;
        }
      }
    }
    return (rawReduceFlag as bool? ?? false)
        ? MacroRiskOffPolicy.reduceSize
        : MacroRiskOffPolicy.ignore;
  }

  static PositionSizingMode _parsePositionSizingMode(
      dynamic rawMode, dynamic rawDynamicFlag) {
    if (rawMode is String) {
      for (final mode in PositionSizingMode.values) {
        if (mode.name == rawMode) return mode;
      }
    }
    return (rawDynamicFlag as bool? ?? false)
        ? PositionSizingMode.dynamicRisk
        : PositionSizingMode.fixedShares;
  }

  static PositionLimitMode _parsePositionLimitMode(dynamic rawMode) {
    if (rawMode is String) {
      for (final mode in PositionLimitMode.values) {
        if (mode.name == rawMode) return mode;
      }
    }
    return PositionLimitMode.maxShares;
  }

  /// Applies mandatory RiskGuard safety clamps to this strategy configuration.
  ///
  /// Ensures stop-loss bounds cannot be zero/negative/disabled or excessive,
  /// enforces portfolio concentration and single-stock caps, and preserves
  /// authoritative fixed-share sizing when [enableDynamicPositionSizing] is
  /// false. Returns both the clamped config and human-readable warning notes.
  ({TradeStrategyConfig config, List<String> clampWarnings})
      applyRiskGuardClamps({TradeStrategyConfig? baseline}) {
    final warnings = <String>[];

    double clampDouble(String label, double value, double min, double max,
        {String suffix = ''}) {
      if (!value.isFinite) {
        warnings.add('$label was invalid and reset to $min$suffix.');
        return min;
      }
      final clamped = value.clamp(min, max).toDouble();
      if ((clamped - value).abs() > 1e-9) {
        warnings.add(
          '$label clamped from ${_fmtNum(value)}$suffix to ${_fmtNum(clamped)}$suffix.',
        );
      }
      return clamped;
    }

    int clampInt(String label, int value, int min, int max) {
      final clamped = value.clamp(min, max);
      if (clamped != value) {
        warnings.add('$label clamped from $value to $clamped.');
      }
      return clamped;
    }

    final clampedStopLoss = clampDouble(
      'Stop Loss %',
      stopLossPercent,
      StrategyRiskGuardLimits.minStopLossPercent,
      StrategyRiskGuardLimits.maxStopLossPercent,
      suffix: '%',
    );
    final clampedTakeProfit = clampDouble(
      'Take Profit %',
      takeProfitPercent,
      StrategyRiskGuardLimits.minTakeProfitPercent,
      StrategyRiskGuardLimits.maxTakeProfitPercent,
      suffix: '%',
    );
    final clampedTrailingStop = clampDouble(
      'Trailing Stop %',
      trailingStopPercent,
      StrategyRiskGuardLimits.minTrailingStopPercent,
      StrategyRiskGuardLimits.maxTrailingStopPercent,
      suffix: '%',
    );
    final clampedConcentration = clampDouble(
      'Max Portfolio Concentration',
      maxPortfolioConcentration,
      StrategyRiskGuardLimits.minPortfolioConcentration,
      StrategyRiskGuardLimits.maxPortfolioConcentrationCap,
    );
    final clampedBudget = clampDouble(
      'Total Capital Budget %',
      totalCapitalBudgetPercent,
      StrategyRiskGuardLimits.minTotalCapitalBudgetPercent,
      StrategyRiskGuardLimits.maxTotalCapitalBudgetPercent,
    );
    final effectiveConcentration = clampedConcentration > clampedBudget
        ? clampedBudget
        : clampedConcentration;
    if (effectiveConcentration < clampedConcentration) {
      warnings.add(
        'Max Portfolio Concentration capped to Total Capital Budget (${_fmtNum(clampedBudget)}).',
      );
    }

    final clampedMaxPositionSize = clampInt(
      'Max Position Size',
      maxPositionSize,
      StrategyRiskGuardLimits.minPositionSize,
      StrategyRiskGuardLimits.maxPositionSizeCap,
    );
    final clampedDailyTradeLimit = clampInt(
      'Daily Trade Limit',
      dailyTradeLimit,
      StrategyRiskGuardLimits.minDailyTradeLimit,
      StrategyRiskGuardLimits.maxDailyTradeLimit,
    );
    final clampedMinSignalStrength = clampDouble(
      'Min Signal Strength',
      minSignalStrength,
      StrategyRiskGuardLimits.minSignalStrengthFloor,
      StrategyRiskGuardLimits.maxSignalStrengthCap,
    );
    final clampedRiskPerTrade = clampDouble(
      'Risk Per Trade',
      riskPerTrade,
      StrategyRiskGuardLimits.minRiskPerTrade,
      StrategyRiskGuardLimits.maxRiskPerTrade,
    );
    final clampedRsiPeriod = clampInt('RSI Period', rsiPeriod, 5, 50);
    final clampedRocPeriod = clampInt('ROC Period', rocPeriod, 2, 60);
    final clampedSmaFast = clampInt('SMA Fast', smaPeriodFast, 3, 100);
    var clampedSmaSlow = clampInt('SMA Slow', smaPeriodSlow, 10, 250);
    if (clampedSmaSlow <= clampedSmaFast) {
      clampedSmaSlow = (clampedSmaFast + 1).clamp(10, 250);
      warnings.add(
        'SMA Slow adjusted to $clampedSmaSlow to stay above SMA Fast ($clampedSmaFast).',
      );
    }
    final clampedRiskOffReduction = clampDouble(
      'Risk-Off Size Reduction',
      riskOffSizeReduction,
      0.1,
      0.9,
    );
    final clampedRsiExitThreshold = clampDouble(
      'RSI Exit Threshold',
      rsiExitThreshold,
      50.0,
      95.0,
    );
    final clampedSignalStrengthExitThreshold = clampDouble(
      'Signal Strength Exit Threshold',
      signalStrengthExitThreshold,
      10.0,
      80.0,
    );
    final clampedAtrStopMultiplier = clampDouble(
      'ATR Stop Multiplier',
      atrStopMultiplier,
      0.5,
      5.0,
    );
    final clampedAtrProfitMultiplier = clampDouble(
      'ATR Profit Multiplier',
      atrProfitMultiplier,
      1.0,
      10.0,
    );
    final clampedCatastrophicStop = clampDouble(
      'Catastrophic Stop %',
      catastrophicStopPercent,
      StrategyRiskGuardLimits.minCatastrophicStopPercent,
      StrategyRiskGuardLimits.maxCatastrophicStopPercent,
      suffix: '%',
    );
    var effectiveCatastrophicEnabled =
        enableCatastrophicStop || clampedStopLoss > 15.0;
    if (baseline != null &&
        baseline.enableCatastrophicStop &&
        !enableCatastrophicStop) {
      effectiveCatastrophicEnabled = true;
      warnings.add(
        'Catastrophic stop preserved because AI cannot disable an active stop.',
      );
    } else if (!enableCatastrophicStop && clampedStopLoss > 15.0) {
      warnings.add(
        'Catastrophic stop automatically enabled because Stop Loss exceeds 15%.',
      );
    }
    var effectiveDrawdownProtection = enableDrawdownProtection;
    if (baseline != null &&
        baseline.enableDrawdownProtection &&
        !enableDrawdownProtection) {
      effectiveDrawdownProtection = true;
      warnings.add(
        'Drawdown protection preserved because AI cannot disable an active guard.',
      );
    }

    // Authoritative trade sizing invariant:
    // When dynamic position sizing is disabled on baseline & suggestion, keep
    // user's configured tradeQuantity authoritative.
    var effectiveTradeQuantity = clampInt(
      'Trade Quantity',
      tradeQuantity,
      StrategyRiskGuardLimits.minTradeQuantity,
      StrategyRiskGuardLimits.maxTradeQuantityCap,
    );
    final isDynamic = enableDynamicPositionSizing ||
        positionSizingMode == PositionSizingMode.dynamicRisk;
    if (baseline != null &&
        !baseline.isDynamicSizing &&
        !isDynamic &&
        tradeQuantity != baseline.tradeQuantity) {
      effectiveTradeQuantity = baseline.tradeQuantity.clamp(
        StrategyRiskGuardLimits.minTradeQuantity,
        StrategyRiskGuardLimits.maxTradeQuantityCap,
      );
      warnings.add(
        'Trade Quantity preserved at $effectiveTradeQuantity (authoritative sizing while Dynamic Sizing is off).',
      );
    }

    final clampedConfig = copyWith(
      stopLossPercent: clampedStopLoss,
      takeProfitPercent: clampedTakeProfit,
      trailingStopPercent: clampedTrailingStop,
      maxPortfolioConcentration: effectiveConcentration,
      totalCapitalBudgetPercent: clampedBudget,
      maxPositionSize: clampedMaxPositionSize,
      tradeQuantity: effectiveTradeQuantity,
      dailyTradeLimit: clampedDailyTradeLimit,
      minSignalStrength: clampedMinSignalStrength,
      riskPerTrade: clampedRiskPerTrade,
      rsiPeriod: clampedRsiPeriod,
      rocPeriod: clampedRocPeriod,
      smaPeriodFast: clampedSmaFast,
      smaPeriodSlow: clampedSmaSlow,
      riskOffSizeReduction: clampedRiskOffReduction,
      rsiExitThreshold: clampedRsiExitThreshold,
      signalStrengthExitThreshold: clampedSignalStrengthExitThreshold,
      atrStopMultiplier: clampedAtrStopMultiplier,
      atrProfitMultiplier: clampedAtrProfitMultiplier,
      catastrophicStopPercent: clampedCatastrophicStop,
      enableCatastrophicStop: effectiveCatastrophicEnabled,
      enableDrawdownProtection: effectiveDrawdownProtection,
    );

    return (config: clampedConfig, clampWarnings: warnings);
  }

  /// Strictly parses an AI-suggested JSON patch onto [base] and enforces
  /// mandatory RiskGuard validation clamps.
  static ({TradeStrategyConfig config, List<String> clampWarnings})
      fromCopilotJson(
    Map<String, dynamic> patch, {
    required TradeStrategyConfig base,
  }) {
    double? asDouble(String key) {
      final v = patch[key];
      if (v is num && v.isFinite) return v.toDouble();
      return null;
    }

    int? asInt(String key) {
      final v = patch[key];
      if (v is int) return v;
      if (v is num && v.isFinite) return v.round();
      return null;
    }

    bool? asBool(String key) {
      final v = patch[key];
      return v is bool ? v : null;
    }

    String? asAllowedInterval(String key) {
      final v = patch[key];
      if (v is String && StrategyRiskGuardLimits.allowedIntervals.contains(v)) {
        return v;
      }
      return null;
    }

    MacroRiskOffPolicy? asRiskOffPolicy(String key) {
      final v = patch[key];
      if (v is String) {
        for (final policy in MacroRiskOffPolicy.values) {
          if (policy.name == v) return policy;
        }
      }
      return null;
    }

    final mergedIndicators = Map<String, bool>.from(base.enabledIndicators);
    final rawIndicators = patch['enabledIndicators'];
    if (rawIndicators is Map) {
      for (final entry in rawIndicators.entries) {
        final k = entry.key.toString();
        if (mergedIndicators.containsKey(k) && entry.value is bool) {
          mergedIndicators[k] = entry.value as bool;
        }
      }
    }

    final candidateDynamic = asBool('enableDynamicPositionSizing');
    final mergedSizingMode = candidateDynamic == true
        ? PositionSizingMode.dynamicRisk
        : (candidateDynamic == false &&
                base.positionSizingMode == PositionSizingMode.dynamicRisk
            ? PositionSizingMode.fixedShares
            : base.positionSizingMode);

    final candidate = base.copyWith(
      interval: asAllowedInterval('interval'),
      enabledIndicators: mergedIndicators,
      tradeQuantity: asInt('tradeQuantity'),
      takeProfitPercent: asDouble('takeProfitPercent'),
      stopLossPercent: asDouble('stopLossPercent'),
      trailingStopEnabled: asBool('trailingStopEnabled'),
      trailingStopPercent: asDouble('trailingStopPercent'),
      rsiPeriod: asInt('rsiPeriod'),
      rocPeriod: asInt('rocPeriod'),
      smaPeriodFast: asInt('smaPeriodFast'),
      smaPeriodSlow: asInt('smaPeriodSlow'),
      maxPositionSize: asInt('maxPositionSize'),
      maxPortfolioConcentration: asDouble('maxPortfolioConcentration'),
      totalCapitalBudgetPercent: asDouble('totalCapitalBudgetPercent'),
      dailyTradeLimit: asInt('dailyTradeLimit'),
      minSignalStrength: asDouble('minSignalStrength'),
      requireAllIndicatorsGreen: asBool('requireAllIndicatorsGreen'),
      positionSizingMode: mergedSizingMode,
      enableDynamicPositionSizing:
          candidateDynamic ?? base.enableDynamicPositionSizing,
      riskPerTrade: asDouble('riskPerTrade'),
      enableDrawdownProtection: asBool('enableDrawdownProtection'),
      macroRiskOffPolicy: asRiskOffPolicy('macroRiskOffPolicy'),
      riskOffSizeReduction: asDouble('riskOffSizeReduction'),
      rsiExitEnabled: asBool('rsiExitEnabled'),
      rsiExitThreshold: asDouble('rsiExitThreshold'),
      signalStrengthExitEnabled: asBool('signalStrengthExitEnabled'),
      signalStrengthExitThreshold: asDouble('signalStrengthExitThreshold'),
      enableCatastrophicStop: asBool('enableCatastrophicStop'),
      catastrophicStopPercent: asDouble('catastrophicStopPercent'),
      dynamicAtrStopsEnabled: asBool('dynamicAtrStopsEnabled'),
      atrStopMultiplier: asDouble('atrStopMultiplier'),
      atrProfitMultiplier: asDouble('atrProfitMultiplier'),
      atrRatchetEnabled: asBool('atrRatchetEnabled'),
    );

    return candidate.applyRiskGuardClamps(baseline: base);
  }

  static String _fmtNum(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
}

/// Hard RiskGuard bounds enforced on AI-generated strategy configurations.
class StrategyRiskGuardLimits {
  static const double minStopLossPercent = 0.5;
  static const double maxStopLossPercent = 25.0;
  static const double minTakeProfitPercent = 1.0;
  static const double maxTakeProfitPercent = 100.0;
  static const double minTrailingStopPercent = 0.5;
  static const double maxTrailingStopPercent = 25.0;
  static const double minPortfolioConcentration = 0.05;
  static const double maxPortfolioConcentrationCap = 0.50;
  static const double minTotalCapitalBudgetPercent = 0.05;
  static const double maxTotalCapitalBudgetPercent = 1.0;
  static const int minPositionSize = 1;
  static const int maxPositionSizeCap = 1000;
  static const int minTradeQuantity = 1;
  static const int maxTradeQuantityCap = 500;
  static const int minDailyTradeLimit = 1;
  static const int maxDailyTradeLimit = 50;
  static const double minSignalStrengthFloor = 20.0;
  static const double maxSignalStrengthCap = 100.0;
  static const double minRiskPerTrade = 0.0025;
  static const double maxRiskPerTrade = 0.05;
  static const double minCatastrophicStopPercent = 5.0;
  static const double maxCatastrophicStopPercent = 50.0;
  static const Set<String> allowedIntervals = {'1d', '1h', '15m'};
}

/// Parsed and RiskGuard-clamped result from the AI Strategy Copilot.
class StrategyCopilotResult {
  final TradeStrategyConfig config;
  final String rationale;
  final List<String> warnings;
  final List<String> clampWarnings;
  final String? modelVersion;

  const StrategyCopilotResult({
    required this.config,
    this.rationale = '',
    this.warnings = const [],
    this.clampWarnings = const [],
    this.modelVersion,
  });

  bool get hasClamps => clampWarnings.isNotEmpty;
}
