import 'dart:io';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:csv/csv.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:robinhood_options_mobile/model/instrument.dart';
import 'package:robinhood_options_mobile/utils/json.dart';

//@immutable
class InstrumentOrder {
  final String id;
  final String? refId;
  final String url;
  final String account;
  final String position;
  final String? cancel;
  final String instrument;
  final String instrumentId;
  final double? cumulativeQuantity;
  final double? averagePrice;
  final double? fees;
  final String state;
  final String? pendingCancelOpenAgent;
  final String type;
  final String side;
  final String timeInForce;
  final String trigger;
  final double? price;
  final double? stopPrice;
  final double? quantity;
  final String? rejectReason;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final Map<String, dynamic>? trailingPeg;
  final String? placedAgent;
  final String? dripDividendId;

  Instrument? instrumentObj;

  bool get isDrip =>
      (dripDividendId != null && dripDividendId!.isNotEmpty) ||
      placedAgent?.toLowerCase() == 'drip';

  InstrumentOrder(
      this.id,
      this.refId,
      this.url,
      this.account,
      this.position,
      this.cancel,
      this.instrument,
      this.instrumentId,
      this.cumulativeQuantity,
      this.averagePrice,
      this.fees,
      this.state,
      this.pendingCancelOpenAgent,
      this.type,
      this.side,
      this.timeInForce,
      this.trigger,
      this.price,
      this.stopPrice,
      this.quantity,
      this.rejectReason,
      this.createdAt,
      this.updatedAt,
      this.trailingPeg,
      {this.placedAgent,
      this.dripDividendId});

  InstrumentOrder.fromJson(dynamic json)
      : id = json['id']?.toString() ?? '',
        refId = json['ref_id'],
        url = json['url']?.toString() ?? '',
        account = json['account']?.toString() ?? '',
        position = json['position']?.toString() ?? '',
        cancel = json['cancel'],
        instrument = json['instrument']?.toString() ?? '',
        instrumentId = json['instrument_id']?.toString() ?? '',
        cumulativeQuantity = parseDouble(json['cumulative_quantity']),
        averagePrice = parseDouble(json['average_price']),
        fees = parseDouble(json['fees']),
        state = json['state']?.toString() ?? '',
        pendingCancelOpenAgent = json['pending_cancel_open_agent'],
        type = json['type']?.toString() ?? '',
        side = json['side']?.toString() ?? '',
        timeInForce = json['time_in_force']?.toString() ?? '',
        trigger = json['trigger']?.toString() ?? '',
        price = parseDouble(json['price']),
        stopPrice = parseDouble(json['stop_price']),
        quantity = parseDouble(json['quantity']),
        rejectReason = json['reject_reason'],
        trailingPeg = json['trailing_peg'],
        placedAgent = json['placed_agent']?.toString(),
        dripDividendId = json['drip_dividend_id']?.toString(),
        updatedAt = json['updated_at'] is Timestamp
            ? (json['updated_at'] as Timestamp).toDate()
            : (json['updated_at'] is String
                ? DateTime.tryParse(json['updated_at'])
                : null),
        createdAt = json['created_at'] is Timestamp
            ? (json['created_at'] as Timestamp).toDate()
            : (json['created_at'] is String
                ? DateTime.tryParse(json['created_at'])
                : null),
        instrumentObj = json['instrument_obj'] != null
            ? Instrument.fromJson(json['instrument_obj'])
            : (json['instrumentObj'] != null
                ? Instrument.fromJson(json['instrumentObj'])
                : (json['symbol'] != null &&
                        json['symbol'].toString().isNotEmpty
                    ? Instrument.forSymbol(json['symbol'].toString(),
                        instrumentUrl: json['instrument']?.toString())
                    : null));

  /// Parses paper trading order format from Firestore.
  factory InstrumentOrder.fromPaperJson(dynamic json) {
    final symbol = json['symbol']?.toString() ?? '';
    final instrumentUrl = json['instrument']?.toString() ?? '';
    final parts = instrumentUrl.split('/').where((s) => s.isNotEmpty).toList();
    final instrumentId = parts.isNotEmpty ? parts.last : symbol;
    // Unified entries carry the order type in 'order_type' and the asset
    // class in 'type'; legacy PaperService entries used 'type' for the order
    // type. 'side' may be missing on older store entries that only had
    // 'action'.
    final rawType = json['type']?.toString().toLowerCase();
    final orderType = json['order_type']?.toString() ??
        (rawType == 'stock' ? 'market' : rawType ?? 'limit');
    final side =
        (json['side'] ?? json['action'])?.toString().toLowerCase() ?? '';
    DateTime parseDate(String key) {
      final value = json[key] ?? json['timestamp'];
      return value is Timestamp
          ? value.toDate()
          : DateTime.tryParse(value?.toString() ?? '') ?? DateTime.now();
    }

    final order = InstrumentOrder(
      json['id']?.toString() ?? '',
      json['id']?.toString(),
      instrumentUrl,
      json['account']?.toString() ?? '',
      '',
      json['cancel']?.toString(),
      instrumentUrl,
      instrumentId,
      parseDouble(json['quantity']),
      parseDouble(json['price']),
      null,
      json['state']?.toString() ?? 'filled',
      null,
      orderType,
      side,
      json['time_in_force']?.toString() ?? 'gtc',
      json['trigger']?.toString() ?? 'immediate',
      parseDouble(json['price']),
      null,
      parseDouble(json['quantity']),
      null,
      parseDate('created_at'),
      parseDate('updated_at'),
      null,
    );
    order.instrumentObj =
        Instrument.forSymbol(symbol, instrumentUrl: instrumentUrl);
    return order;
  }

