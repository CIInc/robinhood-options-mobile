import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/constants.dart';

import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/instrument_order_store.dart';
import 'package:robinhood_options_mobile/model/option_instrument.dart';
import 'package:robinhood_options_mobile/model/option_marketdata.dart';
import 'package:robinhood_options_mobile/model/option_order.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/order_template.dart';
import 'package:robinhood_options_mobile/model/order_template_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/user.dart' as app_model;
import 'package:robinhood_options_mobile/model/wash_sale_record.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/tax_optimization_service.dart';
import 'package:robinhood_options_mobile/model/schwab_order_preview.dart';
import 'package:robinhood_options_mobile/main.dart' as app_main;
import 'package:robinhood_options_mobile/services/extended_hours_liquidity_guard.dart';
import 'package:robinhood_options_mobile/services/feature_access_service.dart';
import 'package:robinhood_options_mobile/widgets/extended_hours_liquidity_badge.dart';
import 'package:robinhood_options_mobile/services/schwab_service.dart';
import 'package:robinhood_options_mobile/services/risk_circuit_breaker_service.dart';
import 'package:robinhood_options_mobile/widgets/schwab_order_preview_card.dart';
import 'package:robinhood_options_mobile/widgets/slide_to_confirm_widget.dart';
import 'package:robinhood_options_mobile/widgets/devils_advocate_widget.dart';
import 'package:robinhood_options_mobile/widgets/unified_conviction_widget.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';

class TradeOptionWidget extends StatefulWidget {
  const TradeOptionWidget(
    this.user,
    this.service, {
    //this.account,
    super.key,
    required this.analytics,
    required this.observer,
    this.optionPosition,
    this.optionInstrument,
    this.positionType = "Buy",
    this.initialIsPaperTrade = false,
    this.riskCircuitBreakerService,
    this.appUser,
  });

  final FirebaseAnalytics analytics;
  final FirebaseAnalyticsObserver observer;
  final BrokerageUser user;
  final IBrokerageService service;
  //final Account account;
  final OptionAggregatePosition? optionPosition;
  final OptionInstrument? optionInstrument;
  final String? positionType;
  final bool initialIsPaperTrade;
  final RiskCircuitBreakerService? riskCircuitBreakerService;
  final app_model.User? appUser;

  @override
  State<TradeOptionWidget> createState() => _TradeOptionWidgetState();
}

class _TradeOptionWidgetState extends State<TradeOptionWidget> {
  String? positionType;
  String orderType = "Limit"; // Market, Limit, Stop, Stop Limit, Trailing Stop
  String timeInForce = "gtc";
  String trailingType = "Percentage"; // Percentage, Amount
  late bool _isPaperTrade;

  var quantityCtl = TextEditingController(text: '1');
  var priceCtl = TextEditingController();
  var stopPriceCtl = TextEditingController();
  var trailingAmountCtl = TextEditingController();

  bool placingOrder = false;
  bool _calculatingDynamicSize = false;
  double estimatedTotal = 0.0;
  bool _isPreviewing = false;
  String? _riskGuardWarning;
  SchwabOrderPreview? _schwabPreview;
  PreTradeWashSaleRisk? _preTradeWashSaleRisk;
  late RiskCircuitBreakerService _riskCircuitBreakerService;
  double? _liveOptionBidPrice;
  double? _liveOptionAskPrice;

  SpreadLiquidityAssessment _evaluateSpreadLiquidity({
    double? overrideBid,
    double? overrideAsk,
    bool useOverrideOnly = false,
  }) {
    final md = widget.optionInstrument?.optionMarketData;
    return _riskCircuitBreakerService.evaluateSpreadLiquidity(
      bidPrice:
          useOverrideOnly ? overrideBid : (_liveOptionBidPrice ?? md?.bidPrice),
      askPrice:
          useOverrideOnly ? overrideAsk : (_liveOptionAskPrice ?? md?.askPrice),
      isOption: true,
      isPaperTrade: _isPaperTrade,
      quantity: double.tryParse(quantityCtl.text),
      user: widget.appUser,
    );
  }

  Future<OptionMarketData?> _refreshOptionQuote() async {
    final option = widget.optionInstrument;
    if (option == null) return null;
    try {
      final fresh =
          await widget.service.getOptionMarketData(widget.user, option);
      if (fresh != null && mounted) {
        if (fresh.bidPrice != _liveOptionBidPrice ||
            fresh.askPrice != _liveOptionAskPrice) {
          setState(() {
            _liveOptionBidPrice = fresh.bidPrice;
            _liveOptionAskPrice = fresh.askPrice;
          });
        }
      }
      return fresh;
    } catch (e) {
      debugPrint('Failed to refresh option quote: $e');
      return null;
    }
  }

  double _snappedOptionMidpoint(double midpoint) {
    final ticks = widget.optionInstrument?.minTicks;
    return ExtendedHoursLiquidityGuard.snapOptionPrice(
      price: midpoint,
      aboveTick: ticks?.aboveTick,
      belowTick: ticks?.belowTick,
      cutoffPrice: ticks?.cutoffPrice,
    );
  }

  String _suggestedOptionLimitLabel(SpreadLiquidityAssessment assessment) {
    final mid = assessment.midpoint;
    if (mid == null || !mid.isFinite || mid <= 0) return 'Set Limit';
    final snapped = _snappedOptionMidpoint(mid);
    final ticks = widget.optionInstrument?.minTicks;
    final tick = (ticks?.cutoffPrice != null && snapped >= ticks!.cutoffPrice!)
        ? ticks.aboveTick
        : (ticks?.belowTick ?? ticks?.aboveTick);
    final formatted = ExtendedHoursLiquidityGuard.formatPriceForTick(
      snapped,
      tickSize: tick ?? 0.01,
    );
    return 'Set Limit @ \$$formatted';
  }

