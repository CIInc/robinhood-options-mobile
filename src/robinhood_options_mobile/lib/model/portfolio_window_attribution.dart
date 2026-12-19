import 'package:robinhood_options_mobile/model/forex_holding.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';

enum WindowContributorAssetType {
  stock,
  option,
  future,
  crypto,
}

class PortfolioWindowContributor {
  final String symbol;
  final String displayName;
  final WindowContributorAssetType assetType;
  final double quantity;
  final double startPrice;
  final double endPrice;
  final double priceChangePercent;
  final double contributionDollar;
  final double contributionShareOfPortfolio;
  final bool isShort;
  final InstrumentPosition? instrumentPosition;
  final OptionAggregatePosition? optionPosition;
  final Map<String, dynamic>? futurePosition;
  final ForexHolding? forexHolding;

  const PortfolioWindowContributor({
    required this.symbol,
    required this.displayName,
    required this.assetType,
    required this.quantity,
    required this.startPrice,
    required this.endPrice,
    required this.priceChangePercent,
    required this.contributionDollar,
    required this.contributionShareOfPortfolio,
    this.isShort = false,
    this.instrumentPosition,
    this.optionPosition,
    this.futurePosition,
    this.forexHolding,
  });

  bool get isGain => contributionDollar >= 0;
}

class PortfolioWindowCashFlowItem {
  final String label;
  final String type;
  final DateTime timestamp;
  final double amount;
  final String? symbol;

  const PortfolioWindowCashFlowItem({
    required this.label,
    required this.type,
    required this.timestamp,
    required this.amount,
    this.symbol,
  });
}

class PortfolioWindowAttribution {
  final DateTime startTime;
  final DateTime endTime;
  final double startEquity;
  final double endEquity;
  final double portfolioDollarChange;
  final double portfolioPercentChange;
  final String benchmarkSymbol;
  final double? benchmarkPercentChange;
  final double? excessReturnPercent;
  final List<PortfolioWindowContributor> contributors;
  final List<PortfolioWindowContributor> gainers;
  final List<PortfolioWindowContributor> detractors;
  final double totalAttributedPriceDollar;
  final double dividendsTotal;
  final double interestTotal;
  final double residualDollar;
  final int tradesCount;
  final List<PortfolioWindowCashFlowItem> cashFlows;
  final int missingSymbolsCount;
  final String dataSource;
  final DateTime calculatedAt;
  final bool isApproximate;
  final List<String> notes;

  const PortfolioWindowAttribution({
    required this.startTime,
    required this.endTime,
    required this.startEquity,
    required this.endEquity,
    required this.portfolioDollarChange,
    required this.portfolioPercentChange,
    required this.benchmarkSymbol,
    this.benchmarkPercentChange,
    this.excessReturnPercent,
    required this.contributors,
    required this.gainers,
    required this.detractors,
    required this.totalAttributedPriceDollar,
    required this.dividendsTotal,
    this.interestTotal = 0.0,
    required this.residualDollar,
    required this.tradesCount,
    required this.cashFlows,
    this.missingSymbolsCount = 0,
    required this.dataSource,
    required this.calculatedAt,
    this.isApproximate = true,
    this.notes = const [],
  });

  double totalForType(WindowContributorAssetType type) => contributors
      .where((c) => c.assetType == type)
      .fold(0.0, (sum, c) => sum + c.contributionDollar);

  double get stocksTotal => totalForType(WindowContributorAssetType.stock);
  double get optionsTotal => totalForType(WindowContributorAssetType.option);
  double get futuresTotal => totalForType(WindowContributorAssetType.future);
  double get cryptoTotal => totalForType(WindowContributorAssetType.crypto);
}
