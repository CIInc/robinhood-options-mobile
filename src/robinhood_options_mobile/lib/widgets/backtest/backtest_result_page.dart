part of '../backtesting_widget.dart';

class BacktestFilter {
  final String indicatorKey;
  final String signal; // 'BUY', 'SELL'

  BacktestFilter({required this.indicatorKey, required this.signal});
}

class BacktestResultPage extends StatefulWidget {
  final BacktestResult result;
  final User? user;
  final DocumentReference<User>? userDocRef;
  final BrokerageUser? brokerageUser;
  final IBrokerageService? service;
  final Function(TradeStrategyConfig)? onApplyConfig;

  const BacktestResultPage({
    super.key,
    required this.result,
    this.user,
    this.userDocRef,
    this.brokerageUser,
    this.service,
    this.onApplyConfig,
  });

  @override
  State<BacktestResultPage> createState() => _BacktestResultPageState();
}

class _BacktestResultPageState extends State<BacktestResultPage> {
  int? _selectedIndex;
  final ScrollController _listScrollController = ScrollController();
  String _tradeFilter = 'All'; // All, BUY, SELL
  String _chartType = 'Equity'; // Equity, Drawdown
  String? _templateName;
  final List<BacktestFilter> _advancedFilters = [];

  Map<String, dynamic>? _getIndicatorResult(
      Map<String, dynamic> signalData, String key) {
    // Check nested under 'indicators' (standard)
    if (signalData['indicators'] is Map) {
      final indicators = signalData['indicators'] as Map;
      if (indicators.containsKey(key)) {
        return indicators[key] != null
            ? Map<String, dynamic>.from(indicators[key] as Map)
            : null;
      }
    }
    // Check nested under 'customIndicators'
    if (signalData['customIndicators'] is Map) {
      final custom = signalData['customIndicators'] as Map;
      if (custom.containsKey(key)) {
        return custom[key] != null
            ? Map<String, dynamic>.from(custom[key] as Map)
            : null;
      }
    }
    // Fallback: Check top level (legacy or direct)
    if (signalData.containsKey(key)) {
      return signalData[key] is Map
          ? Map<String, dynamic>.from(signalData[key] as Map)
          : null;
    }
    return null;
  }

  String _getSymbolDisplay(List<String> symbols) {
    if (symbols.isEmpty) return "Multi-Symbol";
    if (symbols.length == 1) return symbols.first;
    if (symbols.length <= 3) return symbols.join(', ');
    return "${symbols.first} +${symbols.length - 1}";
  }

  @override
  void initState() {
    super.initState();
    _templateName = widget.result.templateName;
  }

  @override
  void dispose() {
    _listScrollController.dispose();
    super.dispose();
  }

  void _onChartSelectionChanged(charts.SelectionModel<DateTime>? model) {
    if (model != null && model.hasDatumSelection) {
      final datum = model.selectedDatum.first.datum;
      if (datum is! EquityPoint) return;
      final selectedDatum = datum;

      // Find index by comparing timestamps directly from equityCurve
      final index = widget.result.equityCurve.indexWhere((point) {
        final pointTimestamp = DateTime.parse(point['timestamp'] as String);
        return pointTimestamp == selectedDatum.timestamp;
      });

      if (index != -1 && index != _selectedIndex) {
        setState(() {
          _selectedIndex = index;
        });
        // Delay scroll slightly to ensure list is rendered
        Future.delayed(const Duration(milliseconds: 50), () {
          _scrollToIndex(index);
        });
      }
    } else {
      if (_selectedIndex != null) {
        setState(() {
          _selectedIndex = null;
        });
      }
    }
  }

  List<charts.ChartBehavior<DateTime>> _buildChartBehaviors(
      List<EquityPoint> chartData) {
    final behaviors = <charts.ChartBehavior<DateTime>>[
      charts.SelectNearest(),
      charts.LinePointHighlighter(
        // symbolRenderer: TextSymbolRenderer(() => ''),
        showHorizontalFollowLine:
            charts.LinePointHighlighterFollowLineType.none,
        showVerticalFollowLine: charts.LinePointHighlighterFollowLineType.none,
      ),
    ];

    if (chartData.isNotEmpty) {
      final initialSelectionConfig = _selectedIndex != null
          ? [
              charts.SeriesDatumConfig<DateTime>(
                _chartType, // Use dynamic ID based on chart type
                chartData[_selectedIndex!].timestamp,
              ),
            ]
          : [
              charts.SeriesDatumConfig<DateTime>(
                _chartType,
                chartData.last.timestamp,
              ),
            ];

      behaviors.add(
        charts.InitialSelection(
          selectedDataConfig: initialSelectionConfig,
          shouldPreserveSelectionOnDraw: true,
        ),
      );
    }

    return behaviors;
  }

  /// Map trades to chart markers aligned to the nearest equity point.
  List<_TradeMarker> _buildTradeMarkers(List<EquityPoint> chartData) {
    if (chartData.isEmpty || _chartType == 'Drawdown') {
      return []; // Hide trades on Drawdown chart
    }

    double equityAt(DateTime ts) {
      // Find the last equity point at or before the trade timestamp
      EquityPoint? candidate;
      for (final point in chartData) {
        if (point.timestamp.isAfter(ts)) break;
        candidate = point;
      }
      return (candidate ?? chartData.first).equity;
    }

    return widget.result.trades
        .map(
          (trade) => _TradeMarker(
            timestamp: trade.timestamp,
            equity: equityAt(trade.timestamp),
            color: trade.action == 'BUY'
                ? charts.ColorUtil.fromDartColor(Colors.blue)
                : charts.ColorUtil.fromDartColor(Colors.orange),
          ),
        )
        .toList();
  }