  InstrumentOrder.fromSchwabJson(dynamic json)
      : id = json['orderId'].toString(),
        refId = json['orderId'].toString(),
        url = "",
        account = json['accountNumber'].toString(),
        position = "",
        cancel = json['cancelable'] == true && json['accountNumber'] != null
            ? 'accounts/${json['accountNumber']}/orders/${json['orderId']}'
            : null,
        instrument =
            json['orderLegCollection'][0]['instrument']['symbol'].toString(),
        instrumentId = json['orderLegCollection'][0]['instrument']
                ['instrumentId']
            .toString(),
        cumulativeQuantity =
            (json['filledQuantity'] as num?)?.toDouble() ?? 0.0,
        averagePrice = (json['price'] as num?)?.toDouble() ?? 0.0,
        fees = null,
        state = json['status'].toString().toLowerCase(),
        pendingCancelOpenAgent = null,
        type = json['orderType'].toString().toLowerCase(),
        side = json['orderLegCollection'][0]['instruction']
            .toString()
            .toLowerCase(),
        timeInForce = json['duration'].toString().toLowerCase(),
        trigger = json['orderType'].toString().toLowerCase(),
        price = (json['price'] as num?)?.toDouble() ?? 0.0,
        stopPrice = (json['stopPrice'] as num?)?.toDouble(),
        quantity = (json['quantity'] as num?)?.toDouble() ?? 0.0,
        rejectReason = null,
        trailingPeg = null,
        placedAgent = null,
        dripDividendId = null,
        createdAt = json['enteredTime'] != null
            ? DateTime.tryParse(json['enteredTime'])
            : null,
        updatedAt =
            DateTime.tryParse(json['closeTime'] ?? json['enteredTime'] ?? '');

  Map<String, dynamic> toJson() => {
        'id': id,
        'ref_id': refId,
        'url': url,
        'account': account,
        'position': position,
        'cancel': cancel,
        'instrument': instrument,
        'instrument_id': instrumentId,
        'cumulative_quantity': cumulativeQuantity,
        'average_price': averagePrice,
        'fees': fees,
        'state': state,
        'pending_cancel_open_agent': pendingCancelOpenAgent,
        'type': type,
        'side': side,
        'time_in_force': timeInForce,
        'trigger': trigger,
        'price': price,
        'stop_price': stopPrice,
        'quantity': quantity,
        'reject_reason': rejectReason,
        'trailing_peg': trailingPeg,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'instrument_obj': instrumentObj?.toJson(),
      };

  /* CSV Generation */

  List<dynamic> convertToDynamic() {
    List<dynamic> row = [];
    row.add(id);
    row.add(refId);
    row.add(url);
    row.add(account);
    row.add(position);
    row.add(cancel);
    row.add(instrument);
    row.add(instrumentId);
    row.add(cumulativeQuantity);
    row.add(averagePrice);
    row.add(fees);
    row.add(state);
    row.add(pendingCancelOpenAgent);
    row.add(type);
    row.add(side);
    row.add(timeInForce);
    row.add(trigger);
    row.add(price);
    row.add(stopPrice);
    row.add(quantity);
    row.add(rejectReason);
    row.add(trailingPeg != null ? jsonEncode(trailingPeg) : null);
    row.add(createdAt);
    row.add(updatedAt);
    //row.add(jsonEncode(this));
    return row;
  }

  static Future<File> generateCsv(List<InstrumentOrder> optionOrders) async {
    List<List<dynamic>> rows = [];
    List<dynamic> row = [];
    row.add("id");
    row.add("refId");
    row.add("url");
    row.add("account");
    row.add("position");
    row.add("cancel");
    row.add("instrument");
    row.add("instrumentId");
    row.add("cumulativeQuantity");
    row.add("averagePrice");
    row.add("fees");
    row.add("state");
    row.add("pendingCancelOpenAgent");
    row.add("type");
    row.add("side");
    row.add("timeInForce");
    row.add("trigger");
    row.add("price");
    row.add("stopPrice");
    row.add("quantity");
    row.add("rejectReason");
    row.add("trailingPeg");
    row.add("createdAt");
    row.add("updatedAt");

    //row.add("jsonEncode");
    rows.add(row);
    for (int i = 0; i < optionOrders.length; i++) {
      rows.add(optionOrders[i].convertToDynamic());
    }

    String csv = Csv().encode(rows);

    // storage permission ask
    var status = await Permission.storage.status;
    if (!status.isGranted) {
      await Permission.storage.request();
    }

    final file2 =
        File('/storage/emulated/0/Download/RobinhoodPositionOrders.csv');
    await file2.writeAsString(csv);
    return file2;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is InstrumentOrder && other.id == id);

  @override
  int get hashCode => id.hashCode;
}
