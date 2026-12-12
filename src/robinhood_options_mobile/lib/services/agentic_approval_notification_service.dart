import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:path_provider/path_provider.dart';

/// Builds and dispatches actionable local notifications with an on-device
/// mini-sparkline preview and suggested Stop-Loss / Take-Profit levels when
/// `requireApproval: true` queues a pending automated trade proposal.
class AgenticApprovalNotificationService {
  AgenticApprovalNotificationService._();

  static const String categoryIdentifier = 'AGENTIC_APPROVAL';
  static const String approveActionId = 'APPROVE_SUBMIT';
  static const String rejectActionId = 'REJECT';
  static const String channelId = 'agentic_approvals';

  static List<DarwinNotificationCategory> get darwinCategories => [
        DarwinNotificationCategory(
          categoryIdentifier,
          actions: <DarwinNotificationAction>[
            DarwinNotificationAction.plain(
              approveActionId,
              'Approve & Submit',
              options: <DarwinNotificationActionOption>{
                DarwinNotificationActionOption.foreground,
              },
            ),
            DarwinNotificationAction.plain(
              rejectActionId,
              'Reject',
              options: <DarwinNotificationActionOption>{
                DarwinNotificationActionOption.destructive,
                DarwinNotificationActionOption.foreground,
              },
            ),
          ],
        ),
      ];

