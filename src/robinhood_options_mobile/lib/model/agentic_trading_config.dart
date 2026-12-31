import 'trade_strategy_config.dart';
export 'exit_stage.dart';
export 'trade_strategy_config.dart';

enum TradingMode {
  systematic,
  reasoning,
}

enum PaperQuoteSource {
  selectedBrokerage,
  robinhood,
  schwab,
  public,
}

/// Progressive disclosure mode for [AgenticTradingSettingsWidget].
enum AgenticTradingUiMode {
  simplified,
  quantPro,
}

/// Three-tier risk comfort presets surfaced in Simplified Mode.
enum RiskComfortLevel {
  conservative,
  balanced,
  aggressive;

  String get label {
    switch (this) {
      case RiskComfortLevel.conservative:
        return 'Conservative';
      case RiskComfortLevel.balanced:
        return 'Balanced';
      case RiskComfortLevel.aggressive:
        return 'Aggressive';
    }
  }

  double get stopLossPercent {
    switch (this) {
      case RiskComfortLevel.conservative:
        return 3.0;
      case RiskComfortLevel.balanced:
        return 5.0;
      case RiskComfortLevel.aggressive:
        return 10.0;
    }
  }

  double get takeProfitPercent {
    switch (this) {
      case RiskComfortLevel.conservative:
        return 6.0;
      case RiskComfortLevel.balanced:
        return 10.0;
      case RiskComfortLevel.aggressive:
        return 20.0;
    }
  }

  int get tradeQuantity {
    switch (this) {
      case RiskComfortLevel.conservative:
        return 1;
      case RiskComfortLevel.balanced:
        return 2;
      case RiskComfortLevel.aggressive:
        return 5;
    }
  }

  double get riskPerTrade {
    switch (this) {
      case RiskComfortLevel.conservative:
        return 0.01;
      case RiskComfortLevel.balanced:
        return 0.02;
      case RiskComfortLevel.aggressive:
        return 0.03;
    }
  }

  String get summary {
    switch (this) {
      case RiskComfortLevel.conservative:
        return '3% Stop • 6% Target • 1 Share (1% Risk)';
      case RiskComfortLevel.balanced:
        return '5% Stop • 10% Target • 2 Shares (2% Risk)';
      case RiskComfortLevel.aggressive:
        return '10% Stop • 20% Target • 5 Shares (3% Risk)';
    }
  }

  /// Returns whether [config] matches [level]'s preset parameters within tolerance.
  static bool matchesPreset(
      TradeStrategyConfig config, RiskComfortLevel level) {
    return (config.stopLossPercent - level.stopLossPercent).abs() < 0.05 &&
        (config.takeProfitPercent - level.takeProfitPercent).abs() < 0.05 &&
        config.tradeQuantity == level.tradeQuantity;
  }

  /// Resolves the closest matching [RiskComfortLevel] for [config].
  static RiskComfortLevel fromStrategyConfig(TradeStrategyConfig config) {
    for (final level in RiskComfortLevel.values) {
      if (matchesPreset(config, level)) {
        return level;
      }
    }
    if (config.stopLossPercent <= 4.0) {
      return RiskComfortLevel.conservative;
    }
    if (config.stopLossPercent <= 7.5) {
      return RiskComfortLevel.balanced;
    }
    return RiskComfortLevel.aggressive;
  }
}

/// Agentic Trading Configuration Model
///
/// Stores per-user configuration for agentic trading system.
class AgenticTradingConfig {
  bool autoTradeEnabled;
  TradingMode tradingMode;
  String? tradeStrategyTemplateId;
  TradeStrategyConfig strategyConfig;

