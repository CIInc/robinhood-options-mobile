import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../model/custom_alert.dart';
import '../model/quote.dart';
import '../services/custom_alert_service.dart';
import '../services/yahoo_service.dart';
import 'shared/alert_template_picker_sheet.dart';

class CustomAlertsWidget extends StatefulWidget {
  final String? initialSymbol;

  const CustomAlertsWidget({super.key, this.initialSymbol});

  static Icon buildIcon(AlertType type) =>
      _CustomAlertsWidgetState.buildIcon(type);

  static Future<CustomAlert?> showAlertEditor(
    BuildContext context, {
    CustomAlert? alert,
    String? initialSymbol,
    String? userId,
  }) =>
      _CustomAlertsWidgetState.showAlertEditor(
        context,
        alert: alert,
        initialSymbol: initialSymbol,
        userId: userId,
      );

  @override
  State<CustomAlertsWidget> createState() => _CustomAlertsWidgetState();
}

class _CustomAlertsWidgetState extends State<CustomAlertsWidget> {
  final CustomAlertService _service = CustomAlertService();
  final FirebaseAuth _auth = FirebaseAuth.instance;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.initialSymbol != null
            ? '${widget.initialSymbol} Alerts'
            : 'Custom Alerts'),
        actions: [
          IconButton(
            icon: const Icon(Icons.auto_awesome_outlined),
            tooltip: 'Alert Preset Templates',
            onPressed: () => _openTemplatePicker(context),
          ),
        ],
      ),
      body: StreamBuilder<List<CustomAlert>>(
        stream: _service.getAlerts(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final alerts = snapshot.data!;
          final filteredAlerts = widget.initialSymbol != null
              ? alerts
                  .where((a) =>
                      a.symbol.toUpperCase() ==
                      widget.initialSymbol!.toUpperCase())
                  .toList()
              : alerts;

          if (filteredAlerts.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.notifications_off,
                      size: 64, color: Colors.grey),
                  const SizedBox(height: 16),
                  Text(
                    widget.initialSymbol != null
                        ? 'No alerts for ${widget.initialSymbol}'
                        : 'No custom alerts',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: () => _showAlertEditor(context, null),
                    icon: const Icon(Icons.add_alert),
                    label: const Text('Create Alert'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () => _openTemplatePicker(context),
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('Browse Preset Templates'),
                  ),
                ],
              ),
            );
          }

          return ListView.builder(
            itemCount: filteredAlerts.length,
            itemBuilder: (context, index) {
              final alert = filteredAlerts[index];
              final currencyFormatter = NumberFormat.simpleCurrency();
              final numberFormatter = NumberFormat.decimalPattern();

              final isMultiRule = alert.rules.length > 1;
              String valueText;
              if (isMultiRule) {
                valueText =
                    '${alert.rules.length} rules (${alert.logic == AlertLogic.all ? "ALL" : "ANY"})';
              } else if (alert.type == AlertType.price) {
                valueText = currencyFormatter.format(alert.value);
              } else if (alert.type == AlertType.moving_average) {
                valueText =
                    'SMA(${alert.period}): ${currencyFormatter.format(alert.value)}';
              } else if (alert.type == AlertType.rsi) {
                valueText =
                    'RSI(${alert.period}): ${numberFormatter.format(alert.value)}';
              } else if (alert.type == AlertType.gex) {
                valueText = (alert.condition == AlertCondition.above ||
                        alert.condition == AlertCondition.below)
                    ? '\$${alert.value}M GEX'
                    : alert.condition.name.replaceAll('_', ' ').toUpperCase();
              } else if (alert.type == AlertType.gamma_squeeze) {
                valueText = alert.condition == AlertCondition.spike
                    ? '${alert.value.toStringAsFixed(0)} cpm'
                    : '${alert.value.toStringAsFixed(0)}% Squeeze Prob';
              } else if (alert.type == AlertType.dynamic_threshold) {
                valueText = '${alert.value}x ATR';
              } else {
                valueText = numberFormatter.format(alert.value);
              }

              return Dismissible(
                key: Key(alert.id),
                background: Container(
                  color: Colors.red,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 20),
                  child: const Icon(Icons.delete, color: Colors.white),
                ),
                confirmDismiss: (direction) async {
                  return await showDialog(
                    context: context,
                    builder: (BuildContext context) {
                      return AlertDialog(
                        title: const Text("Confirm"),
                        content: const Text(
                            "Are you sure you want to delete this alert?"),
                        actions: <Widget>[
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(false),
                            child: const Text("Cancel"),
                          ),
                          TextButton(
                            onPressed: () => Navigator.of(context).pop(true),
                            child: const Text("Delete",
                                style: TextStyle(color: Colors.red)),
                          ),
                        ],
                      );
                    },
                  );
                },
                onDismissed: (_) {
                  _service.deleteAlert(alert.id);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Alert deleted')),
                  );
                },
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    child: CustomAlertsWidget.buildIcon(alert.type),
                  ),
                  title: RichText(
                    text: TextSpan(
                      style: DefaultTextStyle.of(context).style,
                      children: [
                        TextSpan(
                          text: '${alert.symbol} ',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        if (!isMultiRule)
                          TextSpan(
                            text:
                                '${alert.condition.name.replaceAll('_', ' ').toUpperCase()} ',
                            style: TextStyle(
                                color: Theme.of(context).colorScheme.secondary),
                          ),
                        TextSpan(
                          text: valueText,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (isMultiRule)
                        Padding(
                          padding: const EdgeInsets.only(top: 2, bottom: 2),
                          child: Text(
                            alert.rules
                                .map((r) =>
                                    '${r.type.name.replaceAll('_', ' ').toUpperCase()} ${r.condition.name.replaceAll('_', ' ')} ${r.type == AlertType.price ? currencyFormatter.format(r.value) : (r.type == AlertType.volatility || r.condition == AlertCondition.percent_change || r.condition == AlertCondition.spike || r.condition == AlertCondition.drop ? '${r.value}%' : r.value)}')
                                .join(' • '),
                            style: Theme.of(context).textTheme.bodySmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      Text(
                        alert.lastTriggered != null
                            ? 'Last triggered: ${DateFormat.yMMMd().add_jm().format(alert.lastTriggered!)}'
                            : 'Never triggered',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${alert.priority.toUpperCase()} • Sound: ${alert.sound} • ${alert.channels.map((c) => c.toUpperCase()).join(', ')}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: Theme.of(context).colorScheme.outline,
                            ),
                      ),
                    ],
                  ),
                  trailing: Switch(
                    value: alert.active,
                    onChanged: (val) {
                      _service.updateAlert(CustomAlert(
                          id: alert.id,
                          userId: alert.userId,
                          symbol: alert.symbol,
                          type: alert.type,
                          condition: alert.condition,
                          value: alert.value,
                          period: alert.period,
                          logic: alert.logic,
                          rules: alert.rules,
                          active: val,
                          lastTriggered: alert.lastTriggered,
                          createdAt: alert.createdAt,
                          deviceToken: alert.deviceToken,
                          priority: alert.priority,
                          sound: alert.sound,
                          channels: alert.channels,
                          cooldownMinutes: alert.cooldownMinutes));
                    },
                  ),
                  onTap: () => _showAlertEditor(context, alert),
                ),
              );
            },
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAlertEditor(context, null),
        child: const Icon(Icons.add),
      ),
    );
  }

  static Icon buildIcon(AlertType type) {
    switch (type) {
      case AlertType.price:
        return const Icon(Icons.attach_money);
      case AlertType.volume:
        return const Icon(Icons.bar_chart);
      case AlertType.volatility:
        return const Icon(Icons.show_chart);
      case AlertType.moving_average:
        return const Icon(Icons.trending_up);
      case AlertType.rsi:
        return const Icon(Icons.speed);
      case AlertType.gex:
        return const Icon(Icons.layers);
      case AlertType.gamma_squeeze:
        return const Icon(Icons.radar_rounded);
      case AlertType.dynamic_threshold:
        return const Icon(Icons.auto_graph);
      case AlertType.unusual_activity:
        return const Icon(Icons.flash_on);
      case AlertType.sec_filing:
        return const Icon(Icons.account_balance_outlined);
      default:
        return const Icon(Icons.notifications);
    }
  }

  static Future<CustomAlert?> showAlertEditor(
    BuildContext context, {
    CustomAlert? alert,
    String? initialSymbol,
    String? userId,
  }) async {
    String? resolvedUserId = userId;
    if (resolvedUserId == null) {
      try {
        resolvedUserId = FirebaseAuth.instance.currentUser?.uid;
      } catch (_) {}
    }
    return Navigator.of(context).push<CustomAlert>(
      MaterialPageRoute(
        builder: (context) => AlertEditorPage(
          alert: alert,
          initialSymbol: initialSymbol,
          userId: resolvedUserId,
        ),
      ),
    );
  }

  Future<void> _openTemplatePicker(BuildContext context) async {
    final template = await showAlertTemplatePickerSheet(
      context,
      symbol: widget.initialSymbol,
    );
    if (template == null || !context.mounted) return;
    final hydrated = template.toCustomAlert(
      userId: _auth.currentUser?.uid ?? '',
      symbol: widget.initialSymbol ?? '',
    );
    final result = await showAlertEditor(
      context,
      alert: hydrated,
      initialSymbol: widget.initialSymbol,
      userId: _auth.currentUser?.uid,
    );
    if (result != null && context.mounted) {
      _service.createAlert(result);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Alert created')));
    }
  }

  void _showAlertEditor(BuildContext context, CustomAlert? alert) async {
    final result = await showAlertEditor(
      context,
      alert: alert,
      initialSymbol: widget.initialSymbol,
      userId: _auth.currentUser?.uid,
    );

    if (result != null && context.mounted) {
      if (alert != null) {
        _service.updateAlert(result);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Alert updated')));
      } else {
        _service.createAlert(result);
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Alert created')));
      }
    }
  }
}

