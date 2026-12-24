import 'dart:async';
import 'dart:convert';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/account.dart';
import 'package:robinhood_options_mobile/model/account_store.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/instrument_order.dart';
import 'package:robinhood_options_mobile/model/instrument_order_store.dart';
import 'package:robinhood_options_mobile/model/instrument_position.dart';
import 'package:robinhood_options_mobile/model/order_template.dart';
import 'package:robinhood_options_mobile/model/order_template_store.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';
import 'package:robinhood_options_mobile/model/quote_store.dart';
import 'package:robinhood_options_mobile/model/user.dart' as app_model;
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/constants.dart';
import 'package:robinhood_options_mobile/model/instrument_buying_power.dart';
import 'package:robinhood_options_mobile/model/tax_lot.dart';
import 'package:robinhood_options_mobile/model/wash_sale_record.dart';
import 'package:robinhood_options_mobile/services/tax_optimization_service.dart';
import 'package:robinhood_options_mobile/services/extended_hours_liquidity_guard.dart';
import 'package:robinhood_options_mobile/services/risk_circuit_breaker_service.dart';
import 'package:robinhood_options_mobile/services/robinhood_streamer_service.dart';
import 'package:robinhood_options_mobile/utils/stream_throttle_transformer.dart';
import 'package:robinhood_options_mobile/widgets/extended_hours_liquidity_badge.dart';
import 'package:robinhood_options_mobile/widgets/instrument_buying_power_widget.dart';
import 'package:robinhood_options_mobile/model/schwab_order_preview.dart';
import 'package:robinhood_options_mobile/services/schwab_service.dart';
import 'package:robinhood_options_mobile/widgets/schwab_order_preview_card.dart';
import 'package:robinhood_options_mobile/widgets/slide_to_confirm_widget.dart';
import 'package:robinhood_options_mobile/widgets/tax_lot_selection_sheet.dart';
import 'package:robinhood_options_mobile/widgets/devils_advocate_widget.dart';
import 'package:robinhood_options_mobile/widgets/unified_conviction_widget.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';

class TradeInstrumentWidget extends StatefulWidget {
  const TradeInstrumentWidget(this.brokerageUser, this.service,
      //this.account,
      {super.key,
      required this.analytics,
      required this.observer,
      this.stockPosition,
      this.instrument,
      this.positionType = "Buy",
      this.initialIsPaperTrade = false,
      this.initialTaxLotStrategy,
      this.riskCircuitBreakerService,
      this.appUser});

  final FirebaseAnalytics analytics;
  final FirebaseAnalyticsObserver observer;
  final BrokerageUser brokerageUser;
  final IBrokerageService service;
  //final Account account;
  final InstrumentPosition? stockPosition;
  final Instrument? instrument;
  final String? positionType;
  final bool initialIsPaperTrade;
  final TaxLotStrategy? initialTaxLotStrategy;
  final RiskCircuitBreakerService? riskCircuitBreakerService;
  final app_model.User? appUser;

  @override
  State<TradeInstrumentWidget> createState() => _TradeInstrumentWidgetState();
}

class _TradeInstrumentWidgetState extends State<TradeInstrumentWidget> {
  String? positionType;
  String orderType = "Market"; // Market, Limit, Stop, Stop Limit, Trailing Stop
  String timeInForce = "gtc";
  String trailingType = "Percentage"; // Percentage, Amount
  late bool _isPaperTrade;

  var quantityCtl = TextEditingController(text: '1');
  var priceCtl = TextEditingController();
  var stopPriceCtl = TextEditingController();
  var trailingAmountCtl = TextEditingController();

  bool placingOrder = false;
  bool _enableBracketOrder = false;
  final _takeProfitCtl = TextEditingController();
  final _stopLossCtl = TextEditingController();
  bool _calculatingDynamicSize = false;
  bool _isPreviewing = false;
  double estimatedTotal = 0.0;
  String? _riskGuardWarning;
  InstrumentBuyingPower? _instrumentBuyingPower;
  InstrumentTradeWarnings? _instrumentWarnings;
  SchwabOrderPreview? _schwabPreview;
  PreTradeWashSaleRisk? _preTradeWashSaleRisk;
  late RiskCircuitBreakerService _riskCircuitBreakerService;
  StreamSubscription<RobinhoodEquityQuoteUpdate>? _liveQuoteSub;
  RobinhoodStreamerService? _subscribedStreamer;
  String? _retainedSymbol;
  double? _liveBidPrice;
  double? _liveAskPrice;

  SpreadLiquidityAssessment _evaluateSpreadLiquidity({
    double? overrideBid,
    double? overrideAsk,
    bool useOverrideOnly = false,
  }) {
    final quote = widget.instrument?.quoteObj;
    return _riskCircuitBreakerService.evaluateSpreadLiquidity(
      bidPrice:
          useOverrideOnly ? overrideBid : (_liveBidPrice ?? quote?.bidPrice),
      askPrice:
          useOverrideOnly ? overrideAsk : (_liveAskPrice ?? quote?.askPrice),
      isOption: false,
      isPaperTrade: _isPaperTrade,
      lastExtendedHoursPrice: quote?.lastExtendedHoursTradePrice,
      previousClose: quote?.adjustedPreviousClose ?? quote?.previousClose,
      quantity: double.tryParse(quantityCtl.text),
      user: widget.appUser,
    );
  }