  void _applyLimitAtMidpoint(SpreadLiquidityAssessment assessment) {
    final mid = assessment.midpoint;
    if (mid == null || !mid.isFinite || mid <= 0) return;
    final snapped = _snappedOptionMidpoint(mid);
    final ticks = widget.optionInstrument?.minTicks;
    final tick = (ticks?.cutoffPrice != null && snapped >= ticks!.cutoffPrice!)
        ? ticks.aboveTick
        : (ticks?.belowTick ?? ticks?.aboveTick);
    final formatted = ExtendedHoursLiquidityGuard.formatPriceForTick(
      snapped,
      tickSize: tick ?? 0.01,
    );
    setState(() {
      orderType = 'Limit';
      priceCtl.text = formatted;
      _riskGuardWarning = null;
      _schwabPreview = null;
      _isPreviewing = false;
      _updateEstimates();
    });
  }

  @override
  void initState() {
    super.initState();
    positionType = widget.positionType;
    _isPaperTrade = widget.user.source == BrokerageSource.paper ||
        widget.initialIsPaperTrade;
    _riskCircuitBreakerService =
        widget.riskCircuitBreakerService ?? RiskCircuitBreakerService();
    widget.analytics.logScreenView(screenName: 'Trade Option');

    double price = widget.optionInstrument?.optionMarketData?.markPrice ?? 0.0;
    priceCtl.text = price.toString();
    stopPriceCtl.text = price.toString();
    trailingAmountCtl.text = "5"; // Default 5%

    quantityCtl.addListener(_updateEstimates);
    priceCtl.addListener(_updateEstimates);
    stopPriceCtl.addListener(_updateEstimates);
    trailingAmountCtl.addListener(_updateEstimates);
    _updateEstimates();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = FirebaseAuth.instance.currentUser;
      if (user != null) {
        context.read<OrderTemplateStore>().loadTemplates(user.uid);
      }
      _evaluatePreTradeWashSaleRisk();
      if (widget.riskCircuitBreakerService == null) {
        _riskCircuitBreakerService.loadConfig(user: widget.appUser).then((_) {
          if (mounted) setState(() {});
        });
      }
      _refreshOptionQuote();
    });
  }

  @override
  void dispose() {
    quantityCtl.dispose();
    priceCtl.dispose();
    stopPriceCtl.dispose();
    trailingAmountCtl.dispose();
    super.dispose();
  }

  void _updateEstimates() {
    if (!mounted) return;
    setState(() {
      double qty = double.tryParse(quantityCtl.text) ?? 0;
      double price = 0;
      if (orderType == 'Limit') {
        price = double.tryParse(priceCtl.text) ?? 0;
      } else if (orderType == 'Stop') {
        price = double.tryParse(stopPriceCtl.text) ?? 0;
      } else if (orderType == 'Stop Limit') {
        price = double.tryParse(priceCtl.text) ?? 0;
      } else if (orderType == 'Trailing Stop') {
        price = widget.optionInstrument?.optionMarketData?.markPrice ?? 0;
      } else {
        // Market
        price = widget.optionInstrument?.optionMarketData?.markPrice ?? 0;
      }
      estimatedTotal = qty * price * 100; // Options multiplier
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final option = widget.optionInstrument!;
    final currentPrice = option.optionMarketData?.markPrice ?? 0.0;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  '${option.chainSymbol} \$${option.strikePrice} ${option.type}',
                ),
                if (_isPaperTrade) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                          color: Colors.amber.withValues(alpha: 0.5)),
                    ),
                    child: const Text(
                      'PAPER',
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: Colors.amber),
                    ),
                  ),
                ],
              ],
            ),
            Text(
              '${formatDate.format(option.expirationDate!)} • ${formatCurrency.format(currentPrice)}',
              style: theme.textTheme.labelMedium?.copyWith(
                color: Colors.white70,
              ),
            ),
          ],
        ),
        actions: [
          if (!_isPreviewing)
            IconButton(
              icon: const Icon(Icons.save_as),
              onPressed: _showTemplatesDialog,
              tooltip: 'Order Templates',
            ),
        ],
      ),
      body: _isPreviewing ? _buildPreview(context) : _buildForm(context),
    );
  }

  void _evaluatePreTradeWashSaleRisk() {
    final sym = widget.optionInstrument?.chainSymbol;
    if (sym == null || sym.isEmpty) return;

    Account? currentAccount;
    List<Account> accounts = [];
    try {
      final accountStore = Provider.of<AccountStore>(context, listen: false);
      accounts = accountStore.items;
      if (accounts.isNotEmpty) {
        currentAccount = accounts[0];
      }
    } catch (_) {}

    List<InstrumentOrder> orders = [];
    try {
      final orderStore =
          Provider.of<InstrumentOrderStore>(context, listen: false);
      orders = orderStore.items;
    } catch (_) {}

    final risk = TaxOptimizationService.evaluatePreTradeWashSale(
      symbol: sym,
      positionType: positionType ?? 'Buy',
      currentAccount: currentAccount,
      accounts: accounts,
      stockOrders: orders,
    );

    if (mounted) {
      setState(() {
        _preTradeWashSaleRisk = risk;
      });
    }
  }

  Widget _buildPreTradeWashSaleBanner(
      BuildContext context, PreTradeWashSaleRisk risk) {
    final isCritical =
        risk.isPermanentIraDisallowance || risk.severity == 'critical';
    final theme = Theme.of(context);
    final borderColor = isCritical ? Colors.red : Colors.orange;
    final iconColor = isCritical ? Colors.red : Colors.orange;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: borderColor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                isCritical ? Icons.error_outline : Icons.warning_amber_rounded,
                color: iconColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  risk.headline,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: iconColor,
                    fontSize: 14,
                  ),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.info_outline, size: 20),
                tooltip: 'Wash Sale Guidance',
                onPressed: () => _showWashSaleGuidanceSheet(context, risk),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            risk.details,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontSize: 13,
              color: theme.colorScheme.onSurface,
            ),
          ),
          if (risk.safeRepurchaseDate != null) ...[
            const SizedBox(height: 6),
            Text(
              'Safe Repurchase Date: ${risk.safeRepurchaseDate!.month}/${risk.safeRepurchaseDate!.day}/${risk.safeRepurchaseDate!.year} (${risk.daysRemaining} days remaining)',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: iconColor,
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showWashSaleGuidanceSheet(
      BuildContext context, PreTradeWashSaleRisk risk) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.55,
        maxChildSize: 0.85,
        minChildSize: 0.35,
        expand: false,
        builder: (ctx, scrollController) => SingleChildScrollView(
          controller: scrollController,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    risk.isPermanentIraDisallowance
                        ? Icons.error
                        : Icons.warning_amber_rounded,
                    color: risk.isPermanentIraDisallowance
                        ? Colors.red
                        : Colors.orange,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      risk.isPermanentIraDisallowance
                          ? 'IRS Revenue Ruling 2008-5 (IRA Wash Sale Trap)'
                          : 'IRS Section 1091 Wash Sale Rule',
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              Text(
                risk.isPermanentIraDisallowance
                    ? 'Under IRS Revenue Ruling 2008-5, selling a security at a loss in a taxable account and repurchasing substantially identical securities (such as call options or stock) within the 61-day window in an IRA (Traditional or Roth) permanently disallows the loss. Crucially, unlike taxable accounts, the basis of contracts inside the IRA is NOT increased. The tax deduction is permanently forfeited forever.'
                    : 'Under IRC Section 1091, a wash sale occurs when you sell a stock or option at a loss and within 30 days before or after buy substantially identical securities or options. The realized loss is disallowed for the current tax year and added to the cost basis of the replacement position, deferring the loss until the replacement position is closed.',
                style: const TextStyle(fontSize: 14, height: 1.4),
              ),
              const SizedBox(height: 16),
              const Text(
                'Key Takeaways:',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
              ),
              const SizedBox(height: 6),
              const Text(
                  '• 61-day window: 30 days before sale, day of sale, and 30 days after sale.'),
              const Text(
                  '• Purchasing call options or deep ITM contracts on a loss stock triggers wash sales.'),
              const Text(
                  '• IRA wash sales permanently extinguish the tax loss deduction without basis adjustment.'),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Understood'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showUnifiedConvictionSheet() {
    final symbol = widget.optionInstrument?.chainSymbol ?? '';
    if (symbol.isEmpty) return;
    GenerativeService? generativeService;
    try {
      generativeService =
          Provider.of<GenerativeService?>(context, listen: false);
    } catch (_) {}
    final isCall = widget.optionInstrument?.type.toLowerCase() == 'call';
    final isBuy = positionType == 'Buy';
    final direction =
        (isCall && isBuy) || (!isCall && !isBuy) ? 'Bullish' : 'Bearish';
    final price = widget.optionInstrument?.strikePrice;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, scrollController) => Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            child: UnifiedConvictionWidget(
              symbol: symbol,
              generativeService: generativeService,
              initialDirection: direction,
              currentPrice: price,
            ),
          ),
        ),
      ),
    );
  }

  void _showDevilsAdvocateSheet() {
    final symbol = widget.optionInstrument?.chainSymbol ?? '';
    if (symbol.isEmpty) return;
    GenerativeService? generativeService;
    try {
      generativeService =
          Provider.of<GenerativeService?>(context, listen: false);
    } catch (_) {}
    final isCall = widget.optionInstrument?.type.toLowerCase() == 'call';
    final isBuy = positionType == 'Buy';
    final direction =
        (isCall && isBuy) || (!isCall && !isBuy) ? 'Bullish' : 'Bearish';
    final price = widget.optionInstrument?.strikePrice;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.85,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, scrollController) => Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          ),
          child: SingleChildScrollView(
            controller: scrollController,
            child: DevilsAdvocateWidget(
              symbol: symbol,
              generativeService: generativeService,
              initialDirection: direction,
              currentPrice: price,
              isModal: true,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final theme = Theme.of(context);
    final spreadAssessment = _evaluateSpreadLiquidity();
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (spreadAssessment.shouldShowBanner) ...[
            ExtendedHoursLiquidityBanner(
              assessment: spreadAssessment,
              orderType: orderType,
              suggestedLimitLabel: _suggestedOptionLimitLabel(spreadAssessment),
              onSwitchToLimit: () => _applyLimitAtMidpoint(spreadAssessment),
            ),
            const SizedBox(height: 8),
          ],
          // Order Side (Buy/Sell)
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(
                value: "Buy",
                label: Text("Buy"),
                icon: Icon(Icons.add),
              ),
              ButtonSegment(
                value: "Sell",
                label: Text("Sell"),
                icon: Icon(Icons.remove),
              ),
            ],
            selected: {positionType ?? "Buy"},
            onSelectionChanged: (Set<String> newSelection) {
              setState(() {
                positionType = newSelection.first;
              });
              _evaluatePreTradeWashSaleRisk();
            },
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith<Color?>((
                Set<WidgetState> states,
              ) {
                if (states.contains(WidgetState.selected)) {
                  return positionType == "Buy"
                      ? Colors.green.withValues(alpha: 0.2)
                      : Colors.red.withValues(alpha: 0.2);
                }
                return null;
              }),
              foregroundColor: WidgetStateProperty.resolveWith<Color?>((
                Set<WidgetState> states,
              ) {
                if (states.contains(WidgetState.selected)) {
                  return positionType == "Buy" ? Colors.green : Colors.red;
                }
                return null;
              }),
            ),
          ),
          if (positionType == 'Buy' &&
              _preTradeWashSaleRisk != null &&
              _preTradeWashSaleRisk!.hasRisk) ...[
            const SizedBox(height: 12),
            _buildPreTradeWashSaleBanner(context, _preTradeWashSaleRisk!),
          ],
          const SizedBox(height: 24),
          // Paper Trading Toggle
          SwitchListTile(
            title: const Text("Paper Trade"),
            subtitle: Text(widget.user.source == BrokerageSource.paper
                ? "Paper account — trades are always simulated"
                : "Simulate this trade with virtual money"),
            value: _isPaperTrade,
            // Locked on for paper accounts: a no-op handler keeps the
            // enabled (amber) styling so it doesn't read as unavailable.
            onChanged: widget.user.source == BrokerageSource.paper
                ? (_) {}
                : (val) {
                    setState(() {
                      _isPaperTrade = val;
                      _updateEstimates();
                    });
                  },
            activeThumbColor: Colors.amber,
            secondary:
                Icon(Icons.school, color: _isPaperTrade ? Colors.amber : null),
          ),
          const SizedBox(height: 16),

          // Order Type
          DropdownButtonFormField<String>(
            initialValue: orderType,
            decoration: const InputDecoration(
              labelText: "Order Type",
              border: OutlineInputBorder(),
              filled: true,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 16,
              ),
            ),
            onChanged: (String? newValue) {
              setState(() {
                orderType = newValue!;
                _updateEstimates();
              });
            },
            items: <String>[
              'Market',
              'Limit',
              'Stop',
              'Stop Limit',
              'Trailing Stop',
            ].map<DropdownMenuItem<String>>((String value) {
              return DropdownMenuItem<String>(
                value: value,
                child: Text(value),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // Contracts
          TextFormField(
            controller: quantityCtl,
            keyboardType: const TextInputType.numberWithOptions(decimal: false),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: "Contracts",
              border: const OutlineInputBorder(),
              filled: true,
              suffixText: "contracts",
              suffixIcon: _calculatingDynamicSize
                  ? const Padding(
                      padding: EdgeInsets.all(12.0),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : IconButton(
                      icon: const Icon(Icons.auto_awesome),
                      tooltip: "Calculate Dynamic Size",
                      onPressed: _calculateDynamicSize,
                    ),
            ),
            style: const TextStyle(fontSize: 18),
          ),
          const SizedBox(height: 16),

          // Limit Price (Conditional)
          if (orderType == 'Limit' || orderType == 'Stop Limit') ...[
            TextFormField(
              controller: priceCtl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
              ],
              decoration: const InputDecoration(
                labelText: "Limit Price",
                border: OutlineInputBorder(),
                filled: true,
                prefixText: "\$",
              ),
              style: const TextStyle(fontSize: 18),
            ),
            const SizedBox(height: 16),
          ],

          // Stop Price (Conditional)
          if (orderType == 'Stop' || orderType == 'Stop Limit') ...[
            TextFormField(
              controller: stopPriceCtl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
              ],
              decoration: const InputDecoration(
                labelText: "Stop Price",
                border: OutlineInputBorder(),
                filled: true,
                prefixText: "\$",
              ),
              style: const TextStyle(fontSize: 18),
            ),
            const SizedBox(height: 16),
          ],

          // Trailing Stop Fields
          if (orderType == 'Trailing Stop') ...[
            DropdownButtonFormField<String>(
              initialValue: trailingType,
              decoration: const InputDecoration(
                labelText: "Trail Type",
                border: OutlineInputBorder(),
                filled: true,
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
              ),
              onChanged: (String? newValue) {
                setState(() {
                  trailingType = newValue!;
                });
              },
              items: <String>['Percentage', 'Amount']
                  .map<DropdownMenuItem<String>>((String value) {
                return DropdownMenuItem<String>(
                  value: value,
                  child: Text(value),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: trailingAmountCtl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
              ],
              decoration: InputDecoration(
                labelText: trailingType == 'Percentage'
                    ? "Trail Percent"
                    : "Trail Amount",
                border: const OutlineInputBorder(),
                filled: true,
                prefixText: trailingType == 'Amount' ? "\$" : null,
                suffixText: trailingType == 'Percentage' ? "%" : null,
              ),
              style: const TextStyle(fontSize: 18),
            ),
            const SizedBox(height: 16),
          ],

          // Time in Force
          DropdownButtonFormField<String>(
            initialValue: timeInForce,
            decoration: const InputDecoration(
              labelText: "Time in Force",
              border: OutlineInputBorder(),
              filled: true,
              contentPadding: EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 16,
              ),
            ),
            onChanged: (String? newValue) {
              setState(() {
                timeInForce = newValue!;
              });
            },
            items: <String>['gtc', 'gfd', 'ioc', 'opg']
                .map<DropdownMenuItem<String>>((String value) {
              return DropdownMenuItem<String>(
                value: value,
                child: Text(value.toUpperCase()),
              );
            }).toList(),
          ),
          const SizedBox(height: 24),

          // Summary Section
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text("Estimated Total", style: theme.textTheme.bodyLarge),
                      Text(
                        formatCurrency.format(estimatedTotal),
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_isPaperTrade)
                    Consumer<PaperTradingStore>(
                      builder: (context, paperStore, child) {
                        return Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "Paper Buying Power",
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              formatCurrency.format(paperStore.cashBalance),
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        );
                      },
                    )
                  else
                    Consumer<AccountStore>(
                      builder: (context, accountStore, child) {
                        final buyingPower = accountStore.items.isNotEmpty
                            ? (accountStore.items[0].buyingPower ?? 0.0)
                            : 0.0;
                        return Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "Buying Power",
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              formatCurrency.format(buyingPower),
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Action Button
          SizedBox(
            height: 50,
            child: FilledButton.icon(
              label: const Text(
                "Preview Order",
                style: TextStyle(fontSize: 18),
              ),
              icon: placingOrder
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.visibility),
              onPressed: placingOrder || estimatedTotal <= 0
                  ? null
                  : () {
                      _runRiskGuard();
                    },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            "Review Order",
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          if (positionType == 'Buy' &&
              _preTradeWashSaleRisk != null &&
              _preTradeWashSaleRisk!.hasRisk) ...[
            const SizedBox(height: 12),
            _buildPreTradeWashSaleBanner(context, _preTradeWashSaleRisk!),
          ],
          Builder(
            builder: (context) {
              final spreadAssessment = _evaluateSpreadLiquidity();
              if (!spreadAssessment.shouldShowBanner) {
                return const SizedBox.shrink();
              }
              return Padding(
                padding: const EdgeInsets.only(top: 12),
                child: ExtendedHoursLiquidityBanner(
                  assessment: spreadAssessment,
                  orderType: orderType,
                  suggestedLimitLabel:
                      _suggestedOptionLimitLabel(spreadAssessment),
                  onSwitchToLimit: () =>
                      _applyLimitAtMidpoint(spreadAssessment),
                ),
              );
            },
          ),
          if (_riskGuardWarning != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withValues(alpha: 0.1),
                border: Border.all(color: Colors.orange),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber, color: Colors.orange),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      "RiskGuard Warning: $_riskGuardWarning",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.orange,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.1),
                border: Border.all(color: Colors.green),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(Icons.check_circle, color: Colors.green),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      "RiskGuard Check Passed",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.green,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 24),
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.5),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  Text(
                    "$positionType ${quantityCtl.text} contracts",
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    "${widget.optionInstrument!.chainSymbol} \$${widget.optionInstrument!.strikePrice} ${widget.optionInstrument!.type}",
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.secondary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  _buildPreviewRow("Order Type", orderType),
                  if (orderType == 'Limit' || orderType == 'Stop Limit')
                    _buildPreviewRow("Limit Price", "\$${priceCtl.text}"),
                  if (orderType == 'Stop' || orderType == 'Stop Limit')
                    _buildPreviewRow("Stop Price", "\$${stopPriceCtl.text}"),
                  if (orderType == 'Trailing Stop') ...[
                    _buildPreviewRow("Trail Type", trailingType),
                    _buildPreviewRow(
                      trailingType == 'Percentage'
                          ? "Trail Percent"
                          : "Trail Amount",
                      trailingType == 'Percentage'
                          ? "${trailingAmountCtl.text}%"
                          : formatCurrency.format(
                              double.parse(trailingAmountCtl.text),
                            ),
                    ),
                  ],
                  _buildPreviewRow("Time in Force", timeInForce.toUpperCase()),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12.0),
                    child: Divider(),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text("Estimated Total", style: theme.textTheme.bodyLarge),
                      Text(
                        formatCurrency.format(estimatedTotal),
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_isPaperTrade)
                    Consumer<PaperTradingStore>(
                      builder: (context, paperStore, child) {
                        return Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "Paper Buying Power",
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              formatCurrency.format(paperStore.cashBalance),
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        );
                      },
                    )
                  else
                    Consumer<AccountStore>(
                      builder: (context, accountStore, child) {
                        final buyingPower = accountStore.items.isNotEmpty
                            ? (accountStore.items[0].buyingPower ?? 0.0)
                            : 0.0;
                        return Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              "Buying Power",
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            Text(
                              formatCurrency.format(buyingPower),
                              style: theme.textTheme.bodyMedium,
                            ),
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // AI Conviction & Factor Alignment
          OutlinedButton.icon(
            icon: const Icon(Icons.verified_outlined),
            label: const Text("AI Conviction (Factor Alignment)"),
            onPressed: _showUnifiedConvictionSheet,
          ),
          const SizedBox(height: 8),

          // Devil's Advocate Stress Test
          OutlinedButton.icon(
            icon: const Icon(Icons.psychology_alt_outlined),
            label: const Text("Devil's Advocate (Stress Test Thesis)"),
            onPressed: _showDevilsAdvocateSheet,
          ),
          if (_schwabPreview != null) ...[
            const SizedBox(height: 16),
            SchwabOrderPreviewCard(preview: _schwabPreview!),
          ],
          const SizedBox(height: 32),
          if (_schwabPreview?.hasRejections == true)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Icon(Icons.block, color: theme.colorScheme.onErrorContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      "Order cannot be placed due to Schwab validation rejections. Please edit your order.",
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else if (_evaluateSpreadLiquidity().blocked)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.block,
                          color: theme.colorScheme.onErrorContainer),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          "Live option order blocked by wide bid-ask spread guardrail. Edit your order or wait for tighter liquidity.",
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onErrorContainer,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      key: const ValueKey('recheck-option-quote-btn'),
                      onPressed: () async {
                        final fresh = await _refreshOptionQuote();
                        if (fresh == null && context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Unable to refresh live option quote. Order remains blocked.',
                              ),
                            ),
                          );
                        }
                      },
                      icon: Icon(
                        Icons.refresh,
                        size: 16,
                        color: theme.colorScheme.onErrorContainer,
                      ),
                      label: Text(
                        'Recheck Quote',
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            SlideToConfirm(
              onConfirmed: () {
                _placeOrder();
              },
              text: "Slide to $positionType",
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
              sliderColor: positionType == "Buy" ? Colors.green : Colors.red,
              iconColor: Colors.white,
              textColor: theme.colorScheme.onSurface,
            ),
          const SizedBox(height: 16),
          TextButton(
            child: const Text("Edit Order"),
            onPressed: () {
              setState(() {
                _schwabPreview = null;
                _isPreviewing = false;
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewRow(String label, String value, {bool isBold = false}) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Text(
            value,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _runRiskGuard() async {
    setState(() {
      placingOrder = true;
    });

    try {
      if (_isPaperTrade) {
        setState(() {
          _schwabPreview = null;
          _isPreviewing = true;
          _riskGuardWarning = null;
        });
        return;
      }

      var accountStore = Provider.of<AccountStore>(context, listen: false);
      var agenticProvider = Provider.of<AgenticTradingProvider>(
        context,
        listen: false,
      );

      SchwabOrderPreview? schwabPreview;
      if (widget.user.source == BrokerageSource.schwab &&
          widget.service is SchwabService &&
          widget.optionInstrument != null &&
          accountStore.items.isNotEmpty) {
        final schwabService = widget.service as SchwabService;
        final previewQty = int.tryParse(quantityCtl.text) ?? 1;
        final limitPrice = (orderType == 'Limit' || orderType == 'Stop Limit')
            ? (double.tryParse(priceCtl.text) ?? 0.0)
            : 0.0;
        final stopPrice = (orderType == 'Stop' || orderType == 'Stop Limit')
            ? double.tryParse(stopPriceCtl.text)
            : null;

        String positionEffect = "open";
        if (widget.optionPosition != null) {
          if (widget.optionPosition!.direction == "debit") {
            if (positionType == "Sell") {
              positionEffect = "close";
            }
          } else if (widget.optionPosition!.direction == "credit") {
            if (positionType == "Buy") {
              positionEffect = "close";
            }
          }
        }

        try {
          schwabPreview = await schwabService.previewOptionsOrder(
            widget.user,
            accountStore.items[0],
            widget.optionInstrument!,
            positionType == 'Buy' ? 'buy' : 'sell',
            positionEffect,
            'debit',
            limitPrice,
            previewQty,
            type: orderType.toLowerCase().replaceAll(' ', '_'),
            stopPrice: stopPrice,
            timeInForce: timeInForce,
          );
        } catch (e) {
          debugPrint('Schwab option order preview error: $e');
        }
      }

      final portfolioState = <String, dynamic>{};
      if (accountStore.items.isNotEmpty) {
        final buyingPower = accountStore.items[0].buyingPower ?? 0.0;
        portfolioState['buyingPower'] = buyingPower;
        portfolioState['cashAvailable'] =
            accountStore.items[0].portfolioCash ?? 0.0;
        if (widget.optionPosition != null) {
          portfolioState[widget.optionInstrument!.chainSymbol] = {
            'quantity': widget.optionPosition!.quantity,
            'price': widget.optionPosition!.averageOpenPrice,
            'multiplier': 100,
          };
        }
      }

      double qty = double.tryParse(quantityCtl.text) ?? 0;
      double price = 0;
      if (orderType == 'Limit') {
        price = double.tryParse(priceCtl.text) ?? 0;
      } else if (orderType == 'Stop') {
        price = double.tryParse(stopPriceCtl.text) ?? 0;
      } else if (orderType == 'Stop Limit') {
        price = double.tryParse(priceCtl.text) ?? 0;
      } else {
        price = widget.optionInstrument?.optionMarketData?.markPrice ?? 0;
      }

      final proposal = {
        'symbol': widget.optionInstrument?.chainSymbol,
        'quantity': qty,
        'price': price,
        'action': positionType?.toUpperCase() ?? 'BUY',
        'orderType': orderType,
        'isOption': true,
        'multiplier': 100,
      };

      final result =
          await FirebaseFunctions.instance.httpsCallable('riskguardTask').call({
        'proposal': proposal,
        'portfolioState': portfolioState,
        'config': agenticProvider.config.toRiskGuardConfig(),
      });

      final data = result.data;
      if (data['approved'] == true) {
        setState(() {
          _schwabPreview = schwabPreview;
          _isPreviewing = true;
          _riskGuardWarning = null;
        });
      } else {
        if (mounted) {
          final proceed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('RiskGuard Warning'),
              content: Text(data['reason'] ?? 'Trade rejected by RiskGuard.'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Proceed Anyway'),
                ),
              ],
            ),
          );

          if (proceed == true) {
            setState(() {
              _schwabPreview = schwabPreview;
              _isPreviewing = true;
              _riskGuardWarning = data['reason'];
            });
          }
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('RiskGuard check failed: $e')));
      }
    } finally {
      if (mounted) {
        setState(() {
          placingOrder = false;
        });
      }
    }
  }

  Future<void> _calculateDynamicSize() async {
    if (_calculatingDynamicSize) return;
    setState(() {
      _calculatingDynamicSize = true;
    });

    try {
      var accountStore = Provider.of<AccountStore>(context, listen: false);
      var agenticProvider = Provider.of<AgenticTradingProvider>(
        context,
        listen: false,
      );
      final portfolioState = <String, dynamic>{};
      if (accountStore.items.isNotEmpty) {
        final buyingPower = accountStore.items[0].buyingPower ?? 0.0;
        final cash = accountStore.items[0].portfolioCash ?? buyingPower;
        portfolioState['cash'] = cash;
        portfolioState['buyingPower'] = buyingPower;
        portfolioState['cashAvailable'] =
            accountStore.items[0].portfolioCash ?? 0.0;
        if (widget.optionPosition != null &&
            widget.optionInstrument?.chainSymbol != null) {
          portfolioState[widget.optionInstrument!.chainSymbol] = {
            'quantity': widget.optionPosition!.quantity,
            'price': widget.optionPosition!.averageOpenPrice,
            'multiplier': 100,
          };
        }
      }

      final result = await FirebaseFunctions.instance
          .httpsCallable('calculatePositionSize')
          .call({
        'symbol': widget.optionInstrument?.chainSymbol,
        'portfolioState': portfolioState,
        'config': agenticProvider.config.toRiskGuardConfig(),
      });

      final data = result.data;
      if (data['status'] == 'success') {
        final qty = data['quantity'];
        final details = data['details'];

        if (qty < 0) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                "Trade Disallowed: Calculated size is negative ($qty). ${details['reason'] ?? ''}",
              ),
              behavior: SnackBarBehavior.floating,
              backgroundColor: Colors.red,
            ),
          );
        } else {
          setState(() {
            quantityCtl.text = qty.toString();
          });

          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                "Dynamic Size: $qty (ATR: ${details['atr'].toStringAsFixed(2)})",
              ),
              behavior: SnackBarBehavior.floating,
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error: ${data['message']}"),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      debugPrint('Dynamic size calculation failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error: $e"),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _calculatingDynamicSize = false;
        });
      }
    }
  }

  /// Routes a paper trade through the resting-order engine. Market orders
  /// fill immediately; limit/stop orders rest until their trigger price.
  Future<void> _placePaperOrder() async {
    try {
      final result =
          await Provider.of<PaperTradingStore>(context, listen: false)
              .submitOptionOrder(
        optionInstrument: widget.optionInstrument!,
        quantity: double.parse(quantityCtl.text),
        side: (positionType ?? "Buy").toLowerCase(),
        orderType: orderType.toLowerCase().replaceAll(' ', '_'),
        limitPrice: double.tryParse(priceCtl.text),
        stopPrice: double.tryParse(stopPriceCtl.text),
        marketPrice: widget.optionInstrument?.optionMarketData?.markPrice,
        timeInForce: timeInForce,
        trailType:
            orderType == 'Trailing Stop' ? trailingType.toLowerCase() : null,
        trailValue: orderType == 'Trailing Stop'
            ? double.tryParse(trailingAmountCtl.text)
            : null,
      );

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(result.state == 'filled'
            ? "Paper order filled!"
            : "Paper order placed — working until it triggers."),
        backgroundColor: Colors.green,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text("Paper Trade Error: $e"),
        backgroundColor: Colors.red,
      ));
    } finally {
      if (mounted) {
        setState(() {
          placingOrder = false;
        });
      }
    }
  }

  Future<void> _placeOrder() async {
    setState(() {
      placingOrder = true;
    });

    if (_isPaperTrade) {
      await _placePaperOrder();
      return;
    }

    if (widget.riskCircuitBreakerService == null) {
      await _riskCircuitBreakerService.loadConfig(user: widget.appUser);
      if (!mounted) return;
    }
    final freshOptionQuote = await _refreshOptionQuote();
    if (!mounted) return;
    final spreadAssessment = _evaluateSpreadLiquidity(
      overrideBid: freshOptionQuote?.bidPrice,
      overrideAsk: freshOptionQuote?.askPrice,
      useOverrideOnly: true,
    );
    if (spreadAssessment.blocked) {
      if (mounted) {
        setState(() {
          placingOrder = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              spreadAssessment.warningMessage ??
                  'Live option order blocked by wide bid-ask spread guardrail.',
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
      return;
    }

    UserRole? currentUserRole;
    try {
      currentUserRole = app_main.userRole;
    } catch (_) {
      currentUserRole = null;
    }

    final isRiskGuardrailsEnabled =
        FeatureAccessService.instance.isFeatureEnabled(
      FeatureBundle.riskGuardrails,
      userRole: currentUserRole,
    );

    if (isRiskGuardrailsEnabled) {
      final riskService =
          widget.riskCircuitBreakerService ?? RiskCircuitBreakerService();
      await riskService.loadConfig();
      if (riskService.config.isExecutionBlocked) {
        setState(() {
          placingOrder = false;
        });
        if (mounted) {
          await showDialog(
            context: context,
            builder: (context) => AlertDialog(
              icon: const Icon(Icons.shield_outlined,
                  color: Colors.red, size: 36),
              title: const Text('Circuit Breaker Active'),
              content: Text(
                riskService.config.isInCoolingOff
                    ? 'Trading execution is currently suspended by your Risk Circuit Breaker.\n\n${riskService.config.tripReason ?? "Mandatory cooling-off period active."}\n\nPlease take a break and reset your mindset before placing new orders.'
                    : 'Trading execution is locked.\n\n${riskService.config.tripReason ?? "Autonomous risk circuit breaker tripped."}',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
        return;
      }

      // Evaluate prospective order size against tilt & revenge-trading safeguards
      final double estPrice = double.tryParse(priceCtl.text) ??
          widget.optionInstrument?.optionMarketData?.markPrice ??
          0.0;
      final double estQty = double.tryParse(quantityCtl.text) ?? 1.0;
      final double prospectiveNotional = estPrice * estQty * 100.0;
      final sizeEval = riskService.evaluateOrderSize(
        prospectiveOrderSize: prospectiveNotional,
      );
      if (!sizeEval.allowed) {
        setState(() {
          placingOrder = false;
        });
        if (mounted) {
          await showDialog(
            context: context,
            builder: (context) => AlertDialog(
              icon: const Icon(Icons.psychology_outlined,
                  color: Colors.orange, size: 36),
              title: const Text('Revenge Sizing Safeguard'),
              content: Text(
                sizeEval.reason ??
                    'Order blocked to prevent emotional revenge-trading sizing spikes.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
        return;
      }
    }

    if (!mounted) return;
    var accountStore = Provider.of<AccountStore>(context, listen: false);

    if (_riskGuardWarning != null) {
      await widget.analytics.logEvent(
        name: 'risk_guard_override',
        parameters: {
          'symbol': widget.optionInstrument!.chainSymbol,
          'reason': _riskGuardWarning!,
          'order_type': orderType,
        },
      );
    }

    try {
      String type = 'market';
      String trigger = 'immediate';
      double price = 0;
      double? stopPrice;
      Map<String, dynamic>? trailingPeg;

      if (orderType == 'Limit') {
        type = 'limit';
        price = double.parse(priceCtl.text);
      } else if (orderType == 'Stop') {
        type = 'market';
        trigger = 'stop';
        stopPrice = double.parse(stopPriceCtl.text);
        price = double.parse(stopPriceCtl.text);
      } else if (orderType == 'Stop Limit') {
        type = 'limit';
        trigger = 'stop';
        stopPrice = double.parse(stopPriceCtl.text);
        price = double.parse(priceCtl.text);
      } else if (orderType == 'Trailing Stop') {
        type = 'market';
        trigger = 'stop';
        trailingPeg = {
          'type': trailingType.toLowerCase(),
          'value': double.parse(trailingAmountCtl.text),
        };
        price = widget.optionInstrument?.optionMarketData?.markPrice ?? 0;
      } else {
        // Market
        price = double.parse(priceCtl.text);
      }

      String positionEffect = "open";
      if (widget.optionPosition != null) {
        if (widget.optionPosition!.direction == "debit") {
          // Long position
          if (positionType == "Sell") {
            positionEffect = "close";
          }
        } else if (widget.optionPosition!.direction == "credit") {
          // Short position
          if (positionType == "Buy") {
            positionEffect = "close";
          }
        }
      }

      var orderJson = await widget.service.placeOptionsOrder(
        widget.user,
        accountStore.items[0],
        widget.optionInstrument!,
        positionType == "Buy" ? "buy" : "sell", // side
        positionEffect, //positionEffect
        "debit", //creditOrDebit
        price,
        int.parse(quantityCtl.text),
        type: type,
        trigger: trigger,
        stopPrice: stopPrice,
        timeInForce: timeInForce,
        trailingPeg: trailingPeg,
      );

      var newOrder = OptionOrder.fromJson(orderJson);

      if (!mounted) return;

      if (newOrder.state == "confirmed" || newOrder.state == "unconfirmed") {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              "Order to $positionType ${widget.optionInstrument!.chainSymbol} \$${widget.optionInstrument!.strikePrice} ${widget.optionInstrument!.type} placed.",
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error placing order. State: ${newOrder.state}"),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Error: $e"),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          placingOrder = false;
        });
      }
    }
  }

  void _showTemplatesDialog() {
    showModalBottomSheet(
      context: context,
      builder: (context) {
        return Consumer<OrderTemplateStore>(
          builder: (context, store, child) {
            return Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.add),
                  title: const Text('Save current as template'),
                  onTap: () {
                    Navigator.pop(context);
                    _showSaveTemplateDialog();
                  },
                ),
                const Divider(),
                Expanded(
                  child: ListView.builder(
                    itemCount: store.templates.length,
                    itemBuilder: (context, index) {
                      final template = store.templates[index];
                      return ListTile(
                        title: Text(template.name),
                        subtitle: Text(
                          '${template.symbol != null ? "${template.symbol} " : ""}${template.positionType} ${template.orderType} ${template.quantity != null ? "${template.quantity} contracts" : ""}',
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete),
                          onPressed: () {
                            store.deleteTemplate(template.id);
                          },
                        ),
                        onTap: () {
                          _applyTemplate(template);
                          Navigator.pop(context);
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showSaveTemplateDialog() {
    final nameCtl = TextEditingController();
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Save Template'),
          content: TextField(
            controller: nameCtl,
            decoration: const InputDecoration(labelText: 'Template Name'),
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                if (nameCtl.text.isNotEmpty) {
                  _saveTemplate(nameCtl.text);
                  Navigator.pop(context);
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  void _saveTemplate(String name) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final store = context.read<OrderTemplateStore>();
    final existing = store.getTemplateByName(name);

    if (existing != null) {
      showDialog(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Overwrite Template?'),
          content: Text(
            'A template named "$name" already exists. Do you want to overwrite it?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context);
                _performSave(name, existing.id);
              },
              child: const Text('Overwrite'),
            ),
          ],
        ),
      );
    } else {
      _performSave(name, DateTime.now().millisecondsSinceEpoch.toString());
    }
  }

  void _performSave(String name, String id) {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    final template = OrderTemplate(
      id: id,
      userId: user.uid,
      name: name,
      symbol: widget.optionInstrument?.chainSymbol,
      positionType: positionType ?? 'Buy',
      orderType: orderType,
      timeInForce: timeInForce,
      trailingType: trailingType,
      quantity: double.tryParse(quantityCtl.text),
      price: double.tryParse(priceCtl.text),
      stopPrice: double.tryParse(stopPriceCtl.text),
      trailingAmount: double.tryParse(trailingAmountCtl.text),
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    context.read<OrderTemplateStore>().addTemplate(template);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Template saved')));
  }

  void _applyTemplate(OrderTemplate template) {
    setState(() {
      positionType = template.positionType;
      orderType = template.orderType;
      timeInForce = template.timeInForce;
      if (template.trailingType != null) trailingType = template.trailingType!;

      if (template.quantity != null) {
        quantityCtl.text = template.quantity.toString();
      }
      if (template.price != null) priceCtl.text = template.price.toString();
      if (template.stopPrice != null) {
        stopPriceCtl.text = template.stopPrice.toString();
      }
      if (template.trailingAmount != null) {
        trailingAmountCtl.text = template.trailingAmount.toString();
      }

      _updateEstimates();
    });
  }
}