  /// Renders a compact dark-themed mini-sparkline PNG with optional Entry,
  /// Stop-Loss, and Take-Profit reference lines.
  static Future<Uint8List?> renderSparklinePng({
    required List<double> prices,
    double? entryPrice,
    double? stopLossPrice,
    double? takeProfitPrice,
    int width = 480,
    int height = 200,
  }) async {
    final validPrices = prices.where((p) => p.isFinite && p > 0).toList();
    if (validPrices.length < 2) return null;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final w = width.toDouble();
    final h = height.toDouble();

    // Dark card background
    final bgPaint = Paint()..color = const Color(0xFF121826);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), bgPaint);

    // Subtle border
    final borderPaint = Paint()
      ..color = const Color(0xFF2A344B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRect(Rect.fromLTWH(1, 1, w - 2, h - 2), borderPaint);

    var minVal = validPrices.reduce(math.min);
    var maxVal = validPrices.reduce(math.max);
    if (entryPrice != null && entryPrice.isFinite && entryPrice > 0) {
      minVal = math.min(minVal, entryPrice);
      maxVal = math.max(maxVal, entryPrice);
    }
    if (stopLossPrice != null &&
        stopLossPrice.isFinite &&
        stopLossPrice > 0 &&
        stopLossPrice >= minVal * 0.8) {
      minVal = math.min(minVal, stopLossPrice);
    }
    if (takeProfitPrice != null &&
        takeProfitPrice.isFinite &&
        takeProfitPrice > 0 &&
        takeProfitPrice <= maxVal * 1.25) {
      maxVal = math.max(maxVal, takeProfitPrice);
    }

    final span = (maxVal - minVal).abs();
    final padSpan = span > 0 ? span * 0.14 : (maxVal * 0.02);
    final plotMin = minVal - padSpan;
    final plotMax = maxVal + padSpan;
    final plotSpan = math.max(1e-6, plotMax - plotMin);

    const leftPad = 18.0;
    const rightPad = 18.0;
    const topPad = 18.0;
    const bottomPad = 18.0;
    final plotW = w - leftPad - rightPad;
    final plotH = h - topPad - bottomPad;

    double yFor(double price) {
      final norm = ((price - plotMin) / plotSpan).clamp(0.0, 1.0);
      return topPad + plotH * (1.0 - norm);
    }

    void drawDashedLine(double price, Color color) {
      final y = yFor(price);
      final paint = Paint()
        ..color = color
        ..strokeWidth = 1.6;
      const dashW = 8.0;
      const gapW = 5.0;
      double x = leftPad;
      while (x < w - rightPad) {
        final endX = math.min(x + dashW, w - rightPad);
        canvas.drawLine(Offset(x, y), Offset(endX, y), paint);
        x += dashW + gapW;
      }
    }

    if (takeProfitPrice != null && takeProfitPrice.isFinite) {
      drawDashedLine(takeProfitPrice, const Color(0xFF22C55E));
    }
    if (entryPrice != null && entryPrice.isFinite) {
      drawDashedLine(entryPrice, const Color(0xFF94A3B8));
    }
    if (stopLossPrice != null && stopLossPrice.isFinite) {
      drawDashedLine(stopLossPrice, const Color(0xFFEF4444));
    }

    final linePath = Path();
    final fillPath = Path();
    for (int i = 0; i < validPrices.length; i++) {
      final x = leftPad + (plotW * i) / (validPrices.length - 1);
      final y = yFor(validPrices[i]);
      if (i == 0) {
        linePath.moveTo(x, y);
        fillPath.moveTo(x, topPad + plotH);
        fillPath.lineTo(x, y);
      } else {
        linePath.lineTo(x, y);
        fillPath.lineTo(x, y);
      }
    }
    fillPath.lineTo(leftPad + plotW, topPad + plotH);
    fillPath.close();

    final isPositiveTrend = validPrices.last >= validPrices.first;
    final accentColor =
        isPositiveTrend ? const Color(0xFF38BDF8) : const Color(0xFFF59E0B);

    final fillPaint = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, topPad),
        Offset(0, topPad + plotH),
        [
          accentColor.withValues(alpha: 0.32),
          accentColor.withValues(alpha: 0.02),
        ],
      );
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(linePath, strokePaint);

    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  /// Displays a local actionable notification for a newly queued pending
  /// automated trade proposal.
  static Future<void> showPendingApprovalNotification({
    required Map<String, dynamic> pendingOrder,
    double? stopLossPrice,
    double? takeProfitPrice,
    FlutterLocalNotificationsPlugin? plugin,
  }) async {
    try {
      final proposalId =
          (pendingOrder['firestoreId'] ?? pendingOrder['id'])?.toString() ?? '';
      final symbol =
          (pendingOrder['symbol'] as String? ?? 'UNKNOWN').toUpperCase();
      final action = (pendingOrder['action'] as String? ?? 'BUY').toUpperCase();
      final quantity = (pendingOrder['quantity'] as num?)?.toInt() ?? 0;
      final price = (pendingOrder['price'] as num?)?.toDouble() ?? 0.0;
      final isPaper = pendingOrder['paperMode'] as bool? ?? false;

      final proposal = pendingOrder['proposal'] as Map?;
      final signal = pendingOrder['signal'] as Map?;
      final multiIndicator = (proposal?['multiIndicatorResult'] ??
          signal?['multiIndicatorResult']) as Map?;
      final rawSparkline = multiIndicator?['sparkline'] as List?;
      final sparkline =
          rawSparkline?.whereType<num>().map((n) => n.toDouble()).toList() ??
              const <double>[];

      String? attachmentPath;
      final pngBytes = await renderSparklinePng(
        prices: sparkline,
        entryPrice: price > 0 ? price : null,
        stopLossPrice: stopLossPrice,
        takeProfitPrice: takeProfitPrice,
      );
      if (pngBytes != null) {
        final dir = await getTemporaryDirectory();
        final safeId = proposalId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
        final file =
            File('${dir.path}/approval_sparkline_${symbol}_$safeId.png');
        await file.writeAsBytes(pngBytes);
        attachmentPath = file.path;
      }

      final prefix = isPaper ? '[PAPER] ' : '';
      final title = '$prefix⚡ Review $action $symbol ($quantity sh)';
      final lines = <String>[
        'Entry: \$${price.toStringAsFixed(2)} • Qty: $quantity',
        if (stopLossPrice != null && takeProfitPrice != null)
          'SL: \$${stopLossPrice.toStringAsFixed(2)} • TP: \$${takeProfitPrice.toStringAsFixed(2)}',
      ];
      final body = lines.join('\n');

      final androidDetails = AndroidNotificationDetails(
        channelId,
        'Auto-Trade Approvals',
        channelDescription:
            'Actionable notifications for pending auto-trade proposals',
        importance: Importance.max,
        priority: Priority.max,
        styleInformation: attachmentPath != null
            ? BigPictureStyleInformation(
                FilePathAndroidBitmap(attachmentPath),
                contentTitle: title,
                summaryText: body,
              )
            : BigTextStyleInformation(body, contentTitle: title),
        actions: const <AndroidNotificationAction>[
          AndroidNotificationAction(
            approveActionId,
            'Approve & Submit',
            showsUserInterface: true,
          ),
          AndroidNotificationAction(
            rejectActionId,
            'Reject',
            cancelNotification: true,
            showsUserInterface: true,
          ),
        ],
      );

      final darwinDetails = DarwinNotificationDetails(
        categoryIdentifier: categoryIdentifier,
        attachments: attachmentPath != null
            ? <DarwinNotificationAttachment>[
                DarwinNotificationAttachment(attachmentPath),
              ]
            : null,
      );

      final payload = jsonEncode(<String, dynamic>{
        'type': 'agentic_approval',
        'proposalId': proposalId,
        'symbol': symbol,
        'action': action,
      });

      final targetPlugin = plugin ?? FlutterLocalNotificationsPlugin();
      await targetPlugin.show(
        id: symbol.hashCode.abs() % 100000,
        title: title,
        body: body,
        notificationDetails: NotificationDetails(
          android: androidDetails,
          iOS: darwinDetails,
          macOS: darwinDetails,
        ),
        payload: payload,
      );
    } catch (e) {
      debugPrint(
          'AgenticApprovalNotificationService: skipped local notification ($e)');
    }
  }
}