typedef AlertEditorDialog = AlertEditorPage;

class AlertEditorPage extends StatefulWidget {
  final CustomAlert? alert;
  final String? initialSymbol;
  final String? userId;
  final YahooService? yahooService;

  const AlertEditorPage({
    super.key,
    this.alert,
    this.initialSymbol,
    this.userId,
    this.yahooService,
  });

  @override
  State<AlertEditorPage> createState() => _AlertEditorPageState();
}

class _RuleEditState {
  AlertType type;
  AlertCondition condition;
  late final TextEditingController valueController;
  late final TextEditingController periodController;

  _RuleEditState({
    required this.type,
    required this.condition,
    double value = 0.0,
    int period = 14,
    bool isNew = false,
  }) {
    valueController = TextEditingController(
      text: (value == 0.0 && isNew)
          ? ''
          : (value == value.roundToDouble() && value != 0
              ? value.toInt().toString()
              : (value == 0.0 ? '' : value.toString())),
    );
    periodController = TextEditingController(text: period.toString());
  }

  void dispose() {
    valueController.dispose();
    periodController.dispose();
  }

  double get value => double.tryParse(valueController.text) ?? 0.0;
  int get period => int.tryParse(periodController.text) ?? 14;

  SmartAlertRule toRule() {
    return SmartAlertRule(
      type: type,
      condition: condition,
      value: value,
      period: (type == AlertType.moving_average || type == AlertType.rsi)
          ? period
          : null,
    );
  }
}

