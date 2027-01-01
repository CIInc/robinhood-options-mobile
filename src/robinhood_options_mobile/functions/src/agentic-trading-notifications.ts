/**
 * Agentic Trading Notifications
 *
 * Sends push notifications for agentic trading events:
 * - Trade execution (BUY)
 * - Trade exits (SELL)
 * - Take Profit exits
 * - Stop Loss exits
 * - Emergency stop activation
 * - Daily summary
 */

import * as logger from "firebase-functions/logger";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { getMessaging } from "firebase-admin/messaging";
import {
  classifyDeliveryFailure,
  recordNotificationDeliveryOutcome,
} from "./notification-observability";

const db = getFirestore();
const messaging = getMessaging();

/**
 * Interface for notification request
 */
interface NotificationRequest {
  userId: string;
  type:
  | "buy"
  | "sell"
  | "sell_summary"
  | "take_profit"
  | "stop_loss"
  | "emergency_stop"
  | "missed_exit"
  | "daily_summary"
  | "pending_approval";
  symbol?: string;
  quantity?: number;
  price?: number;
  profitLoss?: number;
  isPaperTrade?: boolean;
  proposalId?: string;
  action?: string;
  confidence?: number;
  stopLossPrice?: number;
  takeProfitPrice?: number;
  dailyStats?: {
    totalTrades: number;
    wins: number;
    losses: number;
    totalPnL: number;
  };
}

/**
 * Callable function to send agentic trading notifications
 *
 * Called from the Flutter app when trade events occur
 */
