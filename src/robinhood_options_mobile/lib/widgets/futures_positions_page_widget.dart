import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/main.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/live_activity_models.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/firestore_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/services/live_activity_service.dart';
import 'package:robinhood_options_mobile/services/feature_access_service.dart';
import 'package:robinhood_options_mobile/widgets/futures_trading_settings_widget.dart';
import 'package:robinhood_options_mobile/widgets/auto_trade_status_badge_widget.dart';
import 'package:robinhood_options_mobile/widgets/disclaimer_widget.dart';
import 'package:robinhood_options_mobile/widgets/futures_positions_widget.dart';
import 'package:robinhood_options_mobile/widgets/more_menu_widget.dart';
import 'package:robinhood_options_mobile/widgets/sliverappbar_widget.dart';

class FuturesPositionsPageWidget extends StatefulWidget {
  const FuturesPositionsPageWidget(
    this.brokerageUser,
    this.service,
    this.futuresPositions, {
    super.key,
    required this.analytics,
    required this.observer,
    required this.generativeService,
    required this.user,
    required this.userDocRef,
    this.disableNavigation = false,
  });

  final FirebaseAnalytics analytics;
  final FirebaseAnalyticsObserver observer;
  final BrokerageUser brokerageUser;
  final IBrokerageService service;
  final GenerativeService generativeService;

  /// Carried through from the summary card so aggregate mode still reaches this
  /// page to read the list, while the trade-bearing rows on it stay disabled.
  final bool disableNavigation;
  final List<dynamic> futuresPositions;
  final User? user;
  final DocumentReference<User>? userDocRef;

  @override
  State<FuturesPositionsPageWidget> createState() =>
      _FuturesPositionsPageWidgetState();
}

class _FuturesPositionsPageWidgetState
    extends State<FuturesPositionsPageWidget> {
  final FirestoreService _firestoreService = FirestoreService();
  List<dynamic>? _positions;
  List<dynamic> get _effectivePositions =>
      _positions ?? widget.futuresPositions;

  @override
  void initState() {
    super.initState();
    _positions = List<dynamic>.from(widget.futuresPositions);
  }

  @override
  void didUpdateWidget(covariant FuturesPositionsPageWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.futuresPositions != widget.futuresPositions) {
      _positions = List<dynamic>.from(widget.futuresPositions);
    }
  }

  Future<void> _pullRefresh() async {
    final refreshed = <dynamic>[];
    for (final raw in _effectivePositions) {
      if (raw is Map<String, dynamic> &&
          (raw['contractId']?.toString().isNotEmpty ?? false)) {
        try {
          final quote = await widget.service.getFuturesQuote(
            widget.brokerageUser,
            raw['contractId'].toString(),
          );
          if (quote != null && quote.isFinite && quote > 0) {
            final copy = Map<String, dynamic>.from(raw);
            final quantity =
                double.tryParse(copy['quantity']?.toString() ?? '0') ?? 0.0;
            final avg =
                double.tryParse(copy['avgTradePrice']?.toString() ?? '0') ??
                    0.0;
            final prevClose =
                double.tryParse(copy['previousClosePrice']?.toString() ?? '');
            final contract = copy['contract'];
            final multiplier = contract is Map
                ? double.tryParse(contract['multiplier']?.toString() ?? '1') ??
                    1.0
                : 1.0;

            copy['lastTradePrice'] = quote;
            copy['notionalValue'] = quote * quantity.abs() * multiplier;
            copy['openPnlCalc'] = (quote - avg) * quantity * multiplier;
            if (prevClose != null && prevClose > 0) {
              copy['dayPnlCalc'] = (quote - prevClose) * quantity * multiplier;
            }

            final trackingId =
                OptionLiveActivitySession.futuresPositionId(copy);
            if (LiveActivityService.instance.isPositionTracked(trackingId)) {
              await LiveActivityService.instance
                  .updateFuturesPositionActivity(trackingId, copy);
            }
            refreshed.add(copy);
            continue;
          }
        } catch (_) {}
      }
      refreshed.add(raw);
    }
    if (mounted) {
      setState(() => _positions = refreshed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final avatarWidget = widget.brokerageUser.source == BrokerageSource.demo ||
            (auth.currentUser?.photoURL ?? widget.user?.photoUrl) == null
        ? const Icon(Icons.account_circle)
        : CircleAvatar(
            maxRadius: 11,
            backgroundImage: CachedNetworkImageProvider(
              (auth.currentUser?.photoURL ?? widget.user?.photoUrl)!,
            ),
          );

    return Material(
      child: RefreshIndicator(
        onRefresh: _pullRefresh,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              centerTitle: false,
              pinned: true,
              title: const Text('Futures'),
              floating: true,
              snap: true,
              actions: [
                if (widget.user != null &&
                    widget.userDocRef != null &&
                    FeatureAccessService.instance.isFeatureEnabled(
                      FeatureBundle.automatedTrading,
                      userRole: userRole,
                    ))
                  IconButton(
                    icon: const Icon(Icons.smart_toy_outlined),
                    tooltip: 'Futures Auto-Trading',
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => FuturesTradingSettingsWidget(
                            user: widget.user!,
                            userDocRef: widget.userDocRef!,
                            service: widget.service,
                          ),
                        ),
                      );
                    },
                  ),
                IconButton(
                  icon: const Icon(Icons.more_vert),
                  tooltip: 'Display settings',
                  onPressed: () async {
                    await showModalBottomSheet<void>(
                      context: context,
                      showDragHandle: true,
                      builder: (_) => MoreMenuBottomSheet(
                        widget.brokerageUser,
                        analytics: widget.analytics,
                        observer: widget.observer,
                        showFuturesSettings: true,
                        chainSymbols: null,
                        positionSymbols: null,
                        cryptoSymbols: null,
                        optionSymbolFilters: null,
                        stockSymbolFilters: null,
                        cryptoFilters: null,
                        onSettingsChanged: (_) {
                          if (mounted) setState(() {});
                        },
                      ),
                    );
                  },
                ),
                if (auth.currentUser != null)
                  AutoTradeStatusBadgeWidget(
                    user: widget.user,
                    userDocRef: widget.userDocRef,
                    service: widget.service,
                    userAvatar: avatarWidget,
                    onProfileTap: () {
                      showProfile(
                        context,
                        auth,
                        _firestoreService,
                        widget.analytics,
                        widget.observer,
                        widget.brokerageUser,
                        widget.service,
                      );
                    },
                  )
                else
                  IconButton(
                    icon: const Icon(Icons.account_circle_outlined),
                    onPressed: () {
                      showProfile(
                        context,
                        auth,
                        _firestoreService,
                        widget.analytics,
                        widget.observer,
                        widget.brokerageUser,
                        widget.service,
                      );
                    },
                  ),
              ],
            ),
            FuturesPositionsWidget(
              widget.brokerageUser,
              widget.service,
              _effectivePositions,
              showFullMarginRiskCard: true,
              analytics: widget.analytics,
              observer: widget.observer,
              generativeService: widget.generativeService,
              user: widget.user,
              userDocRef: widget.userDocRef,
              showList: true,
              showGroupHeader: false,
              showEmptyState: true,
              disableNavigation: widget.disableNavigation,
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 12.0)),
            const SliverToBoxAdapter(child: DisclaimerWidget()),
            const SliverToBoxAdapter(child: SizedBox(height: 25.0)),
          ],
        ),
      ),
    );
  }
}
