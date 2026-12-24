import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/brokerage_user_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/option_position_store.dart';

/// Privacy-safe, on-device selected-account exposure context for a trade
/// signal notification symbol.
///
/// This model is intentionally client-only and is never persisted to Firestore
/// or included in push / lock-screen notification payloads.
class NotificationExposureContext {
  final String symbol;
  final String scopeLabel;
  final bool isGuest;
  final bool isAggregateView;
  final bool showBalances;
  final double equityQuantity;
  final double equityMarketValue;
  final double equityTotalCost;
  final int optionPositionCount;
  final double optionContracts;
  final double optionMarketValue;
  final double optionTotalCost;
  final int matchingEquityPositions;
  final int matchingOptionPositions;

  const NotificationExposureContext({
    required this.symbol,
    required this.scopeLabel,
    required this.isGuest,
    required this.isAggregateView,
    required this.showBalances,
    this.equityQuantity = 0,
    this.equityMarketValue = 0,
    this.equityTotalCost = 0,
    this.optionPositionCount = 0,
    this.optionContracts = 0,
    this.optionMarketValue = 0,
    this.optionTotalCost = 0,
    this.matchingEquityPositions = 0,
    this.matchingOptionPositions = 0,
  });

  bool get hasEquityExposure => matchingEquityPositions > 0;
  bool get hasOptionExposure => matchingOptionPositions > 0;
  bool get hasExposure => hasEquityExposure || hasOptionExposure;
  bool get isShortEquity => hasEquityExposure && equityQuantity < 0;

  double get equityGainLoss => equityMarketValue - equityTotalCost;
  double get optionGainLoss => optionMarketValue - optionTotalCost;
  double get totalGainLoss => equityGainLoss + optionGainLoss;

  /// Gross absolute cost basis across matching equity and options positions so
  /// short losses never flip return percentages positive.
  double get grossCostBasis => equityTotalCost.abs() + optionTotalCost.abs();

  /// Total unrealized return percentage (as a fraction, e.g. `0.042` = `+4.2%`)
  /// using gross absolute cost basis. Returns `null` when unavailable or zero.
  double? get totalReturnPercent {
    if (!hasExposure || grossCostBasis <= 0) return null;
    final pct = totalGainLoss / grossCostBasis;
    if (!pct.isFinite) return null;
    return pct;
  }

  /// Compact badge label safe for inline display on notification rows.
  /// Respects [showBalances] strictly: quantities and dollars are omitted when
  /// balance masking is active.
  String get compactBadgeLabel {
    if (!hasExposure) return '';
    if (!showBalances) {
      final parts = <String>['Held'];
      final pct = totalReturnPercent;
      if (pct != null) {
        parts.add(_formatSignedPercent(pct));
      } else {
        parts.add('••••');
      }
      return parts.join(' · ');
    }

    final parts = <String>[];
    if (hasEquityExposure) {
      final qtyStr = _formatQuantity(equityQuantity);
      parts.add('$qtyStr sh');
    }
    if (hasOptionExposure) {
      final count = optionPositionCount;
      parts.add(count == 1 ? '1 opt' : '$count opt');
    }
    final pct = totalReturnPercent;
    if (pct != null) {
      parts.add(_formatSignedPercent(pct));
    }
    return parts.join(' · ');
  }

  /// Spoken screen-reader summary consolidating scope, exposure, and masking.
  String get semanticsLabel {
    if (isGuest) {
      return '$symbol signal. No brokerage account linked.';
    }
    if (!hasExposure) {
      return '$symbol signal. No open exposure in $scopeLabel.';
    }
    final pct = totalReturnPercent;
    final pctText =
        pct != null ? ', unrealized ${_formatSignedPercent(pct)}' : '';
    if (!showBalances) {
      return 'Held in $scopeLabel$pctText. Balances hidden.';
    }
    final pieces = <String>[];
    if (hasEquityExposure) {
      final dir = isShortEquity ? 'short ' : '';
      final qtyLabel = isShortEquity
          ? _formatQuantity(equityQuantity.abs())
          : _formatQuantity(equityQuantity);
      pieces.add('$dir$qtyLabel shares');
    }
    if (hasOptionExposure) {
      pieces.add(
        optionPositionCount == 1
            ? '1 option position'
            : '$optionPositionCount option positions',
      );
    }
    return 'Held in $scopeLabel: ${pieces.join(' and ')}$pctText.';
  }

  static String formatSignedCurrency(double value) {
    final abs = value.abs().toStringAsFixed(2);
    if (value > 0) return '+\$$abs';
    if (value < 0) return '-\$$abs';
    return '\$$abs';
  }

  static String _formatSignedPercent(double fraction) {
    final pct = fraction * 100;
    final formatted = pct.abs().toStringAsFixed(1);
    if (pct > 0) return '+$formatted%';
    if (pct < 0) return '-$formatted%';
    return '0.0%';
  }

  static String _formatQuantity(double qty) {
    final abs = qty.abs();
    final sign = qty < 0 ? '-' : '';
    if (abs == abs.roundToDouble()) {
      return '$sign${abs.toInt()}';
    }
    return '$sign${abs.toStringAsFixed(abs < 1 ? 3 : 2)}';
  }
}