  // Execution Settings
  // Where is symbolFilter and interval? In TradeStrategyConfig? Should it be here?
  bool paperTradingMode;
  PaperQuoteSource paperQuoteSource;
  String? liveAccountPin;
  bool autoDemoteToPaperOnDrift;
  bool earningsBlackoutEnabled;
  int earningsBlackoutDays;
  bool macroEventBlackoutEnabled;
  int macroPreEventMinutes;
  int macroPostEventMinutes;
  bool enableSectorBreadthFilter;
  bool preEarningsIvHarvesterEnabled;
  int preEarningsIvEntryMinDays;
  int preEarningsIvEntryMaxDays;
  int preEarningsIvExitHoursBefore;
  bool coveredCallHarvestingEnabled;
  bool cashSecuredPutHarvestingEnabled;
  double yieldTargetDeltaMin;
  double yieldTargetDeltaMax;
  int yieldMinDte;
  int yieldMaxDte;
  double yieldMinAnnualizedPercent;
  bool yieldAutoRollEnabled;
  bool stocksAutoTradeEnabled;
  bool singleLegOptionsAutoEnabled;
  bool directionalOptionsEnabled;
  double optionsTargetDeltaMin;
  double optionsTargetDeltaMax;
  int optionsMinDte;
  int optionsMaxDte;
  double optionsMaxIvRank;
  double optionsMaxSpreadPercent;
  double optionsMaxPremiumRisk;
  double optionsCollarPercent;
  double optionsTakeProfitPercent;
  double optionsStopLossPercent;
  int optionsMinExitDte;
  double optionsPinProximityPercent;
  bool requireApproval;
  int checkIntervalMinutes;
  int autoTradeCooldownMinutes;
  bool allowPreMarketTrading;
  bool allowAfterHoursTrading;

  // Notifications settings
  bool notifyOnBuy;
  bool notifyOnTakeProfit;
  bool notifyOnStopLoss;
  bool notifyOnEmergencyStop;
  bool notifyOnMissedExit;
  bool notifyDailySummary;

  AgenticTradingConfig({
    required this.strategyConfig,
    this.autoTradeEnabled = false,
    this.tradingMode = TradingMode.systematic,
    this.autoTradeCooldownMinutes = 60,
    this.checkIntervalMinutes = 5,
    this.allowPreMarketTrading = false,
    this.allowAfterHoursTrading = false,
    this.notifyOnBuy = true,
    this.notifyOnTakeProfit = true,
    this.notifyOnStopLoss = true,
    this.notifyOnEmergencyStop = true,
    this.notifyOnMissedExit = true,
    this.notifyDailySummary = false,
    this.paperTradingMode = true,
    this.paperQuoteSource = PaperQuoteSource.selectedBrokerage,
    this.liveAccountPin,
    this.autoDemoteToPaperOnDrift = false,
    this.earningsBlackoutEnabled = true,
    this.earningsBlackoutDays = 3,
    this.macroEventBlackoutEnabled = false,
    this.macroPreEventMinutes = 60,
    this.macroPostEventMinutes = 30,
    this.enableSectorBreadthFilter = false,
    this.preEarningsIvHarvesterEnabled = false,
    this.preEarningsIvEntryMinDays = 10,
    this.preEarningsIvEntryMaxDays = 14,
    this.preEarningsIvExitHoursBefore = 24,
    this.coveredCallHarvestingEnabled = false,
    this.cashSecuredPutHarvestingEnabled = false,
    this.yieldTargetDeltaMin = 0.20,
    this.yieldTargetDeltaMax = 0.30,
    this.yieldMinDte = 21,
    this.yieldMaxDte = 45,
    this.yieldMinAnnualizedPercent = 12.0,
    this.yieldAutoRollEnabled = true,
    this.stocksAutoTradeEnabled = true,
    this.singleLegOptionsAutoEnabled = false,
    this.directionalOptionsEnabled = true,
    this.optionsTargetDeltaMin = 0.35,
    this.optionsTargetDeltaMax = 0.65,
    this.optionsMinDte = 14,
    this.optionsMaxDte = 45,
    this.optionsMaxIvRank = 70.0,
    this.optionsMaxSpreadPercent = 10.0,
    this.optionsMaxPremiumRisk = 1000.0,
    this.optionsCollarPercent = 0.15,
    this.optionsTakeProfitPercent = 50.0,
    this.optionsStopLossPercent = 35.0,
    this.optionsMinExitDte = 3,
    this.optionsPinProximityPercent = 1.0,
    this.requireApproval = false,
    this.tradeStrategyTemplateId,
  });