class _AlertEditorPageState extends State<AlertEditorPage> {
  final _formKey = GlobalKey<FormState>();
  late String _symbol;
  late AlertLogic _logic;
  late List<_RuleEditState> _rules;
  int _templateRevision = 0;
  late TextEditingController _symbolController;
  late String _priority;
  late String _sound;
  late int _cooldownMinutes;
  late List<String> _channels;

  late final YahooService _yahooService = widget.yahooService ?? YahooService();
  Quote? _currentQuote;
  bool _isLoadingQuote = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final alert = widget.alert;
    _symbol = alert?.symbol ?? widget.initialSymbol ?? '';
    _logic = alert?.logic ?? AlertLogic.all;
    _symbolController = TextEditingController(text: _symbol);
    _priority = alert?.priority ?? 'high';
    _sound = alert?.sound ?? 'default';
    _cooldownMinutes = alert?.cooldownMinutes ?? 60;
    _channels = List<String>.from(alert?.channels.isNotEmpty == true
        ? alert!.channels
        : const ['push', 'in_app']);

    if (alert != null && alert.rules.isNotEmpty) {
      _rules = alert.rules
          .map((r) => _RuleEditState(
                type: r.type,
                condition: r.condition,
                value: r.value,
                period: r.period ?? 14,
              ))
          .toList();
    } else if (alert != null) {
      _rules = [
        _RuleEditState(
          type: alert.type,
          condition: alert.condition,
          value: alert.value,
          period: alert.period ?? 14,
        ),
      ];
    } else {
      _rules = [
        _RuleEditState(
          type: AlertType.price,
          condition: AlertCondition.above,
          value: 0.0,
          period: 14,
          isNew: true,
        ),
      ];
    }

