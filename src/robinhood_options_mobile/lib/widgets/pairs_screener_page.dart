import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/agentic_trading_provider.dart';
import 'package:robinhood_options_mobile/model/instrument_position_store.dart';
import 'package:robinhood_options_mobile/widgets/shared/pairs_cointegration_monitor_widget.dart';

/// Full-screen screener for cointegrated sector pairs and market-neutral
/// statistical arbitrage Z-score dislocations.
class PairsScreenerPage extends StatelessWidget {
  final String? initialSymbol;

  const PairsScreenerPage({
    super.key,
    this.initialSymbol,
  });

  @override
  Widget build(BuildContext context) {
    Set<String> heldSymbols = const {};
    try {
      heldSymbols = Provider.of<InstrumentPositionStore>(context, listen: false)
          .items
          .map((p) => p.instrumentObj?.symbol ?? '')
          .where((s) => s.isNotEmpty)
          .toSet();
    } catch (_) {
      heldSymbols = const {};
    }
    var isPaperMode = true;
    try {
      isPaperMode = Provider.of<AgenticTradingProvider>(context, listen: false)
          .config
          .paperTradingMode;
    } catch (_) {
      isPaperMode = true;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Pairs Screener'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Market-neutral cointegrated sector pairs evaluated with rolling '
            'Engle-Granger OLS, ADF stationarity, and OU half-life.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 12),
          PairsCointegrationMonitorWidget(
            isPaperMode: isPaperMode,
            heldSymbols: heldSymbols,
            initialSymbolFilter: initialSymbol,
          ),
        ],
      ),
    );
  }
}