  AgenticTradingConfig.fromJson(Map<String, dynamic> json)
      : autoTradeEnabled = json['autoTradeEnabled'] as bool? ?? false,
        tradingMode = TradingMode.values.firstWhere(
          (e) => e.name == (json['tradingMode'] as String? ?? 'systematic'),
          orElse: () => TradingMode.systematic,
        ),
        autoTradeCooldownMinutes =
            json['autoTradeCooldownMinutes'] as int? ?? 60,
        checkIntervalMinutes = json['checkIntervalMinutes'] as int? ?? 5,
        allowPreMarketTrading = json['allowPreMarketTrading'] as bool? ?? false,
        allowAfterHoursTrading =
            json['allowAfterHoursTrading'] as bool? ?? false,
        notifyOnBuy = json['notifyOnBuy'] as bool? ?? true,
        notifyOnTakeProfit = json['notifyOnTakeProfit'] as bool? ?? true,
        notifyOnStopLoss = json['notifyOnStopLoss'] as bool? ?? true,
        notifyOnEmergencyStop = json['notifyOnEmergencyStop'] as bool? ?? true,
        notifyOnMissedExit = json['notifyOnMissedExit'] as bool? ?? true,
        notifyDailySummary = json['notifyDailySummary'] as bool? ?? false,
        paperTradingMode = json['paperTradingMode'] as bool? ?? false,
        paperQuoteSource = PaperQuoteSource.values.firstWhere(
          (source) => source.name == json['paperQuoteSource'],
          orElse: () => PaperQuoteSource.selectedBrokerage,
        ),
        liveAccountPin = json['liveAccountPin'] as String?,
        autoDemoteToPaperOnDrift =
            json['autoDemoteToPaperOnDrift'] as bool? ?? false,
        earningsBlackoutEnabled =
            json['earningsBlackoutEnabled'] as bool? ?? true,
        earningsBlackoutDays =
            (json['earningsBlackoutDays'] as num?)?.toInt() ?? 3,
        macroEventBlackoutEnabled =
            json['macroEventBlackoutEnabled'] as bool? ?? false,
        macroPreEventMinutes =
            (json['macroPreEventMinutes'] as num?)?.toInt() ?? 60,
        macroPostEventMinutes =
            (json['macroPostEventMinutes'] as num?)?.toInt() ?? 30,
        enableSectorBreadthFilter =
            json['enableSectorBreadthFilter'] as bool? ?? false,
        preEarningsIvHarvesterEnabled =
            json['preEarningsIvHarvesterEnabled'] as bool? ?? false,
        preEarningsIvEntryMinDays =
            (json['preEarningsIvEntryMinDays'] as num?)?.toInt() ?? 10,
        preEarningsIvEntryMaxDays =
            (json['preEarningsIvEntryMaxDays'] as num?)?.toInt() ?? 14,
        preEarningsIvExitHoursBefore =
            (json['preEarningsIvExitHoursBefore'] as num?)?.toInt() ?? 24,
        coveredCallHarvestingEnabled =
            json['coveredCallHarvestingEnabled'] as bool? ?? false,
        cashSecuredPutHarvestingEnabled =
            json['cashSecuredPutHarvestingEnabled'] as bool? ?? false,
        yieldTargetDeltaMin =
            (json['yieldTargetDeltaMin'] as num?)?.toDouble() ?? 0.20,
        yieldTargetDeltaMax =
            (json['yieldTargetDeltaMax'] as num?)?.toDouble() ?? 0.30,
        yieldMinDte = (json['yieldMinDte'] as num?)?.toInt() ?? 21,
        yieldMaxDte = (json['yieldMaxDte'] as num?)?.toInt() ?? 45,
        yieldMinAnnualizedPercent =
            (json['yieldMinAnnualizedPercent'] as num?)?.toDouble() ?? 12.0,
        yieldAutoRollEnabled = json['yieldAutoRollEnabled'] as bool? ?? true,
        stocksAutoTradeEnabled =
            json['stocksAutoTradeEnabled'] as bool? ?? true,
        singleLegOptionsAutoEnabled =
            json['singleLegOptionsAutoEnabled'] as bool? ?? false,
        directionalOptionsEnabled =
            json['directionalOptionsEnabled'] as bool? ?? true,
        optionsTargetDeltaMin =
            (json['optionsTargetDeltaMin'] as num?)?.toDouble() ?? 0.35,
        optionsTargetDeltaMax =
            (json['optionsTargetDeltaMax'] as num?)?.toDouble() ?? 0.65,
        optionsMinDte = (json['optionsMinDte'] as num?)?.toInt() ?? 14,
        optionsMaxDte = (json['optionsMaxDte'] as num?)?.toInt() ?? 45,
        optionsMaxIvRank =
            (json['optionsMaxIvRank'] as num?)?.toDouble() ?? 70.0,
        optionsMaxSpreadPercent =
            (json['optionsMaxSpreadPercent'] as num?)?.toDouble() ?? 10.0,
        optionsMaxPremiumRisk =
            (json['optionsMaxPremiumRisk'] as num?)?.toDouble() ?? 1000.0,
        optionsCollarPercent =
            (json['optionsCollarPercent'] as num?)?.toDouble() ?? 0.15,
        optionsTakeProfitPercent =
            (json['optionsTakeProfitPercent'] as num?)?.toDouble() ?? 50.0,
        optionsStopLossPercent =
            (json['optionsStopLossPercent'] as num?)?.toDouble() ?? 35.0,
        optionsMinExitDte = (json['optionsMinExitDte'] as num?)?.toInt() ?? 3,
        optionsPinProximityPercent =
            (json['optionsPinProximityPercent'] as num?)?.toDouble() ?? 1.0,
        requireApproval = json['requireApproval'] as bool? ?? false,
        tradeStrategyTemplateId = json['selectedTemplateId'] as String?,
        strategyConfig = json['strategyConfig'] != null
            ? TradeStrategyConfig.fromJson(
                json['strategyConfig'] as Map<String, dynamic>)
            : TradeStrategyConfig.fromJson(json);

