// ignore_for_file: constant_identifier_names

enum IndicatorType {
  SMA,
  EMA,
  RSI,
  MACD,
  Bollinger,
  Stochastic,
  ATR,
  OBV,
  WilliamsR,
  VWAP,
  CCI,
  ADX,
  MFI,
  ROC,
  BBW,
  CMF
}

enum SignalCondition { GreaterThan, LessThan, CrossOverAbove, CrossOverBelow }

enum SignalType { BUY, SELL }

class CustomIndicatorConfig {
  String id;
  String name;
  IndicatorType type;
  Map<String, dynamic> parameters;
  SignalCondition condition;
  double? threshold;
  bool compareToPrice;
  SignalType signalType;

  CustomIndicatorConfig({
    required this.id,
    required this.name,
    required this.type,
    required this.parameters,
    required this.condition,
    this.threshold,
    this.compareToPrice = false,
    this.signalType = SignalType.BUY,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'type': type.toString().split('.').last,
        'parameters': parameters,
        'condition': condition.toString().split('.').last,
        'threshold': threshold,
        'compareToPrice': compareToPrice,
        'signalType': signalType.toString().split('.').last,
      };

  factory CustomIndicatorConfig.fromJson(Map<String, dynamic> json) =>
      CustomIndicatorConfig(
        id: json['id'] as String,
        name: json['name'] as String,
        type: IndicatorType.values.firstWhere(
            (e) => e.toString().split('.').last == json['type'],
            orElse: () => IndicatorType.SMA),
        parameters: Map<String, dynamic>.from(json['parameters'] as Map),
        condition: SignalCondition.values.firstWhere(
            (e) => e.toString().split('.').last == json['condition'],
            orElse: () => SignalCondition.GreaterThan),
        threshold: (json['threshold'] as num?)?.toDouble(),
        compareToPrice: json['compareToPrice'] as bool? ?? false,
        signalType: json['signalType'] != null
            ? SignalType.values.firstWhere(
                (e) => e.toString().split('.').last == json['signalType'],
                orElse: () => SignalType.BUY)
            : SignalType.BUY,
      );
}
