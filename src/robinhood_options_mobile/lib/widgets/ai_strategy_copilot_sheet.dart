import 'package:material_ui/material_ui.dart';
import 'package:robinhood_options_mobile/model/trade_strategy_config.dart';
import 'package:robinhood_options_mobile/services/generative_service.dart';
import 'package:robinhood_options_mobile/services/mini_backtest_service.dart';

/// Callback signature for generating a RiskGuard-clamped strategy suggestion.
typedef StrategyCopilotGenerator = Future<StrategyCopilotResult> Function({
  required String prompt,
  required TradeStrategyConfig currentConfig,
});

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
  ];

  final TextEditingController _promptController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;
  StrategyCopilotResult? _result;
  MiniBacktestMetrics? _baselineMetrics;
  MiniBacktestMetrics? _suggestedMetrics;

  @override
  void initState() {
    super.initState();
    _baselineMetrics = MiniBacktestService.runMiniBacktest(
      widget.currentConfig,
      bars: widget.backtestBars,
    );
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty) {
      setState(() {
        _errorMessage = 'Describe the strategy you want to build.';
      });
      return;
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

      final rawResult = await generator(
        prompt: prompt,
        currentConfig: widget.currentConfig,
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
    final diffs = _result != null
        ? _result!.config.getDifferences(widget.currentConfig)
        : const <String, String>{};

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.9,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildHeader(theme),
              const SizedBox(height: 12),
              _buildPromptStarters(theme),
              const SizedBox(height: 12),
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
                if (_result!.rationale.isNotEmpty) ...[
                  _buildRationaleCard(theme, _result!.rationale),
                  const SizedBox(height: 12),
                ],
                if (_result!.hasClamps || _result!.warnings.isNotEmpty) ...[
                  _buildSafetyWarningsCard(
                    theme,
                    clampWarnings: _result!.clampWarnings,
                    aiWarnings: _result!.warnings,
                  ),
                  const SizedBox(height: 12),
                ],
                if (_suggestedMetrics != null) ...[
                  _buildMiniBacktestCard(
                    theme,
                    metrics: _suggestedMetrics!,
                    baseline: _baselineMetrics,
                  ),
                  const SizedBox(height: 12),
                ],
                _buildDiffCard(theme, diffs),
                const SizedBox(height: 16),
                _buildApplyBar(theme),
              ],
              if (_result == null &&
                  !_isLoading &&
                  _baselineMetrics != null) ...[
                const SizedBox(height: 16),
                _buildMiniBacktestCard(
                  theme,
                  metrics: _baselineMetrics!,
                  baseline: null,
                  heading: 'Current Strategy (60d S&P 500 Baseline)',
                ),
              ],
            ],
          ),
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
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _promptStarters.map((starter) {
        return ActionChip(
          label: Text(
            starter,
            style: theme.textTheme.labelSmall,
          ),
          onPressed: _isLoading
              ? null
              : () {
                  _promptController.text = starter;
                  _promptController.selection = TextSelection.fromPosition(
                    TextPosition(offset: starter.length),
                  );
                },
        );
      }).toList(),
    );
  }

  Widget _buildPromptInput(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('ai_strategy_prompt_field'),
          controller: _promptController,
          maxLines: 3,
          minLines: 2,
          maxLength: 2000,
          textInputAction: TextInputAction.send,
          onSubmitted: (_) => _isLoading ? null : _generate(),
          decoration: const InputDecoration(
            hintText:
                'e.g. Build a low-drawdown swing strategy with 3% stop loss and trailing stops',
            border: OutlineInputBorder(),
            labelText: 'Describe your strategy',
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          key: const Key('ai_strategy_generate_button'),
          onPressed: _isLoading ? null : _generate,
          icon: const Icon(Icons.auto_awesome, size: 18),
          label: const Text('Generate & Mini-Backtest'),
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
    final tiles = [
      (
        label: 'Win Rate',
        value: metrics.formattedWinRate,
        delta: baseline != null
            ? _formatDelta(metrics.winRatePercent - baseline.winRatePercent,
                suffix: 'pp')
            : null,
        color: metrics.winRatePercent >= 50
            ? Colors.green.shade700
            : theme.colorScheme.onSurface,
      ),
      (
        label: 'Profit Factor',
        value: metrics.formattedProfitFactor,
        delta: (baseline != null &&
                metrics.numberOfTrades > 0 &&
                baseline.numberOfTrades > 0)
            ? ((baseline.profitFactor >= 99.9 ||
                    !baseline.profitFactor.isFinite)
                ? 'vs curr: ∞'
                : (metrics.profitFactor >= 99.9 ||
                        !metrics.profitFactor.isFinite)
                    ? 'vs curr: ${baseline.formattedProfitFactor}'
                    : _formatDelta(
                        metrics.profitFactor - baseline.profitFactor))
            : null,
        color: metrics.profitFactor >= 1.2
            ? Colors.green.shade700
            : theme.colorScheme.onSurface,
      ),
      (
        label: 'Max Drawdown',
        value: metrics.formattedMaxDrawdown,
        delta: baseline != null
            ? _formatDelta(
                baseline.maxDrawdownPercent - metrics.maxDrawdownPercent,
                suffix: 'pp',
              )
            : null,
        color: metrics.maxDrawdownPercent <= 10.0
            ? Colors.green.shade700
            : Colors.orange.shade800,
      ),
      (
        label: 'Trades',
        value: '${metrics.numberOfTrades}',
        delta: metrics.formattedTotalReturn,
        color: theme.colorScheme.onSurface,
      ),
    ];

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
                                    color: theme.colorScheme.onSurfaceVariant,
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDiffCard(ThemeData theme, Map<String, String> diffs) {
    final semanticLabel = diffs.isEmpty
        ? 'Parameter diff card: No parameter changes suggested.'
        : 'Parameter diff card with ${diffs.length} changes: '
            '${diffs.entries.map((e) => '${e.key} ${e.value.replaceAll('\n', ' ')}').join('. ')}';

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
              Text(
                'Parameter Diff vs. Current Config',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              if (diffs.isEmpty)
                Text(
                  'No parameter changes suggested.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                )
              else
                ...diffs.entries.map((entry) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.key,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          entry.value.replaceAll('\n', '  •  '),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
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

  Widget _buildApplyBar(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          key: const Key('ai_strategy_apply_button'),
          onPressed: _applySuggestion,
          icon: const Icon(Icons.check_circle_outline, size: 18),
          label: const Text('Apply Strategy Config'),
        ),
        const SizedBox(height: 6),
        Text(
          'AI suggestions are clamped by RiskGuard and only take effect when you tap Apply.',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  String _formatDelta(double delta, {String suffix = ''}) {
    final sign = delta >= 0 ? '+' : '';
    return 'vs curr: $sign${delta.toStringAsFixed(1)}$suffix';
  }
}