  Map<String, dynamic> toJson() {
    return {
      'strategyConfig': strategyConfig.toJson(),
      'autoTradeEnabled': autoTradeEnabled,
      'tradingMode': tradingMode.name,
      'autoTradeCooldownMinutes': autoTradeCooldownMinutes,
      'checkIntervalMinutes': checkIntervalMinutes,
      'allowPreMarketTrading': allowPreMarketTrading,
      'allowAfterHoursTrading': allowAfterHoursTrading,
      'notifyOnBuy': notifyOnBuy,
      'notifyOnTakeProfit': notifyOnTakeProfit,
      'notifyOnStopLoss': notifyOnStopLoss,
      'notifyOnEmergencyStop': notifyOnEmergencyStop,
      'notifyOnMissedExit': notifyOnMissedExit,
      'notifyDailySummary': notifyDailySummary,
      'paperTradingMode': paperTradingMode,
      'paperQuoteSource': paperQuoteSource.name,
      'liveAccountPin': liveAccountPin,
      'autoDemoteToPaperOnDrift': autoDemoteToPaperOnDrift,
      'earningsBlackoutEnabled': earningsBlackoutEnabled,
      'earningsBlackoutDays': earningsBlackoutDays,
      'macroEventBlackoutEnabled': macroEventBlackoutEnabled,
      'macroPreEventMinutes': macroPreEventMinutes,
      'macroPostEventMinutes': macroPostEventMinutes,
      'enableSectorBreadthFilter': enableSectorBreadthFilter,
      'preEarningsIvHarvesterEnabled': preEarningsIvHarvesterEnabled,
      'preEarningsIvEntryMinDays': preEarningsIvEntryMinDays,
      'preEarningsIvEntryMaxDays': preEarningsIvEntryMaxDays,
      'preEarningsIvExitHoursBefore': preEarningsIvExitHoursBefore,
      'coveredCallHarvestingEnabled': coveredCallHarvestingEnabled,
      'cashSecuredPutHarvestingEnabled': cashSecuredPutHarvestingEnabled,
      'yieldTargetDeltaMin': yieldTargetDeltaMin,
      'yieldTargetDeltaMax': yieldTargetDeltaMax,
      'yieldMinDte': yieldMinDte,
      'yieldMaxDte': yieldMaxDte,
      'yieldMinAnnualizedPercent': yieldMinAnnualizedPercent,
      'yieldAutoRollEnabled': yieldAutoRollEnabled,
      'stocksAutoTradeEnabled': stocksAutoTradeEnabled,
      'singleLegOptionsAutoEnabled': singleLegOptionsAutoEnabled,
      'directionalOptionsEnabled': directionalOptionsEnabled,
      'optionsTargetDeltaMin': optionsTargetDeltaMin,
      'optionsTargetDeltaMax': optionsTargetDeltaMax,
      'optionsMinDte': optionsMinDte,
      'optionsMaxDte': optionsMaxDte,
      'optionsMaxIvRank': optionsMaxIvRank,
      'optionsMaxSpreadPercent': optionsMaxSpreadPercent,
      'optionsMaxPremiumRisk': optionsMaxPremiumRisk,
      'optionsCollarPercent': optionsCollarPercent,
      'optionsTakeProfitPercent': optionsTakeProfitPercent,
      'optionsStopLossPercent': optionsStopLossPercent,
      'optionsMinExitDte': optionsMinExitDte,
      'optionsPinProximityPercent': optionsPinProximityPercent,
      'requireApproval': requireApproval,
      'selectedTemplateId': tradeStrategyTemplateId,
    };
  }