export const sendAgenticTradeNotification = onCall(async (request) => {
  try {
    // SECURITY: Ensure caller is authenticated
    if (!request.auth || !request.auth.uid) {
      throw new HttpsError(
        "unauthenticated",
        "Authentication is required to send notifications."
      );
    }

    const data = request.data as NotificationRequest;
    const userId = data.userId;

    // Validate required fields
    if (!userId || !data.type) {
      throw new HttpsError(
        "invalid-argument",
        "Missing required fields: userId and type"
      );
    }

    // SECURITY: Ensure caller can only trigger for own account unless admin
    const callerUid = request.auth.uid;
    const isAdmin = request.auth.token?.role === "admin";
    if (callerUid !== userId && !isAdmin) {
      throw new HttpsError(
        "permission-denied",
        "Unauthorized user context for notification request."
      );
    }

    logger.info("Sending agentic trade notification", {
      userId,
      type: data.type,
      symbol: data.symbol,
    });

    // Get user's notification preferences
    const userDoc = await db.collection("user").doc(userId).get();
    if (!userDoc.exists) {
      throw new Error(`User ${userId} not found`);
    }

    const userData = userDoc.data();
    const config = (userData?.agenticTradingConfig || {}) as
      AgenticTradingConfigPrefs;

    // Check if notifications are enabled for this type
    const notificationEnabled = checkNotificationPreference(
      config,
      data.type
    );
    if (!notificationEnabled) {
      await recordNotificationDeliveryOutcome(db, {
        channel: "push",
        source: "agentic_trade",
        outcome: "suppressed_disabled",
      });
      logger.info("Notification disabled for this event type", {
        userId,
        type: data.type,
      });
      return {
        success: true,
        message: "Notification disabled by user preference",
      };
    }

    // Get user's FCM tokens from devices field on user document
    const devices = (userData?.devices as Array<Record<string, unknown>>) || [];
    const fcmTokens = Array.from(new Set(
      devices
        .map((d) => (d?.fcmToken as string | undefined) || null)
        .filter((t): t is string => t != null)
    ));

    if (fcmTokens.length === 0) {
      await recordNotificationDeliveryOutcome(db, {
        channel: "push",
        source: "agentic_trade",
        outcome: "suppressed_no_tokens",
      });
      logger.info("No valid FCM tokens on user.devices", { userId });
      return { success: false, message: "No valid FCM tokens" };
    }

    // Build notification content based on type
    const { title, body } = buildNotificationContent(data);
    const isPendingApproval = data.type === "pending_approval";
    const safeSymbol =
      data.symbol && /^[A-Za-z0-9.-]{1,10}$/.test(data.symbol) ?
        data.symbol.toUpperCase() :
        undefined;
    const imageUrl =
      isPendingApproval && safeSymbol ?
        `https://charts2.finviz.com/chart.ashx?t=${safeSymbol}&ty=c&ta=0&p=d&s=l` :
        undefined;
    const channelId = isPendingApproval ?
      "agentic_approvals" :
      "agentic_trades";
    const apnsCategory = isPendingApproval ?
      "AGENTIC_APPROVAL" :
      "AGENTIC_TRADE";

    // Send notification to all user devices
    const response = await messaging.sendEachForMulticast({
      tokens: fcmTokens,
      notification: {
        title: title,
        body: body,
        ...(imageUrl ? { imageUrl } : {}),
      },
      data: {
        type: isPendingApproval ? "agentic_approval" : "agentic_trade",
        eventType: data.type,
        symbol: data.symbol || "",
        quantity: data.quantity?.toString() || "",
        price: data.price?.toString() || "",
        profitLoss: data.profitLoss?.toString() || "",
        proposalId: data.proposalId || "",
        action: data.action || "",
        stopLossPrice: data.stopLossPrice?.toString() || "",
        takeProfitPrice: data.takeProfitPrice?.toString() || "",
        channelId,
        ...(imageUrl ? { imageUrl } : {}),
      },
      android: {
        priority: "high",
        notification: {
          channelId,
          priority: "high",
          sound: "default",
          color: getNotificationColor(data.type),
          tag: data.symbol || undefined, // Group by symbol if available
          ...(imageUrl ? { imageUrl } : {}),
        },
      },
      apns: {
        payload: {
          aps: {
            sound: "default",
            badge: 1,
            category: apnsCategory,
            ...(isPendingApproval ? { "mutable-content": 1 } : {}),
            threadId: data.symbol || undefined, // Group by symbol on iOS
          },
        },
        ...(imageUrl ? { fcmOptions: { imageUrl } } : {}),
      },
    });

    logger.info("Agentic trade notification provider accepted", {
      userId,
      type: data.type,
      successCount: response.successCount,
      failureCount: response.failureCount,
      deliveryBoundary: "provider_accepted_only",
    });

    await recordNotificationDeliveryOutcome(db, {
      channel: "push",
      source: "agentic_trade",
      outcome: "attempted",
      count: fcmTokens.length,
    });
    if (response.successCount > 0) {
      await recordNotificationDeliveryOutcome(db, {
        channel: "push",
        source: "agentic_trade",
        outcome: "provider_accepted",
        count: response.successCount,
      });
    }
    if (response.failureCount > 0) {
      for (const resp of response.responses) {
        if (!resp.success) {
          await recordNotificationDeliveryOutcome(db, {
            channel: "push",
            source: "agentic_trade",
            outcome: "failed",
            failureCategory: classifyDeliveryFailure(resp.error),
          });
        }
      }
    }

    // Store notification in Firestore history
    let signalType = "INFO";
    if (data.type === "buy") signalType = "BUY";
    else if (
      data.type === "sell" ||
      data.type === "sell_summary" ||
      data.type === "take_profit" ||
      data.type === "stop_loss" ||
      data.type === "missed_exit" ||
      data.type === "emergency_stop"
    ) {
      signalType = "SELL";
    }

    try {
      await recordNotificationDeliveryOutcome(db, {
        channel: "in_app",
        source: "agentic_trade",
        outcome: "attempted",
      });
      await db
        .collection("user")
        .doc(userId)
        .collection("signal_notifications")
        .add({
          symbol: data.symbol || "",
          signal: signalType,
          interval: "1d", // Default
          price: data.price || null,
          confidence: null,
          timestamp: FieldValue.serverTimestamp(),
          title: title,
          body: body,
          read: false,
          data: {
            type: isPendingApproval ? "agentic_approval" : "agentic_trade",
            eventType: data.type,
            symbol: data.symbol || "",
            quantity: data.quantity?.toString() || "",
            price: data.price?.toString() || "",
            profitLoss: data.profitLoss?.toString() || "",
            ...(data.proposalId ? { proposalId: data.proposalId } : {}),
            ...(data.action ? { action: data.action } : {}),
          },
        });
      await recordNotificationDeliveryOutcome(db, {
        channel: "in_app",
        source: "agentic_trade",
        outcome: "queued",
      });
      logger.info("Agentic trade notification stored in history", { userId });
    } catch (dbError) {
      await recordNotificationDeliveryOutcome(db, {
        channel: "in_app",
        source: "agentic_trade",
        outcome: "failed",
        failureCategory: classifyDeliveryFailure(dbError),
      });
      logger.error("Error storing agentic notification", { error: dbError });
      // Proceed without failing the function call
    }

    // Log any failures
    if (response.failureCount > 0) {
      response.responses.forEach((resp, idx) => {
        if (!resp.success) {
          logger.error("Failed to send notification", {
            userId,
            token: fcmTokens[idx],
            error: resp.error,
          });
        }
      });
    }

    return {
      success: true,
      successCount: response.successCount,
      failureCount: response.failureCount,
    };
  } catch (error) {
    logger.error("Error sending agentic trade notification", { error });
    throw error;
  }
});