  void _scrollToIndex(int index) {
    if (_listScrollController.hasClients) {
      final itemHeight = 52.0; // Card height with margin
      final viewportHeight = _listScrollController.position.viewportDimension;
      final targetPosition =
          (index * itemHeight) - (viewportHeight / 2) + (itemHeight / 2);
      final maxScroll = _listScrollController.position.maxScrollExtent;
      final clampedPosition = targetPosition.clamp(0.0, maxScroll);

      _listScrollController.animateTo(
        clampedPosition,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _showSaveTemplateDialog(BuildContext context) {
    // Generate default name and description
    final dateFormat = DateFormat('MMM dd, yyyy');
    final symbolDisplay = _getSymbolDisplay(widget.result.config.symbolFilter);
    final defaultName = widget.result.templateName ??
        '$symbolDisplay ${widget.result.config.interval} Strategy';
    final defaultDescription =
        '$symbolDisplay backtest from ${widget.result.config.startDate != null ? dateFormat.format(widget.result.config.startDate!) : 'N/A'} to ${widget.result.config.endDate != null ? dateFormat.format(widget.result.config.endDate!) : 'N/A'} '
        '(${widget.result.totalTrades} ${widget.result.totalTrades == 1 ? 'trade' : 'trades'}, ${(widget.result.winRate * 100).toStringAsFixed(1)}% win rate)';

    final nameController = TextEditingController(text: defaultName);
    final descriptionController =
        TextEditingController(text: defaultDescription);

    final canUpdate = widget.result.templateId != null &&
        !widget.result.templateId!.startsWith('default_');

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Save as Template'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canUpdate) ...[
              Text(
                'Originally from: ${widget.result.templateName}',
                style: TextStyle(
                    fontSize: 12, color: Theme.of(context).colorScheme.primary),
              ),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: nameController,
              decoration: const InputDecoration(
                labelText: 'Template Name',
                border: OutlineInputBorder(),
              ),
              autofocus: true,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: descriptionController,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                border: OutlineInputBorder(),
              ),
              maxLines: 3,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          if (canUpdate)
            TextButton(
              onPressed: () async {
                if (nameController.text.trim().isEmpty) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Please enter a template name')),
                  );
                  return;
                }

                final provider =
                    Provider.of<BacktestingProvider>(context, listen: false);
                try {
                  // Update existing template
                  final template = TradeStrategyTemplate(
                    id: widget.result.templateId!,
                    name: nameController.text.trim(),
                    description: descriptionController.text.trim(),
                    config: widget.result.config,
                    createdAt: DateTime.now(), // Updated at
                    lastUsedAt: DateTime.now(),
                  );
                  await provider.saveTemplate(template);

                  if (context.mounted) {
                    setState(() {
                      _templateName = template.name;
                    });
                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                          content: Text('Template updated successfully')),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Error updating template: $e')),
                    );
                  }
                }
              },
              child: const Text('Update Existing'),
            ),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.trim().isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter a template name')),
                );
                return;
              }

              final provider =
                  Provider.of<BacktestingProvider>(context, listen: false);
              try {
                await provider.saveConfigAsTemplate(
                  name: nameController.text.trim(),
                  description: descriptionController.text.trim(),
                  config: widget.result.config,
                );
                if (context.mounted) {
                  setState(() {
                    _templateName = nameController.text.trim();
                  });
                  Navigator.pop(dialogContext);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Template saved successfully')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error saving template: $e')),
                  );
                }
              }
            },
            child: const Text('Save as New'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteResult(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Backtest'),
        content: const Text(
            'Are you sure you want to delete this backtest from history? This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.red,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final provider = Provider.of<BacktestingProvider>(context, listen: false);
      // Find index of this result in history
      final index = provider.backtestHistory.indexWhere((r) {
        if (widget.result.id != null && r.id != null) {
          return r.id == widget.result.id;
        }
        return (r.config.symbolFilter.join(',') ==
                widget.result.config.symbolFilter.join(',')) &&
            r.config.startDate == widget.result.config.startDate &&
            r.config.endDate == widget.result.config.endDate &&
            r.totalTrades == widget.result.totalTrades;
      });

      if (index != -1) {
        final navigator = Navigator.of(context);
        final messenger = ScaffoldMessenger.of(context);
        navigator.pop();
        messenger.showSnackBar(
          const SnackBar(content: Text('Backtest deleted from history')),
        );
        provider.deleteBacktestFromHistory(index);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isProfit = widget.result.totalReturn >= 0;

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_templateName ?? 'Backtest Results',
                  overflow: TextOverflow.fade,
                  maxLines: 1,
                  softWrap: false,
                  style: const TextStyle(fontSize: 16)),
              Text(
                '${_getSymbolDisplay(widget.result.config.symbolFilter)} · ${widget.result.config.startDate != null ? DateFormat('MMM dd, yyyy').format(widget.result.config.startDate!) : 'N/A'} - ${widget.result.config.endDate != null ? DateFormat('MMM dd, yyyy').format(widget.result.config.endDate!) : 'N/A'}',
                style: const TextStyle(
                    fontSize: 12, fontWeight: FontWeight.normal),
              ),
            ],
          ),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.pop(context),
          ),
          actions: [
            Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: (isProfit ? Colors.green : Colors.red)
                    .withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isProfit ? Icons.trending_up : Icons.trending_down,
                    color: isProfit ? Colors.green : Colors.red,
                    size: 18,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${widget.result.totalReturnPercent >= 0 ? '+' : ''}${widget.result.totalReturnPercent.toStringAsFixed(2)}%',
                    style: TextStyle(
                      color: isProfit ? Colors.green : Colors.red,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            ),
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert),
              onSelected: (value) async {
                switch (value) {
                  case 'edit':
                    _editStrategy(context);
                    break;
                  case 'save':
                    _showSaveTemplateDialog(context);
                    break;
                  case 'share':
                    await _shareResults(context);
                    break;
                  case 'export':
                    await _exportToCsv(context);
                    break;
                  case 'delete':
                    await _deleteResult(context);
                    break;
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Row(
                    children: [
                      Icon(Icons.edit,
                          size: 20,
                          color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 12),
                      const Text('Edit Strategy'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'save',
                  child: Row(
                    children: [
                      Icon(Icons.bookmark_add,
                          size: 20,
                          color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 12),
                      const Text('Save as Template'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'share',
                  child: Row(
                    children: [
                      Icon(Icons.share,
                          size: 20,
                          color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 12),
                      const Text('Share Results'),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'export',
                  child: Row(
                    children: [
                      Icon(Icons.download,
                          size: 20,
                          color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 12),
                      const Text('Export to CSV'),
                    ],
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Row(
                    children: [
                      Icon(Icons.delete_outline, size: 20, color: Colors.red),
                      SizedBox(width: 12),
                      Text('Delete Result',
                          style: TextStyle(color: Colors.red)),
                    ],
                  ),
                ),
              ],
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Overview', icon: Icon(Icons.analytics, size: 16)),
              Tab(text: 'Trades', icon: Icon(Icons.list, size: 16)),
              Tab(text: 'Equity', icon: Icon(Icons.show_chart, size: 16)),
              Tab(text: 'Details', icon: Icon(Icons.info, size: 16)),
              Tab(text: 'Optimize', icon: Icon(Icons.tune, size: 16)),
            ],
            isScrollable: true,
            tabAlignment: TabAlignment.center,
            labelPadding: EdgeInsets.symmetric(horizontal: 10),
            labelStyle: TextStyle(fontSize: 12),
          ),
        ),
        body: TabBarView(
          children: [
            _buildOverviewTab(colorScheme, isProfit),
            _buildTradesTab(),
            _buildEquityTab(),
            _buildDetailsTab(),
            BacktestOptimizationTab(
              userDocRef: widget.userDocRef,
              prefilledConfig: widget.result.config,
              onApplyConfig: widget.onApplyConfig,
            ),
          ],
        ),
      ),
    );
  }

  void _editStrategy(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => BacktestingWidget(
          user: widget.user,
          brokerageUser: widget.brokerageUser,
          service: widget.service,
          prefilledStrategyConfig: widget.result.config,
          userDocRef: widget.userDocRef,
        ),
      ),
    );
  }

  Future<void> _exportToCsv(BuildContext context) async {
    final List<List<dynamic>> rows = [];

    // Headers
    rows.add([
      'Timestamp',
      'Symbol',
      'Action',
      'Quantity',
      'Price',
      'Reason',
      'Entry Regime',
      'Total',
    ]);

    for (final trade in widget.result.trades) {
      final total = trade.price * trade.quantity;
      rows.add([
        DateFormat('yyyy-MM-dd HH:mm:ss').format(trade.timestamp),
        trade.symbol ?? widget.result.config.symbolFilter.join(','),
        trade.action,
        trade.quantity,
        trade.price,
        trade.reason,
        trade.entryRegime ?? 'N/A',
        total,
      ]);
    }

    final csvData = Csv().encode(rows);
    final bytes = utf8.encode(csvData);
    final filename = widget.result.templateName != null
        ? 'backtest_${widget.result.templateName!.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_')}.csv'
        : 'backtest_trades.csv';
    final xFile = XFile.fromData(
      Uint8List.fromList(bytes),
      mimeType: 'text/csv',
      name: filename,
    );

    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(ShareParams(
      files: [xFile],
      text: 'Backtest Trades CSV',
      sharePositionOrigin:
          box != null ? box.localToGlobal(Offset.zero) & box.size : null,
    ));
  }

  Future<void> _shareResults(BuildContext context) async {
    final dateFormat = DateFormat('MMM dd, yyyy');
    final symbolDisplay = _getSymbolDisplay(widget.result.config.symbolFilter);
    final templateDisplay = widget.result.templateName != null
        ? ' (${widget.result.templateName})'
        : '';
    final shareText = '''
📊 Backtest Results - $symbolDisplay$templateDisplay

📅 Period: ${widget.result.config.startDate != null ? dateFormat.format(widget.result.config.startDate!) : 'N/A'} - ${widget.result.config.endDate != null ? dateFormat.format(widget.result.config.endDate!) : 'N/A'}
⏱️ Interval: ${widget.result.config.interval}

💰 Performance:
• Total Return: ${NumberFormat.simpleCurrency().format(widget.result.totalReturn)} (${widget.result.totalReturnPercent >= 0 ? '+' : ''}${widget.result.totalReturnPercent.toStringAsFixed(2)}%)
• Buy & Hold: ${widget.result.buyAndHoldReturnPercent >= 0 ? '+' : ''}${widget.result.buyAndHoldReturnPercent.toStringAsFixed(2)}%
• Win Rate: ${(widget.result.winRate * 100).toStringAsFixed(1)}%
• Sharpe Ratio: ${widget.result.sharpeRatio.toStringAsFixed(2)}
• Profit Factor: ${widget.result.profitFactor.toStringAsFixed(2)}

📈 Trades:
• Total: ${widget.result.totalTrades}
• Winners: ${widget.result.winningTrades}
• Losers: ${widget.result.losingTrades}
• Avg Win: ${NumberFormat.simpleCurrency().format(widget.result.averageWin)}
• Avg Loss: ${NumberFormat.simpleCurrency().format(widget.result.averageLoss)}
• Largest Win: ${NumberFormat.simpleCurrency().format(widget.result.largestWin)}
• Largest Loss: ${NumberFormat.simpleCurrency().format(widget.result.largestLoss)}

📉 Risk:
• Max Drawdown: ${widget.result.maxDrawdownPercent.toStringAsFixed(2)}% (${NumberFormat.simpleCurrency().format(widget.result.maxDrawdown)})

⚙️ Configuration:
• Initial Capital: ${NumberFormat.simpleCurrency().format(widget.result.config.initialCapital ?? 10000.0)}
• Trade Quantity: ${widget.result.config.tradeQuantity}
• Take Profit: ${widget.result.config.takeProfitPercent}%
• Stop Loss: ${widget.result.config.stopLossPercent}%
• Trailing Stop: ${widget.result.config.trailingStopEnabled ? '${widget.result.config.trailingStopPercent}%' : 'Disabled'}

Generated by RealizeAlpha
''';

    final box = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(ShareParams(
      text: shareText,
      subject: 'Backtest Results - $symbolDisplay',
      sharePositionOrigin:
          box != null ? box.localToGlobal(Offset.zero) & box.size : null,
    ));
  }

  Map<int, Map<int, double>> _calculateMonthlyReturns() {
    final returns = <int, Map<int, double>>{};
    if (widget.result.equityCurve.isEmpty) return returns;

    // Map to store end-of-month equity. Key: Year*100 + Month
    final eomEquity = <int, double>{};

    // Iterate calculated equity points to find last equity for each month
    for (final point in widget.result.equityCurve) {
      final ts = DateTime.parse(point['timestamp'] as String);
      final key = ts.year * 100 + ts.month;
      final equity = (point['equity'] as num).toDouble();
      eomEquity[key] = equity; // Overwrite to keep the last one
    }

    double prevEquity = widget.result.config.initialCapital ?? 10000.0;
    final sortedKeys = eomEquity.keys.toList()..sort();

    for (final key in sortedKeys) {
      final currentEquity = eomEquity[key]!;
      final ret =
          prevEquity != 0 ? (currentEquity - prevEquity) / prevEquity : 0.0;

      final year = key ~/ 100;
      final month = key % 100;

      returns.putIfAbsent(year, () => {});
      returns[year]![month] = ret;

      prevEquity = currentEquity;
    }

    return returns;
  }

  double _calculateSortinoRatio(double annualReturn) {
    if (widget.result.equityCurve.isEmpty) return 0.0;

    final returns = <double>[];
    double prevEquity = widget.result.config.initialCapital ?? 10000.0;

    for (final point in widget.result.equityCurve) {
      final equity = (point['equity'] as num).toDouble();
      if (prevEquity > 0) {
        returns.add((equity - prevEquity) / prevEquity);
      }
      prevEquity = equity;
    }

    if (returns.isEmpty) return 0.0;

    // Calculate downside deviation (RMS of negative returns)
    final sumSquaredNegatives =
        returns.fold(0.0, (acc, r) => acc + (r < 0 ? r * r : 0.0));
    final meanSquaredNegatives = sumSquaredNegatives / returns.length;

    // Annualization factor based on interval
    double periodsPerYear = 252.0;
    if (widget.result.config.interval == '1h') {
      periodsPerYear = 252 * 7; // Approx
    } else if (widget.result.config.interval == '15m') {
      periodsPerYear = 252 * 26;
    }

    final downsideDev =
        dart_math.sqrt(meanSquaredNegatives) * dart_math.sqrt(periodsPerYear);

    if (downsideDev == 0) return 0.0;
    return annualReturn / downsideDev;
  }

  Widget _buildMonthlyReturnsTable(Map<int, Map<int, double>> monthlyReturns) {
    if (monthlyReturns.isEmpty) return const SizedBox.shrink();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final years = monthlyReturns.keys.toList()
      ..sort((a, b) => b.compareTo(a)); // Newest year first
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];

    final posColor = isDark ? Colors.green[300] : Colors.green[800];
    final negColor = isDark ? Colors.red[300] : Colors.red[800];
    final posColorYtd = isDark ? Colors.green[200] : Colors.green[900];
    final negColorYtd = isDark ? Colors.red[200] : Colors.red[900];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Monthly Returns',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Table(
                defaultColumnWidth: const FixedColumnWidth(40),
                columnWidths: const {0: FixedColumnWidth(50)},
                border: TableBorder.all(
                    color: Colors.grey.withValues(alpha: 0.2), width: 0.5),
                children: [
                  // Header Row
                  TableRow(
                    decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .surfaceContainerHighest),
                    children: [
                      const TableCell(
                          child: Padding(
                              padding: EdgeInsets.all(4),
                              child: Center(
                                  child: Text('Year',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 10))))),
                      ...months.map((m) => TableCell(
                          child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Center(
                                  child: Text(m,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 10)))))),
                      const TableCell(
                          child: Padding(
                              padding: EdgeInsets.all(4),
                              child: Center(
                                  child: Text('YTD',
                                      style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 10))))),
                    ],
                  ),
                  // Data Rows
                  ...years.map((year) {
                    final yReturns = monthlyReturns[year]!;
                    // Calculate YTD for the row
                    double ytd = 1.0;
                    for (var m = 1; m <= 12; m++) {
                      if (yReturns.containsKey(m)) {
                        ytd *= (1 + yReturns[m]!);
                      }
                    }
                    ytd -= 1.0;

                    return TableRow(
                      children: [
                        TableCell(
                            child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: Center(
                                    child: Text('$year',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 11))))),
                        ...List.generate(12, (index) {
                          final m = index + 1;
                          final ret = yReturns[m];
                          if (ret == null) {
                            return const TableCell(child: SizedBox());
                          }

                          final bg = ret >= 0
                              ? Colors.green.withValues(
                                  alpha: 0.1 + (ret * 2).clamp(0.0, 0.4))
                              : Colors.red.withValues(
                                  alpha: 0.1 + (ret.abs() * 2).clamp(0.0, 0.4));

                          return TableCell(
                            child: Container(
                              color: bg,
                              padding: const EdgeInsets.all(4),
                              alignment: Alignment.center,
                              child: Text(
                                '${(ret * 100).toStringAsFixed(1)}%',
                                style: TextStyle(
                                    fontSize: 10,
                                    color: ret >= 0 ? posColor : negColor,
                                    fontWeight: FontWeight.w500),
                              ),
                            ),
                          );
                        }),
                        TableCell(
                          child: Container(
                            color: ytd >= 0
                                ? Colors.green.withValues(alpha: 0.2)
                                : Colors.red.withValues(alpha: 0.2),
                            padding: const EdgeInsets.all(4),
                            alignment: Alignment.center,
                            child: Text(
                              '${(ytd * 100).toStringAsFixed(1)}%',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: ytd >= 0 ? posColorYtd : negColorYtd,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab(ColorScheme colorScheme, bool isProfit) {
    // Calculate CAGR
    int durationDays = 0;
    if (widget.result.config.endDate != null &&
        widget.result.config.startDate != null) {
      durationDays = widget.result.config.endDate!
          .difference(widget.result.config.startDate!)
          .inDays;
    }
    final years = durationDays / 365.25;
    double? cagr;
    final initialCapital = widget.result.config.initialCapital ?? 10000.0;

    if (years > 0) {
      final endingValue = initialCapital + widget.result.totalReturn;
      if (initialCapital > 0 && endingValue > 0) {
        // formula: (End / Start) ^ (1 / Years) - 1
        cagr =
            (dart_math.pow(endingValue / initialCapital, 1 / years) as double) -
                1;
      }
    }

    // Calculate Advanced Metrics
    final sortino = cagr != null ? _calculateSortinoRatio(cagr) : 0.0;
    final calmar = (cagr != null && widget.result.maxDrawdownPercent != 0)
        ? cagr / (widget.result.maxDrawdownPercent / 100).abs()
        : 0.0;

    final monthlyReturns = _calculateMonthlyReturns();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Key metrics
          _buildMetricCard(
            'Total Return',
            NumberFormat.simpleCurrency().format(widget.result.totalReturn),
            '${widget.result.totalReturnPercent.toStringAsFixed(2)}%',
            widget.result.totalReturnPercent == 0
                ? colorScheme.onSurfaceVariant
                : isProfit
                    ? Colors.green
                    : Colors.red,
            subtitleWidget: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${widget.result.totalReturnPercent > 0 ? '+' : ''}${widget.result.totalReturnPercent.toStringAsFixed(2)}%',
                  style: TextStyle(
                      fontSize: 12, color: colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 2),
                Text(
                  'vs Buy & Hold: ${widget.result.buyAndHoldReturnPercent > 0 ? '+' : ''}${widget.result.buyAndHoldReturnPercent.toStringAsFixed(2)}%',
                  style: TextStyle(
                    fontSize: 12,
                    color: widget.result.buyAndHoldReturnPercent == 0
                        ? colorScheme.onSurfaceVariant
                        : widget.result.buyAndHoldReturnPercent > 0
                            ? Colors.green
                            : Colors.red,
                  ),
                ),
                if (widget.result.totalCommissions > 0 ||
                    widget.result.totalSlippageCost > 0 ||
                    widget.result.fillMode == 'nextOpen' ||
                    widget.result.intraBarStopsEnabled) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (widget.result.fillMode == 'nextOpen')
                        const Chip(
                          label: Text('Next-Open Fills',
                              style: TextStyle(fontSize: 11)),
                          visualDensity: VisualDensity.compact,
                        ),
                      if (widget.result.intraBarStopsEnabled)
                        const Chip(
                          label: Text('Intra-Bar Stops',
                              style: TextStyle(fontSize: 11)),
                          visualDensity: VisualDensity.compact,
                        ),
                      if (widget.result.totalCommissions > 0)
                        Chip(
                          label: Text(
                            'Fees: ${NumberFormat.simpleCurrency().format(widget.result.totalCommissions)}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                      if (widget.result.totalSlippageCost > 0)
                        Chip(
                          label: Text(
                            'Slippage: ${NumberFormat.simpleCurrency().format(widget.result.totalSlippageCost)}',
                            style: const TextStyle(fontSize: 11),
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (cagr != null) ...[
            Row(
              children: [
                Expanded(
                  child: _buildMetricCard(
                    'CAGR',
                    '${(cagr * 100).toStringAsFixed(2)}%',
                    'Compound Annual Growth',
                    cagr >= 0 ? Colors.green : Colors.red,
                    tooltip: 'Smoothed annual return over the backtest period.',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildMetricCard(
                    'Calmar Ratio',
                    calmar.toStringAsFixed(2),
                    'Return vs Max Drawdown',
                    colorScheme.primary,
                    tooltip:
                        'Annual Return divided by Max Drawdown. Higher is better.',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Expanded(
                child: _buildMetricCard(
                  'Win Rate',
                  '${(widget.result.winRate * 100).toStringAsFixed(1)}%',
                  '${widget.result.winningTrades}/${widget.result.totalTrades} ${widget.result.totalTrades == 1 ? 'trade' : 'trades'}',
                  colorScheme.primary,
                  tooltip: 'Percentage of trades that were profitable.',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMetricCard(
                  'Sharpe Ratio',
                  widget.result.sharpeRatio.toStringAsFixed(2),
                  'Risk-adjusted return',
                  colorScheme.primary,
                  tooltip:
                      'Measure of risk-adjusted return (Return / Volatility).',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildMetricCard(
                  'Sortino Ratio',
                  sortino.toStringAsFixed(2),
                  'Return vs Downside Risk',
                  colorScheme.primary,
                  tooltip:
                      'Like Sharpe, but only penalizes downside volatility.',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMetricCard(
                  'Profit Factor',
                  widget.result.profitFactor.toStringAsFixed(2),
                  'Gross Win / Gross Loss',
                  colorScheme.primary,
                  tooltip:
                      'Gross Profit divided by Gross Loss. > 1.0 is profitable.',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildMetricCard(
                  'Expectancy',
                  NumberFormat.simpleCurrency().format(
                    widget.result.totalReturn /
                        (widget.result.totalTrades > 0
                            ? widget.result.totalTrades
                            : 1),
                  ),
                  'Per Trade Average',
                  colorScheme.primary,
                  tooltip:
                      'Average net profit per trade (Total Return / Trades).',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildMetricCard(
                  'Max Drawdown',
                  '${widget.result.maxDrawdownPercent.toStringAsFixed(2)}%',
                  NumberFormat.simpleCurrency()
                      .format(widget.result.maxDrawdown),
                  Colors.red,
                  tooltip:
                      'Largest percentage drop in portfolio value from a peak.',
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),
          _buildMonthlyReturnsTable(monthlyReturns),

          const SizedBox(height: 24),
          RegimeAttributionCard(result: widget.result),
          if (widget.result.regimeGateCalibration != null)
            RegimeGateCalibrationCard(
              calibration: widget.result.regimeGateCalibration!,
            ),
        ],
      ),
    );
  }

  Widget _buildTradesTab() {
    if (widget.result.trades.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.block, size: 48, color: Colors.grey[400]),
            const SizedBox(height: 16),
            Text('No trades executed',
                style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 16)),
            const SizedBox(height: 8),
            const Text('Try adjusting your entry strategy or signal filters.',
                style: TextStyle(color: Colors.grey)),
          ],
        ),
      );
    }

    final filteredTrades = widget.result.trades.where((trade) {
      // 1. Basic filter (BUY/SELL)
      if (_tradeFilter != 'All' && trade.action != _tradeFilter) return false;

      // 2. Advanced Indicator Filters
      if (_advancedFilters.isNotEmpty) {
        // Only verify filters if signalData is present (usually Entry/BUY)
        // If it's a SELL, we might not have signalData unless we enrich it.
        // For now, if signalData is missing, we exclude it if filters are engaged,
        // unless the user specifically wants to filter "Exits" which usually don't have signalData.
        // But the requirement is likely about finding specific Entry setups.
        if (trade.signalData == null) {
          // Allow exits if they are linked to a filtered entry?
          // Too complex for now. Just filter based on available data.
          // If a filter is set, and data is missing, it doesn't match.
          return false;
        }

        for (final filter in _advancedFilters) {
          final indicatorResult =
              _getIndicatorResult(trade.signalData!, filter.indicatorKey);
          if (indicatorResult == null) return false;

          final signal = indicatorResult['signal'] as String?;
          if (signal != filter.signal) return false;
        }
      }

      return true;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(8.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Filter: ',
                          style: TextStyle(fontWeight: FontWeight.bold)),
                      const SizedBox(width: 4),
                      Wrap(
                        spacing: 8,
                        children: ['All', 'BUY', 'SELL'].map((type) {
                          return ChoiceChip(
                            label: Text(type),
                            selected: _tradeFilter == type,
                            onSelected: (selected) {
                              if (selected) {
                                setState(() {
                                  _tradeFilter = type;
                                });
                              }
                            },
                            visualDensity: VisualDensity.compact,
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                  Text(
                    '${filteredTrades.length} ${filteredTrades.length == 1 ? 'trade' : 'trades'}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
              if (_advancedFilters.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    ..._advancedFilters.asMap().entries.map((entry) {
                      final meta = EntryStrategiesWidget
                          .indicatorMetadata[entry.value.indicatorKey];
                      return Chip(
                        label: Text(
                            '${meta?.label ?? entry.value.indicatorKey}: ${entry.value.signal}'),
                        deleteIcon: const Icon(Icons.close, size: 16),
                        onDeleted: () {
                          setState(() {
                            _advancedFilters.removeAt(entry.key);
                          });
                        },
                        visualDensity: VisualDensity.compact,
                      );
                    }),
                    if (_advancedFilters.length < 4)
                      ActionChip(
                        avatar: const Icon(Icons.add, size: 16),
                        label: const Text('Add Filter'),
                        onPressed: _showAddFilterDialog,
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ] else
                Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: ActionChip(
                    avatar: const Icon(Icons.filter_list, size: 16),
                    label: const Text('Advanced Filters'),
                    onPressed: _showAddFilterDialog,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            itemCount: filteredTrades.length,
            itemBuilder: (context, index) {
              final trade = filteredTrades[index];
              final isBuy = trade.action == 'BUY';

              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: (isBuy ? Colors.blue : Colors.orange)
                          .withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(
                      isBuy ? Icons.arrow_downward : Icons.arrow_upward,
                      color: isBuy ? Colors.blue : Colors.orange,
                      size: 20,
                    ),
                  ),
                  title: Text(
                    '${trade.symbol != null ? '${trade.symbol} ' : ''}${trade.action} ${trade.quantity} @ ${NumberFormat.simpleCurrency().format(trade.price)}',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(DateFormat('MMM dd, yyyy HH:mm')
                          .format(trade.timestamp)),
                      Text(trade.reason, style: const TextStyle(fontSize: 12)),
                      if (trade.entryRegime != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: _getRegimeColor(trade.entryRegime!)
                                  .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: _getRegimeColor(trade.entryRegime!)
                                    .withValues(alpha: 0.4),
                                width: 0.5,
                              ),
                            ),
                            child: Text(
                              _formatRegime(trade.entryRegime!),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: _getRegimeColor(trade.entryRegime!),
                              ),
                            ),
                          ),
                        ),
                      if (_advancedFilters.isNotEmpty &&
                          trade.signalData != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 4.0),
                          child: Wrap(
                            spacing: 4,
                            children: _advancedFilters.map((f) {
                              final d = _getIndicatorResult(
                                  trade.signalData!, f.indicatorKey);
                              final val = d?['value'];
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 4, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '${EntryStrategiesWidget.indicatorMetadata[f.indicatorKey]?.label ?? f.indicatorKey}: ${val is double ? val.toStringAsFixed(2) : val}',
                                  style: const TextStyle(fontSize: 10),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                    ],
                  ),
                  trailing: Text(
                    NumberFormat.simpleCurrency()
                        .format(trade.price * trade.quantity),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  isThreeLine: true,
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _showAddFilterDialog() {
    String selectedIndicator =
        EntryStrategiesWidget.indicatorMetadata.keys.first;
    String selectedSignal = 'BUY';

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Add Trade Filter'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selectedIndicator,
                decoration: const InputDecoration(labelText: 'Indicator'),
                items: EntryStrategiesWidget.indicatorMetadata.entries
                    .map((entry) => DropdownMenuItem(
                          value: entry.key,
                          child: Text(entry.value.label),
                        ))
                    .toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => selectedIndicator = val);
                  }
                },
                isExpanded: true,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: selectedSignal,
                decoration: const InputDecoration(labelText: 'Condition'),
                items: ['BUY', 'SELL'].map((s) {
                  return DropdownMenuItem(
                    value: s,
                    child: Text(s == 'BUY'
                        ? 'Signal: BUY (Green)'
                        : 'Signal: SELL (Red)'),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() => selectedSignal = val);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                this.setState(() {
                  _advancedFilters.add(BacktestFilter(
                    indicatorKey: selectedIndicator,
                    signal: selectedSignal,
                  ));
                });
                Navigator.pop(context);
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEquityTab() {
    // Determine data based on chart type
    List<EquityPoint> chartData;
    List<EquityPoint> secondaryData = [];
    final isDrawdown = _chartType == 'Drawdown';

    if (isDrawdown) {
      // Calculate Drawdown Series
      double maxEquity = 0;
      chartData = widget.result.equityCurve.map((point) {
        final equity = (point['equity'] as num).toDouble();
        if (equity > maxEquity) maxEquity = equity;
        final drawdown = maxEquity > 0 ? (equity - maxEquity) / maxEquity : 0.0;
        return EquityPoint(
          DateTime.parse(point['timestamp'] as String),
          drawdown * 100, // Convert to percentage
        );
      }).toList();
    } else {
      // Equity Curve
      chartData = widget.result.equityCurve.map((point) {
        return EquityPoint(
          DateTime.parse(point['timestamp'] as String),
          (point['equity'] as num).toDouble(),
        );
      }).toList();

      secondaryData = widget.result.buyAndHoldEquityCurve.map((point) {
        return EquityPoint(
          DateTime.parse(point['timestamp'] as String),
          (point['equity'] as num).toDouble(),
        );
      }).toList();
    }

    // Group trades by exact timestamp for quick lookup
    final tradesByTimestamp = <int, List<BacktestTrade>>{};
    for (final trade in widget.result.trades) {
      final key = trade.timestamp.millisecondsSinceEpoch;
      tradesByTimestamp.putIfAbsent(key, () => []).add(trade);
    }

    final isProfit = widget.result.totalReturn >= 0;

    return Column(
      children: [
        // Stats header with Toggle
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color:
                (isProfit ? Colors.green : Colors.red).withValues(alpha: 0.05),
            border: Border(
              bottom: BorderSide(
                color: (isProfit ? Colors.green : Colors.red)
                    .withValues(alpha: 0.2),
              ),
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'Equity', label: Text('Equity')),
                      ButtonSegment(value: 'Drawdown', label: Text('Drawdown')),
                    ],
                    selected: {_chartType},
                    onSelectionChanged: (Set<String> newSelection) {
                      setState(() {
                        _chartType = newSelection.first;
                        _selectedIndex = null; // Clear selection on switch
                      });
                    },
                    style: ButtonStyle(
                      visualDensity: VisualDensity.compact,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildStatChip(
                    'Start',
                    NumberFormat.simpleCurrency(decimalDigits: 0).format(
                      widget.result.config.initialCapital ?? 10000.0,
                    ),
                  ),
                  Icon(
                    Icons.trending_up,
                    size: 20,
                    color: isProfit ? Colors.green : Colors.red,
                  ),
                  _buildStatChip(
                    'Final',
                    NumberFormat.simpleCurrency(decimalDigits: 0).format(
                      widget.result.finalCapital,
                    ),
                  ),
                  const Icon(Icons.arrow_forward, size: 20),
                  _buildStatChip(
                    'Return',
                    '${widget.result.totalReturnPercent >= 0 ? '+' : ''}${widget.result.totalReturnPercent.toStringAsFixed(2)}%',
                    color: isProfit ? Colors.green : Colors.red,
                  ),
                ],
              ),
            ],
          ),
        ),
        // Chart
        Expanded(
          flex: 3,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 24, 16, 8),
            child: TimeSeriesChart(
              [
                charts.Series<EquityPoint, DateTime>(
                  id: isDrawdown ? 'Drawdown' : 'Equity',
                  data: chartData,
                  domainFn: (EquityPoint point, _) => point.timestamp,
                  measureFn: (EquityPoint point, _) => point.equity,
                  colorFn: (_, __) => charts.ColorUtil.fromDartColor(
                    isDrawdown
                        ? Colors.red
                        : (isProfit ? Colors.green : Colors.red),
                  ),
                  // areaColorFn for Drawdown to fill below
                  areaColorFn: isDrawdown
                      ? (_, __) => charts.ColorUtil.fromDartColor(
                          Colors.red.withValues(alpha: 0.2))
                      : null,
                  labelAccessorFn: (EquityPoint point, _) => isDrawdown
                      ? '${point.equity.toStringAsFixed(2)}%'
                      : NumberFormat.simpleCurrency().format(point.equity),
                )..setAttribute(
                    charts.rendererIdKey,
                    isDrawdown
                        ? 'drawdownArea'
                        : 'default'), // Use area renderer for drawdown

                if (!isDrawdown && secondaryData.isNotEmpty)
                  charts.Series<EquityPoint, DateTime>(
                    id: 'Buy & Hold',
                    data: secondaryData,
                    domainFn: (EquityPoint point, _) => point.timestamp,
                    measureFn: (EquityPoint point, _) => point.equity,
                    colorFn: (_, __) =>
                        charts.ColorUtil.fromDartColor(Colors.grey),
                    dashPatternFn: (_, __) => [4, 4],
                  ),

                if (!isDrawdown) // Only show trades on Equity chart
                  charts.Series<_TradeMarker, DateTime>(
                    id: 'Trades',
                    data: _buildTradeMarkers(chartData),
                    domainFn: (_TradeMarker marker, _) => marker.timestamp,
                    measureFn: (_TradeMarker marker, _) => marker.equity,
                    colorFn: (_TradeMarker marker, _) => marker.color,
                    overlaySeries: true,
                  )..setAttribute(charts.rendererIdKey, 'tradePoints'),
              ],
              animate: false,
              domainAxis: const charts.DateTimeAxisSpec(
                tickFormatterSpec: charts.AutoDateTimeTickFormatterSpec(
                  day: charts.TimeFormatterSpec(
                    format: 'MM/dd',
                    transitionFormat: 'MM/dd/yy',
                  ),
                ),
              ),
              zeroBound:
                  false, // Important for Equity, maybe true for Drawdown?
              onSelected: _onChartSelectionChanged,
              customSeriesRenderers: [
                if (!isDrawdown)
                  charts.PointRendererConfig<DateTime>(
                    customRendererId: 'tradePoints',
                    radiusPx: 4,
                    strokeWidthPx: 2,
                  ),
                if (isDrawdown)
                  charts.LineRendererConfig<DateTime>(
                    customRendererId: 'drawdownArea',
                    includeArea: true,
                    stacked: false,
                  )
              ],
              behaviors: _buildChartBehaviors(chartData),
              primaryMeasureAxis: isDrawdown
                  ? const charts.NumericAxisSpec(
                      tickProviderSpec:
                          charts.BasicNumericTickProviderSpec(zeroBound: true),
                      renderSpec: charts.GridlineRendererSpec(
                        labelStyle: charts.TextStyleSpec(fontSize: 10),
                      ),
                    )
                  : null, // Use default for equity
            ),
          ),
        ),
        // List View
        Expanded(
          flex: 2,
          child: ListView.builder(
            controller: _listScrollController,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: chartData.length,
            itemBuilder: (context, index) {
              final point = chartData[index];
              // Map back to original equity point for list view context if needed, or just use display data
              final timestamp = point.timestamp;
              final isSelected = _selectedIndex == index;
              final tradesAtTime =
                  tradesByTimestamp[timestamp.millisecondsSinceEpoch] ??
                      const <BacktestTrade>[];

              // If Drawdown mode, point.equity is drawdown %
              // If Equity mode, point.equity is $ value

              return Card(
                margin: const EdgeInsets.only(bottom: 4),
                elevation: isSelected ? 2 : 1,
                color: isSelected
                    ? Theme.of(context).colorScheme.surfaceContainerHighest
                    : null,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: isSelected
                      ? BorderSide(
                          color: Theme.of(context).colorScheme.primary,
                          width: 2,
                        )
                      : BorderSide.none,
                ),
                child: ListTile(
                  dense: true,
                  onTap: () {
                    setState(() {
                      _selectedIndex = index;
                    });
                  },
                  leading: Text(
                    DateFormat('MM/dd/yy').format(timestamp),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                  title: Text(
                    isDrawdown
                        ? '${point.equity.toStringAsFixed(2)}%'
                        : NumberFormat.simpleCurrency().format(point.equity),
                    style: TextStyle(
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w600,
                      fontSize: 14,
                      color: isDrawdown ? Colors.red : null,
                    ),
                  ),
                  // Only show trade details in subtitle if we are in Equity mode or if we want to show them in Drawdown too (but markers are hidden)
                  subtitle: (!isDrawdown && tradesAtTime.isNotEmpty)
                      ? Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: tradesAtTime.map((trade) {
                              final isBuy = trade.action == 'BUY';
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: (isBuy ? Colors.blue : Colors.orange)
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isBuy ? Colors.blue : Colors.orange,
                                    width: 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      isBuy
                                          ? Icons.arrow_downward
                                          : Icons.arrow_upward,
                                      size: 12,
                                      color:
                                          isBuy ? Colors.blue : Colors.orange,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      isBuy ? 'Buy' : 'Sell',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color:
                                            isBuy ? Colors.blue : Colors.orange,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        )
                      : null,
                  trailing: isDrawdown
                      ? null
                      : Text(
                          // This assumes we have access to original start capital or similar for calculation.
                          // But wait, point.equity is just a number.
                          // We can recalculate change percent if needed or just hide it for Drawdown mode.
                          '${((point.equity - (widget.result.config.initialCapital ?? 10000.0)) / (widget.result.config.initialCapital ?? 10000.0) * 100).toStringAsFixed(2)}%',
                          style: TextStyle(
                            color: (point.equity -
                                        (widget.result.config.initialCapital ??
                                            10000.0)) >=
                                    0
                                ? Colors.green
                                : Colors.red,
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDetailsTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Configuration section - Execution Settings
          const Text(
            'Execution Settings',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  if (widget.result.templateName != null)
                    _buildDetailRow('Template', widget.result.templateName!),
                  _buildDetailRow(
                      'Symbol',
                      widget.result.config.symbolFilter.isNotEmpty
                          ? _getSymbolDisplay(widget.result.config.symbolFilter)
                          : "Multi"),
                  _buildDetailRow('Interval', widget.result.config.interval),
                  _buildDetailRow(
                      'Initial Capital',
                      NumberFormat.simpleCurrency().format(
                          widget.result.config.initialCapital ?? 10000.0)),
                  _buildDetailRow('Trade Quantity',
                      '${widget.result.config.tradeQuantity} ${widget.result.config.tradeQuantity == 1 ? 'share' : 'shares'}'),
                  _buildDetailRow(
                    'Position Sizing',
                    widget.result.config.enableDynamicPositionSizing
                        ? 'Dynamic (ATR Risk)'
                        : 'Fixed Quantity',
                  ),
                  if (widget.result.config.enableDynamicPositionSizing) ...[
                    _buildDetailRow('Risk Per Trade',
                        '${(widget.result.config.riskPerTrade * 100).toStringAsFixed(1)}%'),
                    _buildDetailRow('ATR Multiplier',
                        '${widget.result.config.atrMultiplier}x'),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Entry Conditions
          const Text(
            'Entry Strategy',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildDetailRow(
                    'Entry Logic',
                    widget.result.config.requireAllIndicatorsGreen
                        ? 'Strict (All Green)'
                        : 'Score Based',
                  ),
                  if (!widget.result.config.requireAllIndicatorsGreen)
                    _buildDetailRow('Min Strength',
                        '${widget.result.config.minSignalStrength.toStringAsFixed(0)}%'),
                  const Divider(),
                  _buildDetailRow(
                      'RSI Period', '${widget.result.config.rsiPeriod}'),
                  _buildDetailRow(
                      'Fast SMA', '${widget.result.config.smaPeriodFast}'),
                  _buildDetailRow(
                      'Slow SMA', '${widget.result.config.smaPeriodSlow}'),
                  _buildDetailRow(
                      'Market Index', widget.result.config.marketIndexSymbol),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Exit Strategies
          const Text(
            'Exit Strategies',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildDetailRow('Take Profit',
                      '${widget.result.config.takeProfitPercent}%'),
                  _buildDetailRow(
                      'Stop Loss', '${widget.result.config.stopLossPercent}%'),
                  _buildDetailRow(
                    'Trailing Stop',
                    widget.result.config.trailingStopEnabled
                        ? '${widget.result.config.trailingStopPercent}%'
                        : 'Disabled',
                  ),
                  const Divider(),
                  _buildDetailRow(
                    'Time-Based Exit',
                    widget.result.config.timeBasedExitEnabled
                        ? '${widget.result.config.timeBasedExitMinutes} min'
                        : 'Disabled',
                  ),
                  _buildDetailRow(
                    'Market Close Exit',
                    widget.result.config.marketCloseExitEnabled
                        ? '${widget.result.config.marketCloseExitMinutes} min before close'
                        : 'Disabled',
                  ),
                  _buildDetailRow(
                    'Partial Exits',
                    widget.result.config.enablePartialExits
                        ? widget.result.config.exitStages.isEmpty
                            ? 'Enabled (No stages)'
                            : 'Enabled'
                        : 'Disabled',
                  ),
                  if (widget.result.config.enablePartialExits &&
                      widget.result.config.exitStages.isNotEmpty) ...[
                    const Divider(height: 16),
                    const Padding(
                      padding: EdgeInsets.only(bottom: 8),
                      child: Text('Exit Stages:',
                          style: TextStyle(
                              fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                    ...widget.result.config.exitStages.asMap().entries.map((e) {
                      final stage = e.value;
                      return Padding(
                        padding: const EdgeInsets.only(left: 12, bottom: 4),
                        child: Row(
                          children: [
                            Text('${e.key + 1}. ',
                                style: const TextStyle(
                                    fontSize: 12, color: Colors.grey)),
                            Expanded(
                              child: Text(
                                  'Target: ${stage.profitTargetPercent}% → Sell ${(stage.quantityPercent * 100).toStringAsFixed(0)}%',
                                  style: const TextStyle(fontSize: 12)),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Enabled Indicators
          const Text(
            'Enabled Indicators',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: widget.result.config.enabledIndicators.entries
                .where((e) => e.value)
                .map((e) => Chip(
                      avatar: const Icon(Icons.check_circle, size: 16),
                      label: Text(_getIndicatorLabel(e.key)),
                      visualDensity: VisualDensity.compact,
                    ))
                .toList(),
          ),
          if (widget.result.config.customIndicators.isNotEmpty) ...[
            const SizedBox(height: 24),
            const Text('Custom Indicators',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            ...widget.result.config.customIndicators.map((ci) {
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.perm_data_setting_sharp,
                              size: 16,
                              color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 8),
                          Text(ci.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.bold)),
                          const Spacer(),
                          Text(ci.type.toString().split('.').last,
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.grey)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Signal: ${ci.condition.toString().split('.').last} ${ci.compareToPrice ? "Price" : (ci.threshold ?? "Reference")}',
                        style: const TextStyle(fontSize: 13),
                      ),
                      if (ci.parameters.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 8,
                          children: ci.parameters.entries.map((p) {
                            return Text(
                              '${p.key}: ${p.value}',
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.grey),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }),
          ],
          const SizedBox(height: 24),

          // Performance by Indicator
          if (widget.result.performanceByIndicator.isNotEmpty) ...[
            const Text(
              'Performance by Indicator',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children:
                      widget.result.performanceByIndicator.entries.map((entry) {
                    final data = entry.value is Map
                        ? Map<String, dynamic>.from(entry.value as Map)
                        : null;
                    if (data == null) return const SizedBox.shrink();

                    final buySignals = (data['buySignals'] as num?)?.toInt() ??
                        (data['trades'] as num?)?.toInt() ??
                        0;
                    final sellSignals =
                        (data['sellSignals'] as num?)?.toInt() ?? 0;
                    final holdSignals =
                        (data['holdSignals'] as num?)?.toInt() ?? 0;
                    final winRateNum =
                        (data['winRate'] as num?)?.toDouble() ?? 0.0;
                    final winRate = winRateNum > 1.0
                        ? winRateNum.round()
                        : (winRateNum * 100).round();

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _getIndicatorLabel(entry.key),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              _buildSignalBadge('BUY', buySignals, Colors.blue),
                              const SizedBox(width: 8),
                              _buildSignalBadge(
                                  'SELL', sellSignals, Colors.orange),
                              const SizedBox(width: 8),
                              _buildSignalBadge(
                                  'HOLD', holdSignals, Colors.grey),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: _getWinRateColor(winRate)
                                      .withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: _getWinRateColor(winRate),
                                  ),
                                ),
                                child: Text(
                                  '$winRate% wins',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: _getWinRateColor(winRate),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
            const SizedBox(height: 24),
          ],

          // Additional Stats
          const Text(
            'Additional Statistics',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildDetailRow(
                      'Average Win',
                      NumberFormat.simpleCurrency()
                          .format(widget.result.averageWin)),
                  _buildDetailRow(
                      'Average Loss',
                      NumberFormat.simpleCurrency()
                          .format(widget.result.averageLoss)),
                  _buildDetailRow(
                      'Largest Win',
                      NumberFormat.simpleCurrency()
                          .format(widget.result.largestWin)),
                  _buildDetailRow(
                      'Largest Loss',
                      NumberFormat.simpleCurrency()
                          .format(widget.result.largestLoss)),
                  _buildDetailRow('Avg Hold Time',
                      _formatDuration(widget.result.averageHoldTime)),
                  _buildDetailRow('Total Duration',
                      _formatDuration(widget.result.totalDuration)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatChip(String label, String value, {Color? color}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ],
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            flex: 2,
            child: Text(label, style: const TextStyle(color: Colors.grey)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }

  String _getIndicatorLabel(String key) {
    final labels = {
      'priceMovement': 'Price Movement',
      'momentum': 'Momentum (RSI)',
      'marketDirection': 'Market Direction',
      'volume': 'Volume',
      'macd': 'MACD',
      'bollingerBands': 'Bollinger Bands',
      'stochastic': 'Stochastic',
      'atr': 'ATR',
      'obv': 'OBV',
      'vwap': 'VWAP',
      'adx': 'ADX',
      'williamsR': 'Williams %R',
      'cci': 'CCI',
      'smaCrossover': 'SMA Crossover',
      'parabolicSar': 'Parabolic SAR',
      'ichimoku': 'Ichimoku Cloud',
      'gammaExposure': 'Gamma Exposure (GEX)',
    };
    return labels[key] ?? key;
  }

  String _formatDuration(Duration duration) {
    if (duration.inDays > 0) {
      return '${duration.inDays}d ${duration.inHours % 24}h';
    } else if (duration.inHours > 0) {
      return '${duration.inHours}h ${duration.inMinutes % 60}m';
    } else {
      return '${duration.inMinutes}m';
    }
  }

  Widget _buildSignalBadge(String label, int count, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            count.toString(),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Color _getWinRateColor(int winRate) {
    if (winRate >= 60) return Colors.green;
    if (winRate >= 40) return Colors.orange;
    return Colors.red;
  }

  Color _getRegimeColor(String regime) {
    switch (regime) {
      case 'BULL_LOW_VOL':
        return Colors.green;
      case 'BULL_HIGH_VOL':
        return Colors.amber.shade700;
      case 'BEAR_LOW_VOL':
        return Colors.deepOrange;
      case 'BEAR_HIGH_VOL':
        return Colors.red;
      default:
        return Colors.blueGrey;
    }
  }

  String _formatRegime(String regime) {
    switch (regime) {
      case 'BULL_LOW_VOL':
        return 'Bull Calm';
      case 'BULL_HIGH_VOL':
        return 'Bull Volatile';
      case 'BEAR_LOW_VOL':
        return 'Bear Calm';
      case 'BEAR_HIGH_VOL':
        return 'Bear Volatile';
      default:
        return regime;
    }
  }

  Widget _buildMetricCard(
      String title, String value, String subtitle, Color color,
      {Widget? subtitleWidget, String? tooltip}) {
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
                if (tooltip != null)
                  Tooltip(
                    message: tooltip,
                    triggerMode: TooltipTriggerMode.tap,
                    child: Icon(
                      Icons.info_outline,
                      size: 14,
                      color: Theme.of(context).colorScheme.outline,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 4),
            if (subtitleWidget != null)
              subtitleWidget
            else
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
          ],
        ),
      ),
    );
  }
}

/// Tab showing backtest history