  /// Returns a serializable Map compatible with Cloud Functions (RiskGuard & Position Sizing).
  /// Flattens strategyConfig fields at the top level while preserving strategyConfig for nested lookups.
  Map<String, dynamic> toRiskGuardConfig() {
    return {
      ...strategyConfig.toJson(),
      ...toJson(),
    };
  }

  AgenticTradingConfig copyWith({
    TradeStrategyConfig? strategyConfig,
    bool? autoTradeEnabled,
    TradingMode? tradingMode,
    int? autoTradeCooldownMinutes,
    int? checkIntervalMinutes,
    bool? allowPreMarketTrading,
    bool? allowAfterHoursTrading,
    bool? notifyOnBuy,
    bool? notifyOnTakeProfit,
    bool? notifyOnStopLoss,
    bool? notifyOnEmergencyStop,
    bool? notifyOnMissedExit,
    bool? notifyDailySummary,
    bool? paperTradingMode,
    PaperQuoteSource? paperQuoteSource,
    String? liveAccountPin,
    bool clearLiveAccountPin = false,
    bool? autoDemoteToPaperOnDrift,
    bool? earningsBlackoutEnabled,
    int? earningsBlackoutDays,
    bool? macroEventBlackoutEnabled,
    int? macroPreEventMinutes,
    int? macroPostEventMinutes,
    bool? enableSectorBreadthFilter,
    bool? preEarningsIvHarvesterEnabled,
    int? preEarningsIvEntryMinDays,
    int? preEarningsIvEntryMaxDays,
    int? preEarningsIvExitHoursBefore,
    bool? coveredCallHarvestingEnabled,
    bool? cashSecuredPutHarvestingEnabled,
    double? yieldTargetDeltaMin,
    double? yieldTargetDeltaMax,
    int? yieldMinDte,
    int? yieldMaxDte,
    double? yieldMinAnnualizedPercent,
    bool? yieldAutoRollEnabled,
    bool? stocksAutoTradeEnabled,
    bool? singleLegOptionsAutoEnabled,
    bool? directionalOptionsEnabled,
    double? optionsTargetDeltaMin,
    double? optionsTargetDeltaMax,
    int? optionsMinDte,
    int? optionsMaxDte,
    double? optionsMaxIvRank,
    double? optionsMaxSpreadPercent,
    double? optionsMaxPremiumRisk,
    double? optionsCollarPercent,
    double? optionsTakeProfitPercent,
    double? optionsStopLossPercent,
    int? optionsMinExitDte,
    double? optionsPinProximityPercent,
    bool? requireApproval,
    String? selectedTemplateId,
  }) {
    return AgenticTradingConfig(
      strategyConfig: strategyConfig ?? this.strategyConfig,
      autoTradeEnabled: autoTradeEnabled ?? this.autoTradeEnabled,
      tradingMode: tradingMode ?? this.tradingMode,
      autoTradeCooldownMinutes:
          autoTradeCooldownMinutes ?? this.autoTradeCooldownMinutes,
      checkIntervalMinutes: checkIntervalMinutes ?? this.checkIntervalMinutes,
      allowPreMarketTrading:
          allowPreMarketTrading ?? this.allowPreMarketTrading,
      allowAfterHoursTrading:
          allowAfterHoursTrading ?? this.allowAfterHoursTrading,
      notifyOnBuy: notifyOnBuy ?? this.notifyOnBuy,
      notifyOnTakeProfit: notifyOnTakeProfit ?? this.notifyOnTakeProfit,
      notifyOnStopLoss: notifyOnStopLoss ?? this.notifyOnStopLoss,
      notifyOnEmergencyStop:
          notifyOnEmergencyStop ?? this.notifyOnEmergencyStop,
      notifyOnMissedExit: notifyOnMissedExit ?? this.notifyOnMissedExit,
      notifyDailySummary: notifyDailySummary ?? this.notifyDailySummary,
      paperTradingMode: paperTradingMode ?? this.paperTradingMode,
      paperQuoteSource: paperQuoteSource ?? this.paperQuoteSource,
      liveAccountPin:
          clearLiveAccountPin ? null : (liveAccountPin ?? this.liveAccountPin),
      autoDemoteToPaperOnDrift:
          autoDemoteToPaperOnDrift ?? this.autoDemoteToPaperOnDrift,
      earningsBlackoutEnabled:
          earningsBlackoutEnabled ?? this.earningsBlackoutEnabled,
      earningsBlackoutDays: earningsBlackoutDays ?? this.earningsBlackoutDays,
      macroEventBlackoutEnabled:
          macroEventBlackoutEnabled ?? this.macroEventBlackoutEnabled,
      macroPreEventMinutes: macroPreEventMinutes ?? this.macroPreEventMinutes,
      macroPostEventMinutes:
          macroPostEventMinutes ?? this.macroPostEventMinutes,
      enableSectorBreadthFilter:
          enableSectorBreadthFilter ?? this.enableSectorBreadthFilter,
      preEarningsIvHarvesterEnabled:
          preEarningsIvHarvesterEnabled ?? this.preEarningsIvHarvesterEnabled,
      preEarningsIvEntryMinDays:
          preEarningsIvEntryMinDays ?? this.preEarningsIvEntryMinDays,
      preEarningsIvEntryMaxDays:
          preEarningsIvEntryMaxDays ?? this.preEarningsIvEntryMaxDays,
      preEarningsIvExitHoursBefore:
          preEarningsIvExitHoursBefore ?? this.preEarningsIvExitHoursBefore,
      coveredCallHarvestingEnabled:
          coveredCallHarvestingEnabled ?? this.coveredCallHarvestingEnabled,
      cashSecuredPutHarvestingEnabled: cashSecuredPutHarvestingEnabled ??
          this.cashSecuredPutHarvestingEnabled,
      yieldTargetDeltaMin: yieldTargetDeltaMin ?? this.yieldTargetDeltaMin,
      yieldTargetDeltaMax: yieldTargetDeltaMax ?? this.yieldTargetDeltaMax,
      yieldMinDte: yieldMinDte ?? this.yieldMinDte,
      yieldMaxDte: yieldMaxDte ?? this.yieldMaxDte,
      yieldMinAnnualizedPercent:
          yieldMinAnnualizedPercent ?? this.yieldMinAnnualizedPercent,
      yieldAutoRollEnabled: yieldAutoRollEnabled ?? this.yieldAutoRollEnabled,
      stocksAutoTradeEnabled:
          stocksAutoTradeEnabled ?? this.stocksAutoTradeEnabled,
      singleLegOptionsAutoEnabled:
          singleLegOptionsAutoEnabled ?? this.singleLegOptionsAutoEnabled,
      directionalOptionsEnabled:
          directionalOptionsEnabled ?? this.directionalOptionsEnabled,
      optionsTargetDeltaMin:
          optionsTargetDeltaMin ?? this.optionsTargetDeltaMin,
      optionsTargetDeltaMax:
          optionsTargetDeltaMax ?? this.optionsTargetDeltaMax,
      optionsMinDte: optionsMinDte ?? this.optionsMinDte,
      optionsMaxDte: optionsMaxDte ?? this.optionsMaxDte,
      optionsMaxIvRank: optionsMaxIvRank ?? this.optionsMaxIvRank,
      optionsMaxSpreadPercent:
          optionsMaxSpreadPercent ?? this.optionsMaxSpreadPercent,
      optionsMaxPremiumRisk:
          optionsMaxPremiumRisk ?? this.optionsMaxPremiumRisk,
      optionsCollarPercent: optionsCollarPercent ?? this.optionsCollarPercent,
      optionsTakeProfitPercent:
          optionsTakeProfitPercent ?? this.optionsTakeProfitPercent,
      optionsStopLossPercent:
          optionsStopLossPercent ?? this.optionsStopLossPercent,
      optionsMinExitDte: optionsMinExitDte ?? this.optionsMinExitDte,
      optionsPinProximityPercent:
          optionsPinProximityPercent ?? this.optionsPinProximityPercent,
      requireApproval: requireApproval ?? this.requireApproval,
      tradeStrategyTemplateId: selectedTemplateId ?? tradeStrategyTemplateId,
    );
  }
}