/**
 * Check if notifications are enabled for a given event type.
 *
 * @param {AgenticTradingConfigPrefs} config - User notification preferences.
 * @param {string} type - The notification event type.
 * @return {boolean} True if notifications should be sent.
 */
function checkNotificationPreference(
  config: AgenticTradingConfigPrefs,
  type: string
): boolean {
  switch (type) {
  case "buy":
    return config.notifyOnBuy !== false;
  case "sell":
    return config.notifyOnTakeProfit !== false ||
      config.notifyOnStopLoss !== false;
  case "sell_summary":
    return config.notifyOnTakeProfit !== false ||
      config.notifyOnStopLoss !== false;
  case "take_profit":
    return config.notifyOnTakeProfit !== false;
  case "stop_loss":
    return config.notifyOnStopLoss !== false;
  case "emergency_stop":
    return config.notifyOnEmergencyStop !== false;
  case "missed_exit":
    return config.notifyOnMissedExit !== false;
  case "pending_approval":
    return config.notifyOnBuy !== false;
  case "daily_summary":
    return config.notifyDailySummary === true;
  default:
    return true;
  }
}

/**
 * Minimal interface for notification preferences pulled from Firestore.
 */
interface AgenticTradingConfigPrefs {
  notifyOnBuy?: boolean;
  notifyOnTakeProfit?: boolean;
  notifyOnStopLoss?: boolean;
  notifyOnEmergencyStop?: boolean;
  notifyOnMissedExit?: boolean;
  notifyDailySummary?: boolean;
}

/**
 * Build notification title and body based on event type.
 *
 * @param {NotificationRequest} data - The incoming notification request data.
 * @return {{title: string, body: string}} Notification content.
 */
