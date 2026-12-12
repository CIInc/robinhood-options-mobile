import 'package:flutter/foundation.dart';
import 'package:robinhood_options_mobile/model/trade_strategy_config.dart';

void main() {
  final config = TradeStrategyConfig();
  debugPrint('priceMovement: ${config.enabledIndicators['priceMovement']}');
  debugPrint('momentum: ${config.enabledIndicators['momentum']}');
}
