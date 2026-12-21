import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/trade_strategy_config.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/mini_backtest_service.dart';

/// Callback signature for generating a RiskGuard-clamped strategy suggestion.
typedef StrategyCopilotGenerator = Future<StrategyCopilotResult> Function({
  required String prompt,
  required TradeStrategyConfig currentConfig,
});

/// Reusable inline entry card that surfaces [AiStrategyCopilotSheet] directly
/// inside strategy configuration and backtesting screens.
class AiStrategyCopilotEntryCard extends StatelessWidget {
  final VoidCallback onTap;
  final String title;
  final String subtitle;
  final bool compact;

  const AiStrategyCopilotEntryCard({
    super.key,
    required this.onTap,
    this.title = 'Tune Strategy with AI Copilot',
    this.subtitle = 'Plain-English tuning with 60d backtest & RiskGuard',
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    if (compact) {
      return Semantics(
        button: true,
        label: '$title. $subtitle',
        excludeSemantics: true,
        child: Material(
          color: colorScheme.primaryContainer.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colorScheme.primary.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: colorScheme.primary,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Semantics(
      button: true,
      label: '$title. $subtitle',
      excludeSemantics: true,
      child: Card(
        elevation: 0,
        margin: const EdgeInsets.symmetric(horizontal: 4.0),
        color: colorScheme.primaryContainer.withValues(alpha: 0.28),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: colorScheme.primary.withValues(alpha: 0.25),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.auto_awesome,
                    size: 20,
                    color: colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: colorScheme.primary,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'Open',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet allowing traders to describe a trading strategy in plain
/// English, preview RiskGuard-clamped parameter diffs and an instant on-device
/// 60-day S&P 500 mini-backtest score card, and apply changes in one tap.
class AiStrategyCopilotSheet extends StatefulWidget {
  final TradeStrategyConfig currentConfig;
  final ValueChanged<TradeStrategyConfig> onApply;
  final StrategyCopilotGenerator? generator;
  final List<MiniBacktestBar>? backtestBars;
  final String title;

  const AiStrategyCopilotSheet({
    super.key,
    required this.currentConfig,
    required this.onApply,
    this.generator,
    this.backtestBars,
    this.title = 'AI Strategy Copilot',
  });

  /// Presents [AiStrategyCopilotSheet] as a modal bottom sheet.
  static Future<TradeStrategyConfig?> show(
    BuildContext context, {
    required TradeStrategyConfig currentConfig,
    required ValueChanged<TradeStrategyConfig> onApply,
    StrategyCopilotGenerator? generator,
    List<MiniBacktestBar>? backtestBars,
    String title = 'AI Strategy Copilot',
  }) {
    return showModalBottomSheet<TradeStrategyConfig>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => AiStrategyCopilotSheet(
        currentConfig: currentConfig,
        onApply: onApply,
        generator: generator,
        backtestBars: backtestBars,
        title: title,
      ),
    );
  }

  @override
  State<AiStrategyCopilotSheet> createState() => _AiStrategyCopilotSheetState();
}

class _AiStrategyCopilotSheetState extends State<AiStrategyCopilotSheet> {
  static const List<String> _promptStarters = [
    'Conservative swing with tight 3% stops',
    'Momentum breakout with trailing stop',
    'Defensive low-drawdown SPY trend',
    'Mean reversion RSI bounce',
    'High-conviction trend follower (ADX + MACD)',
    'Scalp pullbacks with 2% stop & 4% target',
    'Volatility breakout with ATR stops',
    'VWAP intraday reversal setup',
    'Strict consensus — all indicators green',
    'Macro risk-off protective swing',
  ];

  static const List<String> _refineSuggestions = [
    'Loosen stops to 5%',
    'Tighter drawdown control',
    'More frequent trades',
    'Smaller position sizing',
    'Switch to dynamic ATR stops',
    'Raise take profit target',
    'Add trailing stop protection',
    'Enable macro risk-off guard',
  ];

  static const Map<String, String> _indicatorDisplayNames = {
    'priceMovement': 'Price Movement',
    'momentum': 'RSI',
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
    'ichimoku': 'Ichimoku Cloud',
    'roc': 'ROC',
    'cci': 'CCI',
    'parabolicSar': 'Parabolic SAR',
    'chaikinMoneyFlow': 'Chaikin Money Flow',
    'fibonacciRetracements': 'Fibonacci',
    'pivotPoints': 'Pivot Points',
  };

  static const Set<String> _percentRatioFields = {
    'Max Concentration',
    'Total Capital Budget',
    'Risk Per Trade',
    'Risk-Off Size Reduction',
  };

  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _resultsKey = GlobalKey();
  String? _selectedStarter;
  bool _isLoading = false;
  String? _errorMessage;
  StrategyCopilotResult? _result;
  MiniBacktestMetrics? _baselineMetrics;
  MiniBacktestMetrics? _suggestedMetrics;

  @override
  void initState() {
    super.initState();
    _promptController.addListener(_onPromptChanged);
    _baselineMetrics = MiniBacktestService.runMiniBacktest(
      widget.currentConfig,
      bars: widget.backtestBars,
    );
    if (widget.backtestBars == null &&
        widget.generator == null &&
        !MiniBacktestService.hasLiveCache) {
      MiniBacktestService.hydrateLiveSpyBars().then((hydrated) {
        if (!hydrated || !mounted) return;
        setState(() {
          _baselineMetrics = MiniBacktestService.runMiniBacktest(
            widget.currentConfig,
          );
          if (_result != null) {
            _suggestedMetrics = MiniBacktestService.runMiniBacktest(
              _result!.config,
            );
          }
        });
      });
    }
  }

  void _onPromptChanged() {
    if (!mounted) return;
    if (_selectedStarter != null &&
        _promptController.text != _selectedStarter) {
      setState(() {
        _selectedStarter = null;
      });
    }
  }

  @override
  void dispose() {
    _promptController.removeListener(_onPromptChanged);
    _promptController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _generate(
      {String? overridePrompt, bool isRefine = false}) async {
    final prompt = (overridePrompt ?? _promptController.text).trim();
    if (prompt.isEmpty) {
      setState(() {
        _errorMessage = 'Describe the strategy you want to build.';
      });
      return;
    }

    if (overridePrompt != null) {
      _promptController.text = overridePrompt;
      _promptController.selection = TextSelection.fromPosition(
        TextPosition(offset: overridePrompt.length),
      );
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final generator = widget.generator ??
          ((
              {required String prompt,
              required TradeStrategyConfig currentConfig}) {
            return GenerativeService().generateStrategyConfig(
              prompt: prompt,
              currentConfig: currentConfig,
            );
          });

      final sourceConfig = (isRefine && _result != null)
          ? _result!.config
          : widget.currentConfig;

      final rawResult = await generator(
        prompt: prompt,
        currentConfig: sourceConfig,
      );

      // Re-enforce RiskGuard clamps client-side even for custom/injected generators.
      final clamped = rawResult.config.applyRiskGuardClamps(
        baseline: widget.currentConfig,
      );
      final combinedClampWarnings = <String>{
        ...rawResult.clampWarnings,
        ...clamped.clampWarnings,
      }.toList();

      final safeResult = StrategyCopilotResult(
        config: clamped.config,
        rationale: rawResult.rationale,
        warnings: rawResult.warnings,
        clampWarnings: combinedClampWarnings,
        modelVersion: rawResult.modelVersion,
      );

      final suggestedMetrics = MiniBacktestService.runMiniBacktest(
        safeResult.config,
        bars: widget.backtestBars,
      );

      if (!mounted) return;
      setState(() {
        _result = safeResult;
        _suggestedMetrics = suggestedMetrics;
        _isLoading = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _resultsKey.currentContext;
        if (ctx != null && mounted) {
          Scrollable.ensureVisible(
            ctx,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: 0.04,
          );
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Unable to generate strategy right now. Please try again.';
      });
    }
  }

  void _applySuggestion() {
    final result = _result;
    if (result == null) return;
    final clamped = result.config.applyRiskGuardClamps(
      baseline: widget.currentConfig,
    );
    widget.onApply(clamped.config);
    Navigator.of(context).pop(clamped.config);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final diffRows = _result != null
        ? _result!.config
            .getDifferences(widget.currentConfig)
            .entries
            .expand((entry) => _formatDiffRows(entry.key, entry.value))
            .toList()
        : const <({String label, String value})>[];
    final showStickyApply = _result != null && !_isLoading;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
              child: _buildHeader(theme),
            ),
            Flexible(
              child: SingleChildScrollView(
                controller: _scrollController,
                padding: EdgeInsets.fromLTRB(
                  16,
                  4,
                  16,
                  showStickyApply ? 12 : 20,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildPromptStarters(theme),
                    const SizedBox(height: 10),
                    _buildPromptInput(theme),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 10),
                      _buildErrorBanner(theme, _errorMessage!),
                    ],
                    if (_isLoading) ...[
                      const SizedBox(height: 16),
                      const Center(child: CircularProgressIndicator()),
                      const SizedBox(height: 8),
                      Text(
                        'Designing strategy & running 60-day mini-backtest...',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    if (_result != null && !_isLoading) ...[
                      const SizedBox(height: 16),
                      Container(key: _resultsKey),
                      if (_result!.rationale.isNotEmpty) ...[
                        _buildRationaleCard(theme, _result!.rationale),
                        const SizedBox(height: 12),
                      ],
                      if (_result!.hasClamps ||
                          _result!.warnings.isNotEmpty) ...[
                        _buildSafetyWarningsCard(
                          theme,
                          clampWarnings: _result!.clampWarnings,
                          aiWarnings: _result!.warnings,
                        ),
                        const SizedBox(height: 10),
                      ],
                      _buildRefineStrip(theme),
                      const SizedBox(height: 12),
                      if (_suggestedMetrics != null) ...[
                        _buildMiniBacktestCard(
                          theme,
                          metrics: _suggestedMetrics!,
                          baseline: _baselineMetrics,
                        ),
                        const SizedBox(height: 12),
                      ],
                      _buildDiffCard(theme, diffRows),
                    ],
                    if (_result == null &&
                        !_isLoading &&
                        _baselineMetrics != null) ...[
                      const SizedBox(height: 16),
                      _buildMiniBacktestCard(
                        theme,
                        metrics: _baselineMetrics!,
                        baseline: null,
                        heading: 'Current Strategy (60d Baseline)',
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (showStickyApply) _buildStickyApplyBar(theme, diffRows.length),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    return Row(
      children: [
        Icon(
          Icons.auto_awesome,
          color: theme.colorScheme.primary,
          size: 24,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                overflow: TextOverflow.ellipsis,
              ),
              Text(
                'Plain-English strategy tuning with RiskGuard & 60d backtest',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.close),
          tooltip: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  Widget _buildPromptStarters(ThemeData theme) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _promptStarters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final starter = _promptStarters[index];
          final selected = _selectedStarter == starter;
          return ChoiceChip(
            label: Text(
              starter,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
            selected: selected,
            showCheckmark: false,
            visualDensity: VisualDensity.compact,
            onSelected: _isLoading
                ? null
                : (_) {
                    setState(() {
                      _selectedStarter = starter;
                    });
                    _promptController.text = starter;
                    _promptController.selection = TextSelection.fromPosition(
                      TextPosition(offset: starter.length),
                    );
                  },
          );
        },
      ),
    );
  }

  Widget _buildPromptInput(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('ai_strategy_prompt_field'),
          controller: _promptController,
          maxLines: 2,
          minLines: 1,
          maxLength: 2000,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _isLoading ? null : _generate(),
          decoration: InputDecoration(
            hintText: 'e.g. Low-drawdown swing strategy with 3% stop loss',
            border: const OutlineInputBorder(),
            labelText: 'Describe your strategy',
            isDense: true,
            suffixIcon: _promptController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    tooltip: 'Clear prompt',
                    onPressed: _isLoading
                        ? null
                        : () {
                            _promptController.clear();
                            setState(() {
                              _selectedStarter = null;
                            });
                          },
                  )
                : null,
          ),
        ),
        const SizedBox(height: 6),
        FilledButton.icon(
          key: const Key('ai_strategy_generate_button'),
          onPressed: _isLoading ? null : () => _generate(),
          icon: const Icon(Icons.auto_awesome, size: 18),
          label: const Text('Generate & Mini-Backtest'),
        ),
      ],
    );
  }

  Widget _buildRefineStrip(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Refine',
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 34,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _refineSuggestions.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final suggestion = _refineSuggestions[index];
              return ActionChip(
                avatar: Icon(
                  Icons.tune,
                  size: 14,
                  color: theme.colorScheme.primary,
                ),
                label: Text(
                  suggestion,
                  style: theme.textTheme.labelSmall,
                ),
                visualDensity: VisualDensity.compact,
                onPressed: _isLoading
                    ? null
                    : () => _generate(
                          overridePrompt: 'Refine the strategy: $suggestion',
                          isRefine: true,
                        ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildErrorBanner(ThemeData theme, String message) {
    return Semantics(
      label: 'Error: $message',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: theme.colorScheme.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(Icons.error_outline,
                color: theme.colorScheme.onErrorContainer, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRationaleCard(ThemeData theme, String rationale) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Strategy Rationale',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 4),
            Text(rationale, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }

  Widget _buildSafetyWarningsCard(
    ThemeData theme, {
    required List<String> clampWarnings,
    required List<String> aiWarnings,
  }) {
    final allItems = [...clampWarnings, ...aiWarnings];
    final semanticText = 'RiskGuard safety adjustments: ${allItems.join(' ')}';
    return Semantics(
      container: true,
      label: semanticText,
      excludeSemantics: true,
      child: Container(
        key: const Key('ai_strategy_clamps_banner'),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.amber.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(12),
          border:
              Border.all(color: Colors.amber.shade700.withValues(alpha: 0.5)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.shield_outlined,
                  size: 18,
                  color: theme.brightness == Brightness.dark
                      ? Colors.amber.shade300
                      : Colors.amber.shade900,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    clampWarnings.isNotEmpty
                        ? 'RiskGuard Safeguards Applied'
                        : 'Strategy Notes',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            for (final warning in allItems)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Text(
                  '• $warning',
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMiniBacktestCard(
    ThemeData theme, {
    required MiniBacktestMetrics metrics,
    MiniBacktestMetrics? baseline,
    String heading = '60-Day Mini-Backtest Score Card',
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final positiveColor =
        isDark ? Colors.green.shade300 : Colors.green.shade700;
    final negativeColor = isDark ? Colors.red.shade300 : Colors.red.shade700;
    final neutralColor = theme.colorScheme.onSurfaceVariant;

    Color deltaColor(double delta) {
      if (delta.abs() < 0.05) return neutralColor;
      return delta > 0 ? positiveColor : negativeColor;
    }

    final winRateDelta = baseline != null
        ? metrics.winRatePercent - baseline.winRatePercent
        : null;
    final drawdownImprovement = baseline != null
        ? baseline.maxDrawdownPercent - metrics.maxDrawdownPercent
        : null;

    String? pfDeltaText;
    Color pfDeltaColor = neutralColor;
    if (baseline != null &&
        metrics.numberOfTrades > 0 &&
        baseline.numberOfTrades > 0) {
      if (baseline.profitFactor >= 99.9 || !baseline.profitFactor.isFinite) {
        pfDeltaText = 'vs curr: ∞';
      } else if (metrics.profitFactor >= 99.9 ||
          !metrics.profitFactor.isFinite) {
        pfDeltaText = 'vs curr: ${baseline.formattedProfitFactor}';
        pfDeltaColor = positiveColor;
      } else {
        final diff = metrics.profitFactor - baseline.profitFactor;
        pfDeltaText = _formatDelta(diff);
        pfDeltaColor = deltaColor(diff);
      }
    }

    final returnColor = metrics.totalReturnPercent > 0
        ? positiveColor
        : metrics.totalReturnPercent < 0
            ? negativeColor
            : neutralColor;

    final tiles = [
      (
        label: 'Win Rate',
        value: metrics.formattedWinRate,
        delta: winRateDelta != null
            ? _formatDelta(winRateDelta, suffix: 'pp')
            : null,
        deltaColor:
            winRateDelta != null ? deltaColor(winRateDelta) : neutralColor,
        color: metrics.winRatePercent >= 50
            ? positiveColor
            : theme.colorScheme.onSurface,
      ),
      (
        label: 'Profit Factor',
        value: metrics.formattedProfitFactor,
        delta: pfDeltaText,
        deltaColor: pfDeltaColor,
        color: metrics.profitFactor >= 1.2
            ? positiveColor
            : theme.colorScheme.onSurface,
      ),
      (
        label: 'Max Drawdown',
        value: metrics.formattedMaxDrawdown,
        delta: drawdownImprovement != null
            ? _formatDelta(drawdownImprovement, suffix: 'pp')
            : null,
        deltaColor: drawdownImprovement != null
            ? deltaColor(drawdownImprovement)
            : neutralColor,
        color: metrics.maxDrawdownPercent <= 10.0
            ? positiveColor
            : (isDark ? Colors.orange.shade300 : Colors.orange.shade800),
      ),
      (
        label: 'Trades',
        value: '${metrics.numberOfTrades}',
        delta: 'Return: ${metrics.formattedTotalReturn}',
        deltaColor: returnColor,
        color: theme.colorScheme.onSurface,
      ),
    ];

    final showLowSampleNote =
        metrics.numberOfTrades > 0 && metrics.numberOfTrades < 5;

    return Semantics(
      container: true,
      label: metrics.semanticsSummary,
      excludeSemantics: true,
      child: Card(
        key: const Key('mini_backtest_score_card'),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                heading,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                metrics.dataSourceLabel,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  final tileWidth = (constraints.maxWidth - 8) / 2;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: tiles.map((tile) {
                      return SizedBox(
                        width: tileWidth,
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerHighest
                                .withValues(alpha: 0.5),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tile.label,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tile.value,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.bold,
                                  color: tile.color,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (tile.delta != null)
                                Text(
                                  tile.delta!,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: tile.deltaColor,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
              if (showLowSampleNote) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(
                      Icons.info_outline,
                      size: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Low sample size (${metrics.numberOfTrades} ${metrics.numberOfTrades == 1 ? 'trade' : 'trades'}) — results may not be representative.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDiffCard(
    ThemeData theme,
    List<({String label, String value})> rows,
  ) {
    final semanticLabel = rows.isEmpty
        ? 'Parameter diff card: No parameter changes suggested.'
        : 'Parameter diff card with ${rows.length} changes: '
            '${rows.map((r) => '${r.label} ${r.value}').join('. ')}';

    return Semantics(
      container: true,
      label: semanticLabel,
      excludeSemantics: true,
      child: Card(
        key: const Key('ai_strategy_diff_card'),
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Parameter Changes',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (rows.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${rows.length} ${rows.length == 1 ? 'change' : 'changes'}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (rows.isEmpty)
                Text(
                  'No parameter changes suggested.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else
                ...rows.asMap().entries.map((item) {
                  final index = item.key;
                  final row = item.value;
                  return Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      border: index < rows.length - 1
                          ? Border(
                              bottom: BorderSide(
                                color: theme.colorScheme.outlineVariant
                                    .withValues(alpha: 0.45),
                              ),
                            )
                          : null,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          flex: 5,
                          child: Text(
                            row.label,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 5,
                          child: Text(
                            row.value,
                            textAlign: TextAlign.end,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
    );
  }

  List<({String label, String value})> _formatDiffRows(
    String key,
    String rawValue,
  ) {
    if (key == 'Enabled Indicators') {
      final results = <({String label, String value})>[];
      for (final line in rawValue.split('\n')) {
        final trimmed = line.trim();
        if (trimmed.isEmpty) continue;
        final parts = trimmed.split(':');
        if (parts.length == 2) {
          final idKey = parts[0].trim();
          final displayName = _indicatorDisplayNames[idKey] ?? idKey;
          final transition = parts[1].trim().split('->');
          if (transition.length == 2) {
            final fromLabel = _formatScalarValue(key, transition[0].trim());
            final toLabel = _formatScalarValue(key, transition[1].trim());
            results.add((label: displayName, value: '$fromLabel → $toLabel'));
            continue;
          }
        }
        results.add((label: key, value: trimmed.replaceAll('->', '→')));
      }
      return results;
    }

    final fromMatch = RegExp(r'From:\s*(.+?)(?:\n|$)').firstMatch(rawValue);
    final toMatch = RegExp(r'To:\s*(.+?)(?:\n|$)').firstMatch(rawValue);
    if (fromMatch != null && toMatch != null) {
      final fromFormatted = _formatScalarValue(key, fromMatch.group(1)!.trim());
      final toFormatted = _formatScalarValue(key, toMatch.group(1)!.trim());
      return [(label: key, value: '$fromFormatted → $toFormatted')];
    }

    return [
      (
        label: key,
        value: rawValue.replaceAll('\n', ' • ').replaceAll('->', '→'),
      )
    ];
  }

  String _formatScalarValue(String fieldKey, String raw) {
    final lower = raw.toLowerCase();
    if (lower == 'true') return 'On';
    if (lower == 'false') return 'Off';

    final numeric = double.tryParse(raw);
    if (numeric != null) {
      if (_percentRatioFields.contains(fieldKey)) {
        final pct = numeric * 100;
        return '${_trimTrailingZero(pct)}%';
      }
      if (fieldKey.endsWith('%')) {
        return '${_trimTrailingZero(numeric)}%';
      }
      return _trimTrailingZero(numeric);
    }
    return raw;
  }

  String _trimTrailingZero(double value) {
    if ((value - value.roundToDouble()).abs() < 1e-6) {
      return value.round().toString();
    }
    return value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  }

  Widget _buildStickyApplyBar(ThemeData theme, int changeCount) {
    final label = changeCount > 0
        ? 'Apply $changeCount ${changeCount == 1 ? 'Change' : 'Changes'}'
        : 'Apply Strategy Config';

    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              key: const Key('ai_strategy_apply_button'),
              onPressed: _applySuggestion,
              icon: const Icon(Icons.check_circle_outline, size: 18),
              label: Text(label),
            ),
            const SizedBox(height: 4),
            Text(
              'RiskGuard clamps apply automatically before saving.',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDelta(double delta, {String suffix = ''}) {
    final sign = delta >= 0 ? '+' : '';
    return 'vs curr: $sign${delta.toStringAsFixed(1)}$suffix';
  }
}