function buildNotificationContent(data: NotificationRequest): {
  title: string;
  body: string;
} {
  const {
    type,
    symbol,
    quantity,
    price,
    profitLoss,
    dailyStats,
    isPaperTrade,
  } = data;
  const prefix = isPaperTrade ? "[PAPER] " : "";

  switch (type) {
  case "buy": {
    const total = (quantity || 0) * (price || 0);
    const totalStr = total.toLocaleString("en-US", {
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    });
    const body =
      `Entry: $${price?.toFixed(2)} • Qty: ${quantity}\n` +
      `Total: $${totalStr}`;
    return {
      title: `${prefix}🤖 Auto-Buy: ${symbol}`,
      body,
    };
  }

  case "sell": {
    const sign = profitLoss === undefined ? "" : profitLoss >= 0 ? "+" : "-";
    const result = profitLoss === undefined ?
      "" :
      `\nResult: ${sign}$${Math.abs(profitLoss).toFixed(2)}`;
    return {
      title: `${prefix}🤖 Auto-Sell: ${symbol}`,
      body: `Exit: $${price?.toFixed(2)} • Qty: ${quantity}${result}`,
    };
  }

  case "sell_summary": {
    const stats = dailyStats;
    const totalTrades = stats?.totalTrades ?? 0;
    const wins = stats?.wins ?? 0;
    const losses = stats?.losses ?? 0;
    const totalPnL = stats?.totalPnL ?? 0;
    const sign = totalPnL >= 0 ? "+" : "-";
    return {
      title: `${prefix}🤖 Auto-Sell Summary`,
      body:
        `${totalTrades} exits | ${wins} wins / ${losses} losses | ` +
        `${sign}$${Math.abs(totalPnL).toFixed(2)} P/L`,
    };
  }

  case "take_profit": {
    const sign = profitLoss && profitLoss > 0 ? "+" : "";
    let percentStr = "";
    if (price && quantity && profitLoss !== undefined) {
      const totalExit = price * quantity;
      const totalEntry = totalExit - profitLoss;
      if (totalEntry !== 0) {
        const percent = (profitLoss / totalEntry) * 100;
        percentStr = ` (${sign}${percent.toFixed(2)}%)`;
      }
    }
    const body =
      `Exit: $${price?.toFixed(2)} • Qty: ${quantity}\n` +
      `Result: ${sign}$${Math.abs(profitLoss || 0).toFixed(2)}${percentStr}`;
    return {
      title: `${prefix}💰 Take Profit: ${symbol}`,
      body,
    };
  }

  case "stop_loss": {
    let percentStr = "";
    if (price && quantity && profitLoss !== undefined) {
      const totalExit = price * quantity;
      const totalEntry = totalExit - profitLoss;
      if (totalEntry !== 0) {
        const percent = (profitLoss / totalEntry) * 100;
        percentStr = ` (${percent.toFixed(2)}%)`;
      }
    }
    const body =
      `Exit: $${price?.toFixed(2)} • Qty: ${quantity}\n` +
      `Result: -$${Math.abs(profitLoss || 0).toFixed(2)}${percentStr}`;
    return {
      title: `${prefix}🛑 Stop Loss: ${symbol}`,
      body,
    };
  }

  case "emergency_stop": {
    return {
      title: "⚠️ Emergency Stop Activated",
      body:
        "Auto-trading has been halted. Review your positions and resume " +
        "when ready.",
    };
  }

  case "missed_exit": {
    return {
      title: `${prefix}⚠️ Missed Market-Close Exit: ${symbol}`,
      body:
        `No confirmed ${symbol} exit was recorded before the close. ` +
        "Review the position and manage it manually.",
    };
  }

  case "pending_approval": {
    const side = (data.action || "BUY").toUpperCase();
    const parts: string[] = [
      `Entry: $${price?.toFixed(2) ?? "N/A"} • Qty: ${quantity ?? 0}`,
    ];
    if (
      typeof data.stopLossPrice === "number" &&
      Number.isFinite(data.stopLossPrice) &&
      data.stopLossPrice > 0 &&
      typeof data.takeProfitPrice === "number" &&
      Number.isFinite(data.takeProfitPrice) &&
      data.takeProfitPrice > 0
    ) {
      parts.push(
        `SL: $${data.stopLossPrice.toFixed(2)} • ` +
        `TP: $${data.takeProfitPrice.toFixed(2)}`
      );
    }
    if (
      typeof data.confidence === "number" &&
      Number.isFinite(data.confidence)
    ) {
      parts.push(`Confidence: ${Math.round(data.confidence)}%`);
    }
    return {
      title: `${prefix}⚡ Approval Needed: ${side} ${symbol}`,
      body: parts.join("\n"),
    };
  }

  case "daily_summary": {
    if (dailyStats) {
      const { totalTrades, wins, losses, totalPnL } = dailyStats;
      const winRate =
        totalTrades > 0 ? ((wins / totalTrades) * 100).toFixed(0) : "0";
      const body =
        `${totalTrades} trades | ✅ ${wins} / ❌ ${losses} (` +
        `${winRate}% win) | ` +
        `${totalPnL >= 0 ? "📈 +" : "📉 "}$${totalPnL.toFixed(2)}`;
      return {
        title: `${prefix}📊 Auto-Trade Summary`,
        body,
      };
    }
    return {
      title: `${prefix}📊 Auto-Trade Summary`,
      body: "Your auto-trade summary is ready to view.",
    };
  }

  default:
    return {
      title: `${prefix}🤖 Agentic Trade Update`,
      body: "An auto-trading event occurred.",
    };
  }
}

/**
 * Get notification color based on event type (Android only).
 *
 * @param {string} type - The notification event type.
 * @return {string} Hex color string.
 */
function getNotificationColor(type: string): string {
  switch (type) {
  case "buy":
    return "#2196F3"; // Blue
  case "sell":
  case "sell_summary":
    return "#F44336"; // Red
  case "take_profit":
    return "#4CAF50"; // Green
  case "stop_loss":
    return "#F44336"; // Red
  case "emergency_stop":
    return "#FF9800"; // Orange
  case "missed_exit":
    return "#F44336"; // Red
  case "pending_approval":
    return "#2563EB"; // Blue
  case "daily_summary":
    return "#9C27B0"; // Purple
  default:
    return "#2196F3"; // Blue
  }
}