    if (_symbol.isNotEmpty) {
      _fetchQuote(_symbol);
    }
  }

  @override
  void dispose() {
    _symbolController.dispose();
    for (final rule in _rules) {
      rule.dispose();
    }
    super.dispose();
  }

  Future<void> _fetchQuote(String symbol) async {
    if (symbol.isEmpty) return;
    setState(() => _isLoadingQuote = true);
    try {
      final quote = await _yahooService.getQuote(symbol);
      if (mounted) {
        setState(() {
          _currentQuote = quote;
        });
      }
    } catch (e) {
      debugPrint('Error fetching quote: $e');
    } finally {
      if (mounted) setState(() => _isLoadingQuote = false);
    }
  }

  void _addRule() {
    setState(() {
      _rules.add(_RuleEditState(
        type: AlertType.price,
        condition: AlertCondition.above,
        value: 0.0,
        period: 14,
        isNew: true,
      ));
    });
  }

  void _removeRule(int index) {
    if (_rules.length > 1) {
      setState(() {
        final removed = _rules.removeAt(index);
        removed.dispose();
      });
    }
  }

  void _useCurrentPrice(_RuleEditState rule) {
    if (_currentQuote?.lastTradePrice != null) {
      setState(() {
        rule.valueController.text = _currentQuote!.lastTradePrice!.toString();
      });
    }
  }

  List<AlertCondition> _getConditionsForType(AlertType type) {
    switch (type) {
      case AlertType.price:
        return [
          AlertCondition.above,
          AlertCondition.below,
          AlertCondition.percent_change,
        ];
      case AlertType.volume:
      case AlertType.unusual_activity:
        return [
          AlertCondition.above,
          AlertCondition.below,
          AlertCondition.spike,
          AlertCondition.drop,
          AlertCondition.percent_change,
          AlertCondition.unusual_volume,
          AlertCondition.volume_spike,
          AlertCondition.unusual_options_volume,
          AlertCondition.price_spike,
          AlertCondition.price_drop,
        ];
      case AlertType.volatility:
        return [
          AlertCondition.above,
          AlertCondition.spike,
          AlertCondition.percent_change,
        ];
      case AlertType.moving_average:
      case AlertType.rsi:
        return [
          AlertCondition.above,
          AlertCondition.below,
        ];
      case AlertType.gex:
        return [
          AlertCondition.above,
          AlertCondition.below,
          AlertCondition.above_call_wall,
          AlertCondition.below_put_wall,
          AlertCondition.above_gamma_flip,
          AlertCondition.below_gamma_flip,
        ];
      case AlertType.gamma_squeeze:
        return [
          AlertCondition.above,
          AlertCondition.spike,
          AlertCondition.above_gamma_flip,
          AlertCondition.below_gamma_flip,
        ];
      case AlertType.dynamic_threshold:
        return [
          AlertCondition.above_band,
          AlertCondition.below_band,
          AlertCondition.spike,
        ];
      case AlertType.sec_filing:
        return [
          AlertCondition.sec_form4_insider_buy,
          AlertCondition.sec_form4_insider_sell,
          AlertCondition.sec_8k_material_event,
          AlertCondition.sec_13f_institutional,
          AlertCondition.sec_10k_10q_filing,
        ];
      default:
        return AlertCondition.values;
    }
  }

  InputDecoration _getValueDecoration(_RuleEditState rule) {
    String? suffixText;
    String? prefixText;
    if (rule.type == AlertType.price || rule.type == AlertType.moving_average) {
      prefixText = '\$';
    } else if (rule.type == AlertType.gex &&
        (rule.condition == AlertCondition.above ||
            rule.condition == AlertCondition.below)) {
      prefixText = '\$';
      suffixText = 'M Net GEX';
    } else if (rule.type == AlertType.gamma_squeeze) {
      if (rule.condition == AlertCondition.spike) {
        suffixText = 'cpm';
      } else {
        suffixText = '% Prob';
      }
    } else if (rule.type == AlertType.dynamic_threshold) {
      suffixText = 'x ATR';
    } else if (rule.type == AlertType.volatility ||
        rule.condition == AlertCondition.percent_change ||
        rule.condition == AlertCondition.spike ||
        rule.condition == AlertCondition.drop) {
      suffixText = '%';
    }
    return InputDecoration(
      labelText: 'Value',
      prefixText: prefixText,
      suffixText: suffixText,
    );
  }

  Widget _buildRuleCard(BuildContext context, int index, _RuleEditState rule) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Rule ${index + 1}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              if (_rules.length > 1)
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                  tooltip: 'Remove rule',
                  onPressed: () => _removeRule(index),
                ),
            ],
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<AlertType>(
            key: ValueKey('rule_type_${_templateRevision}_$index'),
            initialValue: rule.type,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Type'),
            items: AlertType.values
                .map((t) => DropdownMenuItem(
                      value: t,
                      child: Text(
                        t.name.toUpperCase(),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ))
                .toList(),
            onChanged: (val) {
              if (val != null) {
                setState(() {
                  rule.type = val;
                  final validConditions = _getConditionsForType(rule.type);
                  if (!validConditions.contains(rule.condition)) {
                    rule.condition = validConditions.first;
                  }
                });
              }
            },
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<AlertCondition>(
            key: ValueKey(
              'rule_cond_${_templateRevision}_${index}_${rule.type.name}',
            ),
            initialValue: rule.condition,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Condition'),
            items: _getConditionsForType(rule.type)
                .map((c) => DropdownMenuItem(
                      value: c,
                      child: Text(
                        c.name.replaceAll('_', ' ').toUpperCase(),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ))
                .toList(),
            onChanged: (val) {
              if (val != null) setState(() => rule.condition = val);
            },
          ),
          if (rule.type == AlertType.moving_average ||
              rule.type == AlertType.rsi) ...[
            const SizedBox(height: 12),
            TextFormField(
              controller: rule.periodController,
              decoration: const InputDecoration(labelText: 'Period'),
              keyboardType: TextInputType.number,
              validator: (val) {
                if (val == null || val.isEmpty) return 'Required';
                final numVal = int.tryParse(val);
                if (numVal == null) return 'Invalid number';
                if (numVal <= 0) return 'Must be positive';
                return null;
              },
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextFormField(
                  controller: rule.valueController,
                  decoration: _getValueDecoration(rule),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  validator: (val) {
                    if (val == null || val.trim().isEmpty) return 'Required';
                    final numVal = double.tryParse(val.trim());
                    if (numVal == null || !numVal.isFinite) {
                      return 'Invalid number';
                    }
                    if (numVal < 0) return 'Must be non-negative';
                    return null;
                  },
                ),
              ),
              if (rule.type == AlertType.price &&
                  _currentQuote?.lastTradePrice != null) ...[
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => _useCurrentPrice(rule),
                  child: const Text('Use Current'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _submitAlert() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;
    final userId = widget.userId;
    _symbol = _symbolController.text.trim().toUpperCase();

    if (userId != null && _symbol.isNotEmpty && _rules.isNotEmpty) {
      setState(() {
        _isSaving = true;
      });
      try {
        String? token = widget.alert?.deviceToken;
        if (token == null) {
          try {
            token = await FirebaseMessaging.instance.getToken();
          } catch (e) {
            debugPrint('Error getting FCM token: $e');
          }
        }

        final smartRules = _rules.map((r) => r.toRule()).toList();
        final primaryRule = smartRules.first;

        final newAlert = CustomAlert(
          id: widget.alert?.id ?? '',
          userId: userId,
          symbol: _symbol,
          type: primaryRule.type,
          condition: primaryRule.condition,
          value: primaryRule.value,
          period: primaryRule.period,
          logic: _logic,
          rules: smartRules,
          active: widget.alert?.active ?? true,
          lastTriggered: widget.alert?.lastTriggered,
          createdAt: widget.alert?.createdAt ?? DateTime.now(),
          deviceToken: token,
          priority: _priority,
          sound: _sound,
          channels: _channels,
          cooldownMinutes: _cooldownMinutes,
        );
        if (mounted) Navigator.pop(context, newAlert);
      } finally {
        if (mounted) {
          setState(() {
            _isSaving = false;
          });
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.alert != null && widget.alert!.id.isNotEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(isEditing ? 'Edit Alert' : 'Add Alert'),
        actions: [
          if (!isEditing)
            IconButton(
              key: const ValueKey('use_preset_template_btn'),
              icon: const Icon(Icons.auto_awesome_outlined),
              tooltip: 'Use Preset Template',
              onPressed: () async {
                final template = await showAlertTemplatePickerSheet(
                  context,
                  symbol: _symbolController.text.isNotEmpty
                      ? _symbolController.text
                      : widget.initialSymbol,
                );
                if (template == null || !mounted) return;
                setState(() {
                  for (final rule in _rules) {
                    rule.dispose();
                  }
                  _templateRevision++;
                  _logic = template.logic;
                  _priority = template.defaultPriority;
                  _cooldownMinutes = template.defaultCooldownMinutes;
                  _sound = template.defaultSound;
                  _channels = List<String>.from(template.defaultChannels);
                  _rules = template.rules
                      .map((r) => _RuleEditState(
                            type: r.type,
                            condition: r.condition,
                            value: r.value,
                            period: r.period ?? 14,
                          ))
                      .toList();
                });
              },
            ),
          TextButton(
            onPressed: _submitAlert,
            child: Text(isEditing ? 'Save' : 'Add'),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(16.0),
            children: [
              if (widget.initialSymbol == null)
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _symbolController,
                        decoration: const InputDecoration(
                          labelText: 'Symbol',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.search),
                        ),
                        textCapitalization: TextCapitalization.characters,
                        onChanged: (val) {
                          _symbol = val.trim().toUpperCase();
                        },
                        validator: (val) => val == null || val.trim().isEmpty
                            ? 'Required'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      onPressed: () => _fetchQuote(_symbolController.text),
                      tooltip: 'Refresh Quote',
                    ),
                  ],
                )
              else
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.label_important_outline,
                          size: 20,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _symbol.toUpperCase(),
                          style: Theme.of(context)
                              .textTheme
                              .titleMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.refresh),
                      onPressed: () => _fetchQuote(_symbol),
                      tooltip: 'Refresh Quote',
                    ),
                  ],
                ),
              if (_isLoadingQuote)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8.0),
                  child: LinearProgressIndicator(),
                ),
              if (_currentQuote != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color:
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Current Price:',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      Text(
                        _currentQuote?.lastTradePrice != null
                            ? NumberFormat.simpleCurrency()
                                .format(_currentQuote!.lastTradePrice)
                            : '--',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (_rules.length > 1) ...[
                DropdownButtonFormField<AlertLogic>(
                  key: ValueKey('logic_$_templateRevision'),
                  initialValue: _logic,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Smart Trigger Logic',
                    helperText: 'How conditions should be combined',
                    helperMaxLines: 2,
                  ),
                  items: AlertLogic.values
                      .map((logic) => DropdownMenuItem(
                            value: logic,
                            child: Text(
                              logic == AlertLogic.all
                                  ? 'Trigger when ALL rules match (AND)'
                                  : 'Trigger when ANY rule matches (OR)',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setState(() => _logic = val);
                  },
                ),
                const SizedBox(height: 16),
              ],
              Text(
                _rules.length > 1 ? 'Rules' : 'Rule',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              for (int i = 0; i < _rules.length; i++) ...[
                _buildRuleCard(context, i, _rules[i]),
                const SizedBox(height: 12),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _addRule,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add Rule'),
                ),
              ),
              const SizedBox(height: 16),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                'Delivery & Customization',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('priority_$_templateRevision'),
                      isExpanded: true,
                      initialValue: _priority,
                      decoration: const InputDecoration(
                        labelText: 'Priority',
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'critical', child: Text('Critical')),
                        DropdownMenuItem(value: 'high', child: Text('High')),
                        DropdownMenuItem(
                            value: 'standard', child: Text('Standard')),
                        DropdownMenuItem(value: 'low', child: Text('Low')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _priority = val);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('sound_$_templateRevision'),
                      isExpanded: true,
                      initialValue: _sound,
                      decoration: const InputDecoration(
                        labelText: 'Sound',
                      ),
                      items: const [
                        DropdownMenuItem(
                            value: 'default', child: Text('Default')),
                        DropdownMenuItem(value: 'chime', child: Text('Chime')),
                        DropdownMenuItem(value: 'bell', child: Text('Bell')),
                        DropdownMenuItem(value: 'pulse', child: Text('Pulse')),
                        DropdownMenuItem(value: 'radar', child: Text('Radar')),
                        DropdownMenuItem(
                            value: 'silent', child: Text('Silent')),
                      ],
                      onChanged: (val) {
                        if (val != null) setState(() => _sound = val);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                key: ValueKey('cooldown_$_templateRevision'),
                initialValue: [15, 60, 240, 1440].contains(_cooldownMinutes)
                    ? _cooldownMinutes
                    : 60,
                decoration: const InputDecoration(
                  labelText: 'Cooldown Window',
                ),
                items: const [
                  DropdownMenuItem(value: 15, child: Text('15 minutes')),
                  DropdownMenuItem(value: 60, child: Text('1 hour')),
                  DropdownMenuItem(value: 240, child: Text('4 hours')),
                  DropdownMenuItem(value: 1440, child: Text('24 hours')),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _cooldownMinutes = val);
                },
              ),
              const SizedBox(height: 12),
              Text(
                'Delivery Channels',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final channel in const [
                    ('push', 'Push'),
                    ('in_app', 'In-App'),
                    ('email', 'Email'),
                    ('sms', 'SMS'),
                  ])
                    FilterChip(
                      label: Text(channel.$2),
                      selected: _channels.contains(channel.$1),
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            if (!_channels.contains(channel.$1)) {
                              _channels.add(channel.$1);
                            }
                          } else if (_channels.length > 1) {
                            _channels.remove(channel.$1);
                          }
                        });
                      },
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              onPressed: _submitAlert,
              icon: const Icon(Icons.check),
              label: Text(isEditing ? 'Save Alert' : 'Create Alert'),
            ),
          ),
        ),
      ),
    );
  }
}