/// Resolves a human-readable account scope label for the currently selected
/// brokerage user or aggregate view.
String resolveNotificationScopeLabel({
  BrokerageUserStore? userStore,
  AccountStore? accountStore,
}) {
  if (userStore == null || userStore.items.isEmpty) {
    return 'No Account Linked';
  }
  if (userStore.aggregateAllAccounts) {
    return 'All Accounts';
  }
  final BrokerageUser current = userStore.currentUser ?? userStore.items.first;
  final sourceLabel = _brokerageSourceLabel(current.source);
  final selectedAccountNumber = accountStore?.selectedAccountNumber;
  if (selectedAccountNumber != null &&
      selectedAccountNumber.isNotEmpty &&
      current.source != BrokerageSource.demo &&
      current.source != BrokerageSource.paper) {
    final tail = selectedAccountNumber.length > 4
        ? selectedAccountNumber.substring(selectedAccountNumber.length - 4)
        : selectedAccountNumber;
    return '$sourceLabel ••$tail';
  }
  return sourceLabel;
}

String _brokerageSourceLabel(BrokerageSource source) {
  switch (source) {
    case BrokerageSource.robinhood:
      return 'Robinhood';
    case BrokerageSource.schwab:
      return 'Schwab';
    case BrokerageSource.fidelity:
      return 'Fidelity';
    case BrokerageSource.plaid:
      return 'Plaid';
    case BrokerageSource.paper:
      return 'Paper';
    case BrokerageSource.public:
      return 'Public';
    case BrokerageSource.demo:
      return 'Demo';
  }
}

/// Computes [NotificationExposureContext] purely on-device from already
/// hydrated stores. Safe when any store is `null` or empty (e.g., guest mode
/// or minimal test widget trees).
NotificationExposureContext resolveNotificationExposureContext({
  required String symbol,
  BrokerageUserStore? userStore,
  AccountStore? accountStore,
  InstrumentPositionStore? instrumentPositionStore,
  OptionPositionStore? optionPositionStore,
}) {
  final normalized = symbol.trim().toUpperCase();
  final isGuest = userStore == null || userStore.items.isEmpty;
  final isAggregateView = userStore?.aggregateAllAccounts ?? false;
  final showBalances = accountStore?.showBalances ?? true;
  final scopeLabel = resolveNotificationScopeLabel(
    userStore: userStore,
    accountStore: accountStore,
  );

  if (normalized.isEmpty || isGuest) {
    return NotificationExposureContext(
      symbol: normalized,
      scopeLabel: scopeLabel,
      isGuest: isGuest,
      isAggregateView: isAggregateView,
      showBalances: showBalances,
    );
  }

  final selectedAccountNumber =
      isAggregateView ? null : accountStore?.selectedAccountNumber;

  double equityQty = 0;
  double equityMarketValue = 0;
  double equityTotalCost = 0;
  int equityCount = 0;

  if (instrumentPositionStore != null) {
    for (final InstrumentPosition pos in instrumentPositionStore.items) {
      final posSymbol = (pos.instrumentObj?.symbol ?? '').trim().toUpperCase();
      if (posSymbol != normalized) continue;
      if (selectedAccountNumber != null &&
          selectedAccountNumber.isNotEmpty &&
          pos.accountNumber.isNotEmpty &&
          pos.accountNumber != selectedAccountNumber) {
        continue;
      }
      final qty = pos.quantity ?? 0;
      if (qty == 0) continue;
      equityQty += qty;
      equityMarketValue += pos.marketValue;
      equityTotalCost += pos.totalCost;
      equityCount++;
    }
  }

  double optionContracts = 0;
  double optionMarketValue = 0;
  double optionTotalCost = 0;
  int optionCount = 0;

  if (optionPositionStore != null) {
    for (final OptionAggregatePosition opt in optionPositionStore.items) {
      if (opt.symbol.trim().toUpperCase() != normalized) continue;
      if (selectedAccountNumber != null &&
          selectedAccountNumber.isNotEmpty &&
          opt.account.isNotEmpty) {
        final normalizedAccount = opt.account.replaceAll(RegExp(r'/+$'), '');
        if (!normalizedAccount.endsWith(selectedAccountNumber)) {
          continue;
        }
      }
      final qty = opt.quantity ?? 0;
      if (qty == 0) continue;
      optionContracts += qty;
      optionMarketValue += opt.marketValue;
      optionTotalCost += opt.totalCost;
      optionCount++;
    }
  }

  return NotificationExposureContext(
    symbol: normalized,
    scopeLabel: scopeLabel,
    isGuest: false,
    isAggregateView: isAggregateView,
    showBalances: showBalances,
    equityQuantity: equityQty,
    equityMarketValue: equityMarketValue,
    equityTotalCost: equityTotalCost,
    optionPositionCount: optionCount,
    optionContracts: optionContracts,
    optionMarketValue: optionMarketValue,
    optionTotalCost: optionTotalCost,
    matchingEquityPositions: equityCount,
    matchingOptionPositions: optionCount,
  );
}
