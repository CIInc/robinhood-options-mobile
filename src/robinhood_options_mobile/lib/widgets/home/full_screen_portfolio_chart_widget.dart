import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/enums.dart';
import 'package:robinhood_options_mobile/model/brokerage_user.dart';
import 'package:robinhood_options_mobile/model/user.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/ibrokerage_service.dart';
import 'package:robinhood_options_mobile/widgets/home/portfolio_chart_widget.dart';

class FullScreenPortfolioChartWidget extends StatefulWidget {
  final BrokerageUser brokerageUser;
  final IBrokerageService? service;
  final ChartDateSpan chartDateSpanFilter;
  final Bounds chartBoundsFilter;
  final Function(ChartDateSpan, Bounds) onFilterChanged;
  final FirebaseAnalytics? analytics;
  final FirebaseAnalyticsObserver? observer;
  final GenerativeService? generativeService;
  final User? user;
  final DocumentReference<User>? userDocRef;

  const FullScreenPortfolioChartWidget({
    super.key,
    required this.brokerageUser,
    this.service,
    required this.chartDateSpanFilter,
    required this.chartBoundsFilter,
    required this.onFilterChanged,
    this.analytics,
    this.observer,
    this.generativeService,
    this.user,
    this.userDocRef,
  });

  @override
  State<FullScreenPortfolioChartWidget> createState() =>
      _FullScreenPortfolioChartWidgetState();
}

class _FullScreenPortfolioChartWidgetState
    extends State<FullScreenPortfolioChartWidget> {
  late ChartDateSpan _chartDateSpanFilter;
  late Bounds _chartBoundsFilter;

  @override
  void initState() {
    super.initState();
    _chartDateSpanFilter = widget.chartDateSpanFilter;
    _chartBoundsFilter = widget.chartBoundsFilter;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Portfolio Chart'),
      ),
      body: PortfolioChartWidget(
        brokerageUser: widget.brokerageUser,
        service: widget.service,
        chartDateSpanFilter: _chartDateSpanFilter,
        chartBoundsFilter: _chartBoundsFilter,
        onFilterChanged: (span, bounds) {
          setState(() {
            _chartDateSpanFilter = span;
            _chartBoundsFilter = bounds;
          });
          widget.onFilterChanged(span, bounds);
        },
        isFullScreen: true,
        analytics: widget.analytics,
        observer: widget.observer,
        generativeService: widget.generativeService,
        user: widget.user,
        userDocRef: widget.userDocRef,
      ),
    );
  }
}
