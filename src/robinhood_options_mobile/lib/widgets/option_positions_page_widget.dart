import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/main.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/option_aggregate_position.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/firestore_service.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/widgets/auto_trade_status_badge_widget.dart';
import 'package:robinhood_options_mobile/widgets/option_positions_widget.dart';
import 'package:robinhood_options_mobile/widgets/more_menu_widget.dart';
import 'package:robinhood_options_mobile/widgets/sliverappbar_widget.dart';

class OptionPositionsPageWidget extends StatefulWidget {
  const OptionPositionsPageWidget(
    this.brokerageUser,
    this.service,
    //this.account,
    this.filteredPositions, {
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
  //final Account account;
  final List<OptionAggregatePosition> filteredPositions;
  final User? user;
  final DocumentReference<User>? userDocRef;

  @override
  State<OptionPositionsPageWidget> createState() =>
      _OptionPositionsPageWidgetState();
}

class _OptionPositionsPageWidgetState extends State<OptionPositionsPageWidget> {
  final FirestoreService _firestoreService = FirestoreService();

  @override
  Widget build(BuildContext context) {
    return Material(
        child: CustomScrollView(slivers: [
      SliverAppBar(
        centerTitle: false,
        // title: Text("Options"),
        // floating: true,
        // snap: true,
        // pinned: false,
        pinned: true,
        actions: [
          IconButton(
              icon: const Icon(Icons.more_vert),
              onPressed: () async {
                await showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    //isScrollControlled: true,
                    //useRootNavigator: true,
                    //constraints: const BoxConstraints(maxHeight: 200),
                    builder: (_) => MoreMenuBottomSheet(widget.brokerageUser,
                            analytics: widget.analytics,
                            observer: widget.observer,
                            showOptionsSettings: true,
                            chainSymbols: null,
                            positionSymbols: null,
                            cryptoSymbols: null,
                            optionSymbolFilters: null,
                            stockSymbolFilters: null,
                            cryptoFilters: null, onSettingsChanged: (value) {
                          // debugPrint(
                          // "Settings changed ${jsonEncode(value)}");
                          debugPrint(
                              "showPositionDetails: ${widget.brokerageUser.showPositionDetails.toString()}");
                          debugPrint(
                              "displayValue: ${widget.brokerageUser.displayValue.toString()}");
                          setState(() {});
                        }));
                // Navigator.pop(context);
              }),
          if (auth.currentUser != null)
            AutoTradeStatusBadgeWidget(
              user: widget.user,
              userDocRef: widget.userDocRef,
              service: widget.service,
              userAvatar: widget.brokerageUser.source == BrokerageSource.demo ||
                      (auth.currentUser!.photoURL ?? widget.user?.photoUrl) ==
                          null
                  ? const Icon(Icons.account_circle)
                  : CircleAvatar(
                      maxRadius: 11,
                      backgroundImage: CachedNetworkImageProvider(
                          (auth.currentUser!.photoURL ??
                              widget.user?.photoUrl)!)),
              onProfileTap: () {
                showProfile(context, auth, _firestoreService, widget.analytics,
                    widget.observer, widget.brokerageUser, widget.service);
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
                      widget.service);
                }),
        ],
      ),
      OptionPositionsWidget(
        widget.brokerageUser,
        widget.service,
        widget.filteredPositions,
        analytics: widget.analytics,
        observer: widget.observer,
        generativeService: widget.generativeService,
        user: widget.user,
        userDocRef: widget.userDocRef,
        disableNavigation: widget.disableNavigation,
      )
    ]));
  }
}