  double _snappedEquityMidpoint(double midpoint) {
    final tick = widget.instrument?.minTickSize;
    return ExtendedHoursLiquidityGuard.snapToTick(
      midpoint,
      tickSize: tick,
    );
  }

  String _suggestedEquityLimitLabel(SpreadLiquidityAssessment assessment) {
    final mid = assessment.midpoint;
    if (mid == null || !mid.isFinite || mid <= 0) return 'Set Limit';
    final snapped = _snappedEquityMidpoint(mid);
    final formatted = ExtendedHoursLiquidityGuard.formatPriceForTick(
      snapped,
      tickSize: widget.instrument?.minTickSize,
    );
    return 'Set Limit @ \$$formatted';
  }

  void _applyLimitAtMidpoint(SpreadLiquidityAssessment assessment) {
    final mid = assessment.midpoint;
    if (mid == null || !mid.isFinite || mid <= 0) return;
    final snapped = _snappedEquityMidpoint(mid);
    final formatted = ExtendedHoursLiquidityGuard.formatPriceForTick(
      snapped,
      tickSize: widget.instrument?.minTickSize,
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

  List<TaxLot> _taxLots = [];
  TaxLotStrategy _selectedTaxLotStrategy = TaxLotStrategy.fifo;
  Map<String, double> _manualTaxLotAllocations = {};
  TaxLotAllocation? _currentTaxLotAllocation;
  bool _loadingTaxLots = false;

  @override
  void initState() {
    super.initState();
    positionType = widget.positionType;
    _selectedTaxLotStrategy =
        widget.initialTaxLotStrategy ?? TaxLotStrategy.fifo;
    _isPaperTrade = widget.brokerageUser.source == BrokerageSource.paper ||
        widget.initialIsPaperTrade;
    _riskCircuitBreakerService =
        widget.riskCircuitBreakerService ?? RiskCircuitBreakerService();
    widget.analytics.logScreenView(screenName: 'Trade Instrument');

    double price = widget.instrument?.quoteObj?.lastExtendedHoursTradePrice ??
        widget.instrument?.quoteObj?.lastTradePrice ??
        0.0;
    priceCtl.text = price.toString();
    stopPriceCtl.text = price.toString();
    _takeProfitCtl.text = (price * 1.10).toStringAsFixed(2);
    _stopLossCtl.text = (price * 0.95).toStringAsFixed(2);
    trailingAmountCtl.text = "5"; // Default 5%

    quantityCtl.addListener(_updateEstimates);
    priceCtl.addListener(_updateEstimates);
    stopPriceCtl.addListener(_updateEstimates);
    trailingAmountCtl.addListener(_updateEstimates);
    _updateEstimates();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          context.read<OrderTemplateStore>().loadTemplates(user.uid);
        }
      } catch (_) {}
      _loadInstrumentBuyingPowerAndWarnings();
      _evaluatePreTradeWashSaleRisk();
      if (widget.riskCircuitBreakerService == null) {
        _riskCircuitBreakerService.loadConfig(user: widget.appUser).then((_) {
          if (mounted) setState(() {});
        });
      }
      final streamer = RobinhoodStreamerService.activeInstance;
      final sym = widget.instrument?.symbol.toUpperCase();
      final canUseRobinhoodStream =
          widget.brokerageUser.source == BrokerageSource.robinhood &&
              widget.brokerageUser.refreshEnabled;
      if (canUseRobinhoodStream &&
          streamer != null &&
          sym != null &&
          sym.isNotEmpty) {
        _subscribedStreamer = streamer;
        _retainedSymbol = sym;
        streamer.retainEquity(sym);
        // Filter Quote events before throttling so Trade events never overwrite
        // a pending bid/ask widening update while avoiding per-tick rebuilds.
        _liveQuoteSub = streamer.equityQuotes
            .where((update) =>
                update.symbol.toUpperCase() == sym &&
                (update.bidPrice != null || update.askPrice != null))
            .transform(
              StreamThrottleTransformer<RobinhoodEquityQuoteUpdate>(
                const Duration(milliseconds: 250),
                keySelector: (update) => update.symbol,
              ),
            )
            .listen((update) {
          if (!mounted) return;
          final nextBid = update.bidPrice ?? _liveBidPrice;
          final nextAsk = update.askPrice ?? _liveAskPrice;
          if (nextBid == _liveBidPrice && nextAsk == _liveAskPrice) return;
          setState(() {
            _liveBidPrice = nextBid;
            _liveAskPrice = nextAsk;
          });
        });
      }
      if (positionType == 'Sell') {
        _loadTaxLots();
      }
    });
  }

  void _loadTaxLots() async {
    final symbol = widget.instrument?.symbol;
    if (symbol == null || symbol.isEmpty) return;

    final accountStore = Provider.of<AccountStore>(context, listen: false);
    if (accountStore.items.isEmpty) return;
    final account = accountStore.items[0];

    setState(() {
      _loadingTaxLots = true;
    });

    try {
      final lots = await widget.service.getEquityTaxLots(
        widget.brokerageUser,
        account,
        symbol,
      );
      if (mounted) {
        setState(() {
          _taxLots = lots;
          _loadingTaxLots = false;
        });
        _recalculateTaxLotAllocation();
      }
    } catch (e) {
      debugPrint('Error loading tax lots: $e');
      if (mounted) {
        setState(() {
          _loadingTaxLots = false;
        });
      }
    }
  }

  void _recalculateTaxLotAllocation() {
    if (positionType != 'Sell' || _taxLots.isEmpty) {
      _currentTaxLotAllocation = null;
      return;
    }

    final qty = double.tryParse(quantityCtl.text) ?? 0.0;
    if (qty <= 0) {
      _currentTaxLotAllocation = null;
      return;
    }

    double price = 0.0;
    if (orderType == 'Limit' || orderType == 'Stop Limit') {
      price = double.tryParse(priceCtl.text) ?? 0.0;
    } else if (orderType == 'Stop') {
      price = double.tryParse(stopPriceCtl.text) ?? 0.0;
    } else {
      price = widget.instrument?.quoteObj?.lastTradePrice ?? 0.0;
    }

    _currentTaxLotAllocation = TaxOptimizationService.applyTaxLotStrategy(
      lots: _taxLots,
      strategy: _selectedTaxLotStrategy,
      orderQuantity: qty,
      currentPrice: price,
      manualAllocations: _manualTaxLotAllocations,
    );
  }

  Future<void> _openTaxLotSelectionSheet() async {
    final qty = double.tryParse(quantityCtl.text) ?? 0.0;
    if (qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a sell quantity first.')),
      );
      return;
    }

    final symbol = widget.instrument?.symbol ?? '';
    double price = 0.0;
    if (orderType == 'Limit' || orderType == 'Stop Limit') {
      price = double.tryParse(priceCtl.text) ?? 0.0;
    } else if (orderType == 'Stop') {
      price = double.tryParse(stopPriceCtl.text) ?? 0.0;
    } else {
      price = widget.instrument?.quoteObj?.lastTradePrice ?? 0.0;
    }

    await TaxLotSelectionSheet.show(
      context,
      symbol: symbol,
      orderQuantity: qty,
      currentPrice: price,
      taxLots: _taxLots,
      initialAllocations: _manualTaxLotAllocations,
      onAllocationsSaved: (allocations) {
        if (mounted) {
          setState(() {
            _manualTaxLotAllocations = allocations;
            _selectedTaxLotStrategy = TaxLotStrategy.specified;
            _recalculateTaxLotAllocation();
          });
        }
      },
    );
  }

  void _loadInstrumentBuyingPowerAndWarnings() async {
    final instrumentId = widget.instrument?.id;
    if (instrumentId == null || instrumentId.isEmpty) return;

    final accountStore = Provider.of<AccountStore>(context, listen: false);
    final accountNumber = accountStore.items.isNotEmpty
        ? accountStore.items[0].accountNumber
        : 'default_account';

    try {
      final bpJson = await widget.service.getInstrumentBuyingPower(
          widget.brokerageUser, accountNumber, instrumentId);
      final warnJson = await widget.service
          .getInstrumentWarnings(widget.brokerageUser, instrumentId);

      if (mounted) {
        setState(() {
          if (bpJson != null) {
            _instrumentBuyingPower = InstrumentBuyingPower.fromJson(
                instrumentId, bpJson,
                defaultAccount: accountNumber);
          }
          if (warnJson != null) {
            _instrumentWarnings =
                InstrumentTradeWarnings.fromJson(instrumentId, warnJson);
          }
        });
      }
    } catch (e) {
      debugPrint('Error fetching instrument buying power & warnings: $e');
    }
  }

  void _evaluatePreTradeWashSaleRisk() {
    final sym = widget.instrument?.symbol;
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
                    ? 'Under IRS Revenue Ruling 2008-5, selling a security at a loss in a taxable account and repurchasing substantially identical securities within the 61-day window in an IRA (Traditional or Roth) permanently disallows the loss. Crucially, unlike taxable accounts, the basis of shares inside the IRA is NOT increased. The tax deduction is permanently forfeited forever.'
                    : 'Under IRC Section 1091, a wash sale occurs when you sell a stock or security at a loss and within 30 days before or after buy substantially identical securities. The realized loss is disallowed for the current tax year and added to the cost basis of the replacement shares, deferring the loss until the replacement position is closed.',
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
                  '• Cross-account rule applies across all your accounts and linked IRAs.'),
              const Text(
                  '• Use correlated replacement ETFs or wait until safe repurchase date to avoid penalty.'),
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
    final symbol = widget.instrument?.symbol ?? '';
    if (symbol.isEmpty) return;
    GenerativeService? generativeService;
    try {
      generativeService =
          Provider.of<GenerativeService?>(context, listen: false);
    } catch (_) {}
    final direction = positionType == "Sell" ? "Bearish" : "Bullish";
    final price = widget.instrument?.quoteObj?.lastTradePrice;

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
    final symbol = widget.instrument?.symbol ?? '';
    if (symbol.isEmpty) return;
    GenerativeService? generativeService;
    try {
      generativeService =
          Provider.of<GenerativeService?>(context, listen: false);
    } catch (_) {}
    final direction = positionType == "Sell" ? "Bearish" : "Bullish";
    final price = widget.instrument?.quoteObj?.lastTradePrice;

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

  void _showInstrumentBuyingPowerSheet() {
    InstrumentBuyingPowerSheet.show(
      context,
      symbol: widget.instrument?.symbol ?? 'Instrument',
      name: widget.instrument?.simpleName ?? widget.instrument?.name,
      buyingPower: _instrumentBuyingPower,
      warnings: _instrumentWarnings,
    );
  }

  @override
  void dispose() {
    _liveQuoteSub?.cancel();
    if (_subscribedStreamer != null && _retainedSymbol != null) {
      _subscribedStreamer!.releaseEquity(_retainedSymbol!);
    }
    quantityCtl.dispose();
    priceCtl.dispose();
    stopPriceCtl.dispose();
    trailingAmountCtl.dispose();
    _takeProfitCtl.dispose();
    _stopLossCtl.dispose();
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
        // For stop orders, we estimate based on the stop price as a proxy for execution
        price = double.tryParse(stopPriceCtl.text) ?? 0;
      } else if (orderType == 'Stop Limit') {
        price = double.tryParse(priceCtl.text) ?? 0;
      } else if (orderType == 'Trailing Stop') {
        // Estimate based on current price
        price = widget.instrument?.quoteObj?.lastTradePrice ?? 0;
      } else {
        // Market
        price = widget.instrument?.quoteObj?.lastTradePrice ?? 0;
      }
      estimatedTotal = qty * price;
      _recalculateTaxLotAllocation();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quote = widget.instrument?.quoteObj;
    final currentPrice = quote?.lastTradePrice ?? 0.0;

    return Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${widget.instrument!.symbol} Stock'),
              Text(formatCurrency.format(currentPrice),
                  style: theme.textTheme.labelMedium
                      ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
            ],
          ),
          actions: [
            if (!_isPreviewing)
              IconButton(
                icon: const Icon(Icons.save_as),
                onPressed: _showTemplatesDialog,
                tooltip: 'Order Templates',
              )
          ],
        ),
        body: _isPreviewing ? _buildPreview(context) : _buildForm(context));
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
              suggestedLimitLabel: _suggestedEquityLimitLabel(spreadAssessment),
              onSwitchToLimit: () => _applyLimitAtMidpoint(spreadAssessment),
            ),
            const SizedBox(height: 8),
          ],
          // Instrument Trade Warnings Banner (if any)
          if (_instrumentWarnings != null &&
              _instrumentWarnings!.hasWarnings) ...[
            InstrumentTradeWarningsBanner(
              warnings: _instrumentWarnings!,
              onTapDetails: _showInstrumentBuyingPowerSheet,
            ),
            const SizedBox(height: 8),
          ],
          if (positionType == 'Buy' &&
              _preTradeWashSaleRisk != null &&
              _preTradeWashSaleRisk!.hasRisk) ...[
            _buildPreTradeWashSaleBanner(context, _preTradeWashSaleRisk!),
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
              if (positionType == "Sell" &&
                  _taxLots.isEmpty &&
                  !_loadingTaxLots) {
                _loadTaxLots();
              } else {
                _recalculateTaxLotAllocation();
              }
            },
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith<Color?>(
                (Set<WidgetState> states) {
                  if (states.contains(WidgetState.selected)) {
                    return positionType == "Buy"
                        ? Colors.green.withValues(alpha: 0.2)
                        : Colors.red.withValues(alpha: 0.2);
                  }
                  return null;
                },
              ),
              foregroundColor: WidgetStateProperty.resolveWith<Color?>(
                (Set<WidgetState> states) {
                  if (states.contains(WidgetState.selected)) {
                    return positionType == "Buy" ? Colors.green : Colors.red;
                  }
                  return null;
                },
              ),
            ),
          ),
          // Paper Trading Toggle
          SwitchListTile(
            title: const Text("Paper Trade"),
            subtitle: Text(widget.brokerageUser.source == BrokerageSource.paper
                ? "Paper account — trades are always simulated"
                : "Simulate this trade with virtual money"),
            value: _isPaperTrade,
            // Locked on for paper accounts: a no-op handler keeps the
            // enabled (amber) styling so it doesn't read as unavailable.
            onChanged: widget.brokerageUser.source == BrokerageSource.paper
                ? (_) {}
                : (val) {
                    setState(() {
                      _isPaperTrade = val;
                    });
                  },
            activeThumbColor: Colors.amber,
            secondary:
                Icon(Icons.school, color: _isPaperTrade ? Colors.amber : null),
          ),
          const SizedBox(height: 16),
          const SizedBox(height: 8),

          // Order Type
          DropdownButtonFormField<String>(
            initialValue: orderType,
            decoration: const InputDecoration(
              labelText: "Order Type",
              border: OutlineInputBorder(),
              filled: true,
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
              'Trailing Stop'
            ].map<DropdownMenuItem<String>>((String value) {
              return DropdownMenuItem<String>(
                value: value,
                child: Text(value),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // Shares
          TextFormField(
            controller: quantityCtl,
            keyboardType: const TextInputType.numberWithOptions(decimal: false),
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: "Shares",
              border: const OutlineInputBorder(),
              filled: true,
              suffixText: "shares",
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
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))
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
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))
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
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))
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
              contentPadding:
                  EdgeInsets.symmetric(horizontal: 16, vertical: 16),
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
          const SizedBox(height: 16),

          // Bracket Exit Protection (OTOCO)
          if (orderType == 'Market' || orderType == 'Limit')
            _buildBracketProtectionSection(theme),
          const SizedBox(height: 24),

          // Tax Lot Matching Section (Sell Orders)
          if (positionType == 'Sell') ...[
            _buildTaxLotSection(context),
            const SizedBox(height: 24),
          ],

          // Summary Section
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerHighest
                .withValues(alpha: 0.5),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
                            Text("Paper Buying Power",
                                style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant)),
                            Text(formatCurrency.format(paperStore.cashBalance),
                                style: theme.textTheme.bodyMedium),
                          ],
                        );
                      },
                    )
                  else if (_instrumentBuyingPower != null)
                    InstrumentBuyingPowerSummaryTile(
                      buyingPower: _instrumentBuyingPower!,
                      showShort: positionType == "Sell" &&
                          widget.stockPosition == null,
                      onTap: _showInstrumentBuyingPowerSheet,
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
                            Text("Buying Power",
                                style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant)),
                            Text(formatCurrency.format(buyingPower),
                                style: theme.textTheme.bodyMedium),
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
          const SizedBox(height: 12),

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
                      ))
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

  Widget _buildBracketProtectionSection(ThemeData theme) {
    final entry = double.tryParse(priceCtl.text) ??
        widget.instrument?.quoteObj?.lastTradePrice ??
        0.0;
    final tp = double.tryParse(_takeProfitCtl.text) ?? 0.0;
    final sl = double.tryParse(_stopLossCtl.text) ?? 0.0;
    final isBuy = positionType == 'Buy';
    final reward = isBuy ? (tp - entry) : (entry - tp);
    final risk = isBuy ? (entry - sl) : (sl - entry);
    final rrLabel = (entry > 0 && risk > 0 && reward > 0)
        ? '${(reward / risk).toStringAsFixed(2)} : 1'
        : '—';

    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              key: const ValueKey('enableBracketOrder'),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Bracket Exit Protection (OTOCO)',
                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
              ),
              subtitle: const Text(
                'Attach Take-Profit Limit & Stop-Loss exit legs',
                style: TextStyle(fontSize: 12),
              ),
              value: _enableBracketOrder,
              onChanged: (v) => setState(() => _enableBracketOrder = v),
            ),
            if (_enableBracketOrder) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('bracketTakeProfit'),
                      controller: _takeProfitCtl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Take-Profit Limit',
                        prefixText: '\$',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('bracketStopLoss'),
                      controller: _stopLossCtl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Stop-Loss',
                        prefixText: '\$',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Semantics(
                label: 'Estimated Risk to Reward ratio $rrLabel',
                child: Text(
                  'Risk : Reward = $rrLabel',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTaxLotSection(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      elevation: 0,
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.pie_chart_outline,
                    size: 20, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  "Tax Lot Matching",
                  style: theme.textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                if (_loadingTaxLots)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else if (_taxLots.isNotEmpty)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      "${_taxLots.length} Lots Available",
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<TaxLotStrategy>(
              initialValue: _selectedTaxLotStrategy,
              decoration: const InputDecoration(
                labelText: "Lot Strategy",
                border: OutlineInputBorder(),
                filled: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              ),
              items: TaxLotStrategy.values.map((strategy) {
                return DropdownMenuItem<TaxLotStrategy>(
                  value: strategy,
                  child: Text(
                    strategy.displayName,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }).toList(),
              onChanged: (TaxLotStrategy? newStrategy) {
                if (newStrategy != null) {
                  setState(() {
                    _selectedTaxLotStrategy = newStrategy;
                    _recalculateTaxLotAllocation();
                  });
                }
              },
            ),
            const SizedBox(height: 6),
            Text(
              _selectedTaxLotStrategy.description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (_selectedTaxLotStrategy == TaxLotStrategy.specified) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.tune, size: 18),
                label: Text(
                  _manualTaxLotAllocations.isEmpty
                      ? "Select Lots to Sell"
                      : "Edit Selected Lots (${_manualTaxLotAllocations.length} lots)",
                ),
                onPressed: _openTaxLotSelectionSheet,
              ),
            ],
            if (_currentTaxLotAllocation != null) ...[
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text("Est. Cost Basis", style: theme.textTheme.bodySmall),
                  Text(
                    formatCurrency
                        .format(_currentTaxLotAllocation!.totalCostBasis),
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text("Est. Realized P&L", style: theme.textTheme.bodySmall),
                  Text(
                    _currentTaxLotAllocation!.realizedGainLoss.abs() < 0.005
                        ? formatCurrency.format(0)
                        : "${_currentTaxLotAllocation!.realizedGainLoss > 0 ? '+' : ''}${formatCurrency.format(_currentTaxLotAllocation!.realizedGainLoss)}",
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: _currentTaxLotAllocation!.realizedGainLoss.abs() <
                              0.005
                          ? theme.colorScheme.onSurfaceVariant
                          : (_currentTaxLotAllocation!.realizedGainLoss > 0
                              ? Colors.green
                              : Colors.red),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text("Gain Breakdown", style: theme.textTheme.bodySmall),
                  Text(
                    "ST: ${formatCurrency.format(_currentTaxLotAllocation!.shortTermGainLoss)} | LT: ${formatCurrency.format(_currentTaxLotAllocation!.longTermGainLoss)}",
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (_currentTaxLotAllocation!.taxSavingsVsFifo.abs() > 0.01) ...[
                const SizedBox(height: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: _currentTaxLotAllocation!.taxSavingsVsFifo > 0
                        ? Colors.green.withValues(alpha: 0.15)
                        : Colors.orange.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _currentTaxLotAllocation!.taxSavingsVsFifo > 0
                          ? Colors.green
                          : Colors.orange,
                      width: 0.8,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _currentTaxLotAllocation!.taxSavingsVsFifo > 0
                            ? Icons.trending_up
                            : Icons.info_outline,
                        size: 16,
                        color: _currentTaxLotAllocation!.taxSavingsVsFifo > 0
                            ? Colors.green
                            : Colors.orange,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _currentTaxLotAllocation!.taxSavingsVsFifo > 0
                              ? "Est. Tax Savings vs FIFO: ${formatCurrency.format(_currentTaxLotAllocation!.taxSavingsVsFifo)}"
                              : "Tax Impact vs FIFO: -${formatCurrency.format(_currentTaxLotAllocation!.taxSavingsVsFifo.abs())}",
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.bold,
                            color:
                                _currentTaxLotAllocation!.taxSavingsVsFifo > 0
                                    ? Colors.green
                                    : Colors.orange,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ] else if (!_loadingTaxLots && _taxLots.isEmpty) ...[
              const SizedBox(height: 8),
              Text(
                "No tax lots available for this position. Broker default (FIFO) will be used.",
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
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
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          if (_instrumentWarnings != null &&
              _instrumentWarnings!.hasWarnings) ...[
            const SizedBox(height: 12),
            InstrumentTradeWarningsBanner(
              warnings: _instrumentWarnings!,
              onTapDetails: _showInstrumentBuyingPowerSheet,
            ),
          ],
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
                      _suggestedEquityLimitLabel(spreadAssessment),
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
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: Colors.orange),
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
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: Colors.green),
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
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  Text(
                    "$positionType ${quantityCtl.text} shares",
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.instrument!.symbol,
                    style: theme.textTheme.titleMedium
                        ?.copyWith(color: theme.colorScheme.secondary),
                  ),
                  const SizedBox(height: 24),
                  _buildPreviewRow("Order Type", orderType),
                  if (orderType == 'Limit' || orderType == 'Stop Limit')
                    _buildPreviewRow("Limit Price",
                        formatCurrency.format(double.parse(priceCtl.text))),
                  if (orderType == 'Stop' || orderType == 'Stop Limit')
                    _buildPreviewRow("Stop Price",
                        formatCurrency.format(double.parse(stopPriceCtl.text))),
                  if (orderType == 'Trailing Stop') ...[
                    _buildPreviewRow("Trail Type", trailingType),
                    _buildPreviewRow(
                        trailingType == 'Percentage'
                            ? "Trail Percent"
                            : "Trail Amount",
                        trailingType == 'Percentage'
                            ? "${trailingAmountCtl.text}%"
                            : formatCurrency
                                .format(double.parse(trailingAmountCtl.text))),
                  ],
                  _buildPreviewRow("Time in Force", timeInForce.toUpperCase()),
                  if (positionType == 'Sell') ...[
                    _buildPreviewRow(
                        "Lot Strategy", _selectedTaxLotStrategy.displayName),
                    if (_currentTaxLotAllocation != null) ...[
                      _buildPreviewRow(
                        "Est. Cost Basis",
                        formatCurrency
                            .format(_currentTaxLotAllocation!.totalCostBasis),
                      ),
                      _buildPreviewRow(
                        "Est. Realized P&L",
                        _currentTaxLotAllocation!.realizedGainLoss.abs() < 0.005
                            ? formatCurrency.format(0)
                            : "${_currentTaxLotAllocation!.realizedGainLoss > 0 ? '+' : ''}${formatCurrency.format(_currentTaxLotAllocation!.realizedGainLoss)}",
                      ),
                      if (_currentTaxLotAllocation!.taxSavingsVsFifo.abs() >
                          0.01)
                        _buildPreviewRow(
                          "Tax Savings vs FIFO",
                          "${_currentTaxLotAllocation!.taxSavingsVsFifo > 0 ? '+' : ''}${formatCurrency.format(_currentTaxLotAllocation!.taxSavingsVsFifo)}",
                          isBold: true,
                        ),
                    ],
                  ],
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
                            Text("Paper Buying Power",
                                style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant)),
                            Text(formatCurrency.format(paperStore.cashBalance),
                                style: theme.textTheme.bodyMedium),
                          ],
                        );
                      },
                    )
                  else if (_instrumentBuyingPower != null)
                    InstrumentBuyingPowerSummaryTile(
                      buyingPower: _instrumentBuyingPower!,
                      showShort: positionType == "Sell" &&
                          widget.stockPosition == null,
                      onTap: _showInstrumentBuyingPowerSheet,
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
                            Text("Buying Power",
                                style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant)),
                            Text(formatCurrency.format(buyingPower),
                                style: theme.textTheme.bodyMedium),
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),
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
                          "Live order blocked by wide bid-ask spread guardrail. Edit your order or wait for tighter liquidity.",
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
                      key: const ValueKey('recheck-equity-quote-btn'),
                      onPressed: _recheckEquityQuote,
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
          Text(label,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          Text(value,
              style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                  color: theme.colorScheme.onSurface)),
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
      var agenticProvider =
          Provider.of<AgenticTradingProvider>(context, listen: false);

      SchwabOrderPreview? schwabPreview;
      if (widget.brokerageUser.source == BrokerageSource.schwab &&
          widget.service is SchwabService &&
          widget.instrument != null &&
          accountStore.items.isNotEmpty) {
        final schwabService = widget.service as SchwabService;
        final previewQty = int.tryParse(quantityCtl.text) ?? 1;
        final limitPrice = (orderType == 'Limit' || orderType == 'Stop Limit')
            ? double.tryParse(priceCtl.text)
            : null;
        final stopPrice = (orderType == 'Stop' || orderType == 'Stop Limit')
            ? double.tryParse(stopPriceCtl.text)
            : null;
        try {
          schwabPreview = await schwabService.previewEquityOrder(
            widget.brokerageUser,
            accountStore.items[0],
            widget.instrument!.symbol,
            positionType == 'Buy' ? 'buy' : 'sell',
            limitPrice,
            previewQty,
            type: orderType.toLowerCase().replaceAll(' ', '_'),
            stopPrice: stopPrice,
            timeInForce: timeInForce,
          );
        } catch (e) {
          debugPrint('Schwab order preview error: $e');
        }
      }

      final portfolioState = <String, dynamic>{};
      if (accountStore.items.isNotEmpty) {
        portfolioState['buyingPower'] = accountStore.items[0].buyingPower ??
            accountStore.items[0].portfolioCash;
        portfolioState['cashAvailable'] = accountStore.items[0].portfolioCash;
        if (widget.stockPosition != null) {
          portfolioState[widget.instrument!.symbol] = {
            'quantity': widget.stockPosition!.quantity,
            'price': widget.stockPosition!.averageBuyPrice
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
        price = widget.instrument?.quoteObj?.lastTradePrice ?? 0;
      }

      final proposal = {
        'symbol': widget.instrument?.symbol,
        'quantity': qty,
        'price': price,
        'action': positionType?.toUpperCase() ?? 'BUY',
        'orderType': orderType,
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('RiskGuard check failed: $e')),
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

  Future<void> _calculateDynamicSize() async {
    if (_calculatingDynamicSize) return;
    setState(() {
      _calculatingDynamicSize = true;
    });

    try {
      var accountStore = Provider.of<AccountStore>(context, listen: false);
      var agenticProvider =
          Provider.of<AgenticTradingProvider>(context, listen: false);
      final portfolioState = <String, dynamic>{};
      if (accountStore.items.isNotEmpty) {
        final buyingPower = accountStore.items[0].buyingPower ?? 0.0;
        final cash = accountStore.items[0].portfolioCash ?? buyingPower;
        portfolioState['cash'] = cash;
        portfolioState['buyingPower'] = buyingPower;
        portfolioState['cashAvailable'] =
            accountStore.items[0].portfolioCash ?? 0.0;
        if (widget.stockPosition != null && widget.instrument?.symbol != null) {
          portfolioState[widget.instrument!.symbol] = {
            'quantity': widget.stockPosition!.quantity,
            'price': widget.stockPosition!.averageBuyPrice
          };
        }
      }

      final result = await FirebaseFunctions.instance
          .httpsCallable('calculatePositionSize')
          .call({
        'symbol': widget.instrument?.symbol,
        'portfolioState': portfolioState,
        'config': agenticProvider.config.toRiskGuardConfig(),
      });

      final data = result.data;
      if (data['status'] == 'success') {
        final qty = data['quantity'];
        final details = data['details'];

        if (qty < 0) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                "Trade Disallowed: Calculated size is negative ($qty). ${details['reason'] ?? ''}"),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red,
          ));
        } else {
          setState(() {
            quantityCtl.text = qty.toString();
          });

          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                "Dynamic Size: $qty (ATR: ${details['atr'].toStringAsFixed(2)})"),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.green,
          ));
        }
      } else {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text("Error: ${data['message']}"),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red,
        ));
      }
    } catch (e) {
      debugPrint('Dynamic size calculation failed: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text("Error: $e"),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red,
        ));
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
              .submitStockOrder(
        instrument: widget.instrument!,
        quantity: double.parse(quantityCtl.text),
        side: (positionType ?? "Buy").toLowerCase(),
        orderType: orderType.toLowerCase().replaceAll(' ', '_'),
        limitPrice: double.tryParse(priceCtl.text),
        stopPrice: double.tryParse(stopPriceCtl.text),
        marketPrice: widget.instrument?.quoteObj?.lastTradePrice,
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

  Future<void> _recheckEquityQuote() async {
    final symbol = widget.instrument?.symbol;
    if (symbol == null || symbol.isEmpty) return;
    try {
      final fresh = await widget.service.refreshQuote(
        widget.brokerageUser,
        QuoteStore(),
        symbol,
      );
      if (!mounted) return;
      setState(() {
        _liveBidPrice = fresh.bidPrice;
        _liveAskPrice = fresh.askPrice;
      });
    } catch (e) {
      debugPrint('Failed to recheck equity quote: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to refresh live quote. Order remains blocked.'),
        ),
      );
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
    double? freshBid;
    double? freshAsk;
    final symbol = widget.instrument?.symbol;
    if (symbol != null && symbol.isNotEmpty) {
      try {
        final fresh = await widget.service.refreshQuote(
          widget.brokerageUser,
          QuoteStore(),
          symbol,
        );
        freshBid = fresh.bidPrice;
        freshAsk = fresh.askPrice;
      } catch (e) {
        debugPrint('Failed to refresh equity quote before order: $e');
      }
      if (!mounted) return;
    }
    final spreadAssessment = _evaluateSpreadLiquidity(
      overrideBid: freshBid,
      overrideAsk: freshAsk,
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
                  'Live order blocked by wide bid-ask spread guardrail.',
            ),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
      return;
    }

    var accountStore = Provider.of<AccountStore>(context, listen: false);

    if (_riskGuardWarning != null) {
      await widget.analytics.logEvent(
        name: 'risk_guard_override',
        parameters: {
          'symbol': widget.instrument!.symbol,
          'reason': _riskGuardWarning!,
          'order_type': orderType,
        },
      );
    }

    try {
      String type = 'market';
      String trigger = 'immediate';
      double? price;
      double? stopPrice;
      Map<String, dynamic>? trailingPeg;

      if (orderType == 'Limit') {
        type = 'limit';
        price = double.parse(priceCtl.text);
      } else if (orderType == 'Stop') {
        type = 'market';
        trigger = 'stop';
        stopPrice = double.parse(stopPriceCtl.text);
        price = null;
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
          'value': double.parse(trailingAmountCtl.text)
        };
        price = null;
      } else {
        // Market
        price = null;
      }

      if (_enableBracketOrder &&
          (orderType == 'Market' || orderType == 'Limit')) {
        final tp = double.tryParse(_takeProfitCtl.text);
        final sl = double.tryParse(_stopLossCtl.text);
        if (tp == null || tp <= 0 || sl == null || sl <= 0) {
          throw ArgumentError(
            'Enter valid Take-Profit and Stop-Loss prices for bracket order.',
          );
        }
        await widget.service.placeBracketOrder(
          widget.brokerageUser,
          accountStore.items[0],
          widget.instrument!,
          widget.instrument!.symbol,
          positionType == "Buy" ? "buy" : "sell",
          price,
          int.parse(quantityCtl.text),
          takeProfitPrice: tp,
          stopLossPrice: sl,
          entryType: type,
          timeInForce: timeInForce,
        );
        if (!mounted) return;
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("Bracket order (OTOCO) placed successfully!"),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.green,
        ));
        return;
      }

      var orderJson = await widget.service.placeInstrumentOrder(
        widget.brokerageUser,
        accountStore.items[0],
        widget.instrument!,
        widget.instrument!.symbol,
        positionType == "Buy" ? "buy" : "sell",
        price,
        int.parse(quantityCtl.text),
        type: type,
        trigger: trigger,
        stopPrice: stopPrice,
        timeInForce: timeInForce,
        trailingPeg: trailingPeg,
        taxLotSelectionType:
            positionType == "Sell" ? _selectedTaxLotStrategy.toApiKey() : null,
        taxLots: positionType == "Sell"
            ? _currentTaxLotAllocation?.toOrderPayloadLots()
            : null,
      );

      debugPrint(orderJson.body);

      if (!mounted) return;

      if (orderJson.statusCode != 200 && orderJson.statusCode != 201) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text("Error: ${jsonEncode(orderJson.body)}"),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red,
        ));
      } else {
        var newOrder = InstrumentOrder.fromJson(jsonDecode(orderJson.body));

        if (newOrder.state == "confirmed" ||
            newOrder.state == "queued" ||
            newOrder.state == "unconfirmed") {
          Navigator.pop(context);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("Order placed successfully!"),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.green,
          ));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text("Order state: ${newOrder.state}"),
            behavior: SnackBarBehavior.floating,
          ));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text("Error: $e"),
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.red,
        ));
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
                            '${template.positionType} ${template.orderType} ${template.quantity != null ? "${template.quantity} shares" : ""}'),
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
              'A template named "$name" already exists. Do you want to overwrite it?'),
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
      symbol: widget.instrument?.symbol,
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
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Template saved')));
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
