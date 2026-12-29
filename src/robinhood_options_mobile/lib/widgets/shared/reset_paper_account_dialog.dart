import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:robinhood_options_mobile/model/paper_trading_store.dart';

const List<double> _kCapitalPresets = [25000, 50000, 100000, 250000];
const double _kMaxInitialCapital = 100000000;

/// Displays a confirmation dialog to reset the paper trading account with a
/// configurable starting capital balance.
///
/// Returns `true` if the account was reset, or `false` if cancelled/failed.
Future<bool> showResetPaperAccountDialog(
  BuildContext context, {
  PaperTradingStore? store,
}) async {
  PaperTradingStore? paperStore = store;
  if (paperStore == null) {
    try {
      paperStore = Provider.of<PaperTradingStore>(context, listen: false);
    } catch (_) {
      return false;
    }
  }

  final currentCapital =
      paperStore.initialCapital > 0 ? paperStore.initialCapital : 100000.0;
  final positionCount = paperStore.positions.length +
      paperStore.optionPositions.length +
      paperStore.futuresPositions.length;
  final pendingCount = paperStore.pendingOrders.length;

  final capitalAmount = await showDialog<double>(
    context: context,
    builder: (dialogContext) => _ResetPaperAccountDialog(
      initialCapital: currentCapital,
      positionCount: positionCount,
      pendingCount: pendingCount,
    ),
  );

  if (capitalAmount == null || !context.mounted) return false;

  final currencyFmt = NumberFormat.simpleCurrency(decimalDigits: 0);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final errorColor = Theme.of(context).colorScheme.error;
  try {
    await paperStore.resetAccount(initialCapital: capitalAmount);
    messenger?.showSnackBar(
      SnackBar(
        content: Text(
          'Paper account reset to ${currencyFmt.format(capitalAmount)}.',
        ),
      ),
    );
    return true;
  } catch (e) {
    messenger?.showSnackBar(
      SnackBar(
        content: Text('Failed to reset paper account: $e'),
        backgroundColor: errorColor,
      ),
    );
    return false;
  }
}

class _ResetPaperAccountDialog extends StatefulWidget {
  final double initialCapital;
  final int positionCount;
  final int pendingCount;

  const _ResetPaperAccountDialog({
    required this.initialCapital,
    required this.positionCount,
    required this.pendingCount,
  });

  @override
  State<_ResetPaperAccountDialog> createState() =>
      _ResetPaperAccountDialogState();
}

class _ResetPaperAccountDialogState extends State<_ResetPaperAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;
  double? _selectedPreset;

  static final _currencyFmt = NumberFormat.simpleCurrency(decimalDigits: 0);
  static final _inputWholeFmt = NumberFormat('#,##0', 'en_US');
  static final _inputDecimalFmt = NumberFormat('#,##0.00', 'en_US');

  String _formatCapital(double amount) => amount == amount.roundToDouble()
      ? _inputWholeFmt.format(amount)
      : _inputDecimalFmt.format(amount);

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCapital;
    _selectedPreset = _kCapitalPresets.contains(initial) ? initial : null;
    _controller = TextEditingController(text: _formatCapital(initial));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double? _parseAmount(String? raw) {
    if (raw == null) return null;
    final cleaned = raw.replaceAll(RegExp(r'[\$,\s]'), '');
    if (cleaned.isEmpty) return null;
    final value = double.tryParse(cleaned);
    if (value == null || !value.isFinite) return null;
    return value;
  }

  void _selectPreset(double amount) {
    setState(() {
      _selectedPreset = amount;
      _controller.text = _formatCapital(amount);
    });
    _formKey.currentState?.validate();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = _parseAmount(_controller.text);
    if (amount == null) return;
    Navigator.of(context).pop(amount);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final summaryParts = <String>[];
    if (widget.positionCount > 0) {
      summaryParts.add(
        '${widget.positionCount} open position${widget.positionCount == 1 ? '' : 's'}',
      );
    }
    if (widget.pendingCount > 0) {
      summaryParts.add(
        '${widget.pendingCount} working order${widget.pendingCount == 1 ? '' : 's'}',
      );
    }

    return AlertDialog(
      title: const Text('Reset paper account?'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                summaryParts.isEmpty
                    ? 'This will clear your paper trade history and equity curve, and reset cash to the starting capital below. Live accounts are not affected.'
                    : 'This will permanently clear ${summaryParts.join(' and ')}, plus your paper trade history and equity curve. Live accounts are not affected.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              TextFormField(
                key: const ValueKey('resetPaperCapitalInput'),
                controller: _controller,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Starting capital',
                  prefixText: '\$',
                  border: OutlineInputBorder(),
                ),
                onChanged: (value) {
                  final parsed = _parseAmount(value);
                  setState(() {
                    _selectedPreset =
                        parsed != null && _kCapitalPresets.contains(parsed)
                            ? parsed
                            : null;
                  });
                },
                validator: (value) {
                  final parsed = _parseAmount(value);
                  if (parsed == null || parsed <= 0) {
                    return 'Enter a positive starting capital amount.';
                  }
                  if (parsed > _kMaxInitialCapital) {
                    return 'Maximum starting capital is ${_currencyFmt.format(_kMaxInitialCapital)}.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _kCapitalPresets.map((preset) {
                  final label = '\$${(preset / 1000).toStringAsFixed(0)}k';
                  return ChoiceChip(
                    key: ValueKey('resetPaperPreset_${preset.toInt()}'),
                    label: Text(label),
                    selected: _selectedPreset == preset,
                    onSelected: (_) => _selectPreset(preset),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('confirmResetPaperAccountButton'),
          style: FilledButton.styleFrom(
            backgroundColor: colorScheme.error,
            foregroundColor: colorScheme.onError,
          ),
          onPressed: _submit,
          child: const Text('Reset account'),
        ),
      ],
    );
  }
}
