import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as admin from "firebase-admin";
import * as logger from "firebase-functions/logger";
import { fetchOptionsFlowForSymbols } from "./options-flow-utils";

// Ensure Firebase Admin is initialized
if (admin.apps.length === 0) {
  admin.initializeApp();
}

// Deprecated: Using client to load options flow data
export const getOptionsFlow = onCall({
  secrets: ["TWELVE_DATA_API_KEY"],
}, async (request) => {
  logger.info("getOptionsFlow called via onCall", { data: request.data });
  // Check authentication
  if (!request.auth) {
    throw new HttpsError(
      "unauthenticated",
      "The function must be called while authenticated."
    );
  }

  const symbolRegex = /^[A-Za-z0-9.-]{1,10}$/;
  let symbols: string[] = [];

  if (typeof request.data?.symbol === "string") {
    const clean = request.data.symbol.trim().toUpperCase();
    if (!clean || !symbolRegex.test(clean)) {
      throw new HttpsError(
        "invalid-argument",
        "Symbol must be a valid stock symbol (1-10 characters)."
      );
    }
    symbols = [clean];
  } else if (Array.isArray(request.data?.symbols)) {
    if (request.data.symbols.length === 0 ||
        request.data.symbols.length > 25) {
      throw new HttpsError(
        "invalid-argument",
        "Symbols array must contain between 1 and 25 symbols."
      );
    }
    symbols = request.data.symbols.map((s: unknown) => {
      const clean = typeof s === "string" ? s.trim().toUpperCase() : "";
      if (!clean || !symbolRegex.test(clean)) {
        throw new HttpsError(
          "invalid-argument",
          "Each symbol must be a valid stock symbol (1-10 characters)."
        );
      }
      return clean;
    });
  } else {
    throw new HttpsError(
      "invalid-argument",
      "Symbol or symbols list is required."
    );
  }

  const expiration = request.data?.expiration;
  if (
    expiration !== undefined &&
    (typeof expiration !== "string" ||
      !["any", "0-7", "8-30", "30+"].includes(expiration))
  ) {
    throw new HttpsError(
      "invalid-argument",
      "Invalid expiration range filter."
    );
  }

  try {
    const items = await fetchOptionsFlowForSymbols(
      symbols,
      expiration
    );

    return {
      items: items,
    };
  } catch (error) {
    logger.error("Error fetching options flow", error);
    throw new HttpsError(
      "internal",
      "Failed to fetch options flow data"
    );
  }
});

export const createOptionAlert = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
      "unauthenticated",
      "The function must be called while authenticated."
    );
  }

  const {
    symbol,
    targetPremium,
    minPremium,
    minVolume,
    sentiment,
    condition,
    expirationRange,
    flags,
    priority,
    sound,
    channels,
  } = request.data || {};

  // SECURITY: Validate symbol format and length to prevent abuse
  const cleanSymbol = typeof symbol === "string" ? symbol.trim() : "";
  if (!cleanSymbol || !/^[A-Za-z0-9.-]{1,10}$/.test(cleanSymbol)) {
    throw new HttpsError(
      "invalid-argument",
      "Symbol is required and must be a valid stock symbol (1-10 characters)."
    );
  }

  // SECURITY: Validate numeric fields to prevent NaN, Infinity, or negatives
  if (
    targetPremium !== undefined &&
    (typeof targetPremium !== "number" ||
      !Number.isFinite(targetPremium) ||
      targetPremium < 0)
  ) {
    throw new HttpsError(
      "invalid-argument",
      "Target premium must be a positive finite number."
    );
  }

  if (
    minPremium !== undefined &&
    (typeof minPremium !== "number" ||
      !Number.isFinite(minPremium) ||
      minPremium < 0)
  ) {
    throw new HttpsError(
      "invalid-argument",
      "Min premium must be a positive finite number."
    );
  }

  if (
    minVolume !== undefined &&
    (typeof minVolume !== "number" ||
      !Number.isFinite(minVolume) ||
      minVolume < 0)
  ) {
    throw new HttpsError(
      "invalid-argument",
      "Min volume must be a positive finite number."
    );
  }

  if (flags && !Array.isArray(flags)) {
    throw new HttpsError(
      "invalid-argument",
      "Flags must be an array"
    );
  }

  if (
    expirationRange &&
    !["any", "0-7", "8-30", "30+"].includes(expirationRange)
  ) {
    throw new HttpsError(
      "invalid-argument",
      "Invalid expiration range"
    );
  }

  const uid = request.auth.uid;

  try {
    const alertRef = admin.firestore().collection("options_flow_alerts").doc();
    await alertRef.set({
      uid,
      symbol: cleanSymbol.toUpperCase(),
      minPremium: minPremium || targetPremium || 50000,
      targetPremium: minPremium || targetPremium || 50000,
      minVolume: minVolume || null,
      sentiment: sentiment || "any",
      condition: condition || "above",
      expirationRange: expirationRange || "any",
      flags: Array.isArray(flags) ? flags : [],
      priority: typeof priority === "string" ? priority : "high",
      sound: typeof sound === "string" ? sound : "default",
      channels: Array.isArray(channels) && channels.length > 0 ?
        channels :
        ["push", "in_app"],
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      isActive: true,
    });

    return { success: true, id: alertRef.id };
  } catch (error) {
    if (error instanceof HttpsError) {
      throw error;
    }
    logger.error("Error creating option alert", error);
    throw new HttpsError("internal", "Failed to create alert");
  }
});

export const toggleOptionAlert = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
      "unauthenticated",
      "The function must be called while authenticated."
    );
  }

  const { alertId, isActive } = request.data || {};
  const uid = request.auth.uid;

  // SECURITY: Validate alertId and isActive boolean
  if (typeof alertId !== "string" || !alertId.trim()) {
    throw new HttpsError(
      "invalid-argument",
      "Alert ID is required and must be a valid string."
    );
  }

  if (typeof isActive !== "boolean") {
    throw new HttpsError(
      "invalid-argument",
      "isActive must be a boolean."
    );
  }

  try {
    const alertRef = admin.firestore()
      .collection("options_flow_alerts")
      .doc(alertId.trim());

    const doc = await alertRef.get();
    if (!doc.exists) {
      throw new HttpsError("not-found", "Alert not found");
    }

    if (doc.data()?.uid !== uid) {
      throw new HttpsError(
        "permission-denied",
        "Not authorized to update this alert"
      );
    }

    await alertRef.update({
      isActive: isActive,
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });

    return { success: true };
  } catch (error) {
    if (error instanceof HttpsError) {
      throw error;
    }
    logger.error("Error toggling option alert", error);
    throw new HttpsError("internal", "Failed to toggle alert");
  }
});

export const getOptionAlerts = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
      "unauthenticated",
      "The function must be called while authenticated."
    );
  }

  const uid = request.auth.uid;

  try {
    const snapshot = await admin.firestore()
      .collection("options_flow_alerts")
      .where("uid", "==", uid)
      .orderBy("createdAt", "desc")
      .get();

    const alerts = snapshot.docs.map((doc) => ({
      id: doc.id,
      ...doc.data(),
    }));

    return { alerts };
  } catch (error) {
    if (error instanceof HttpsError) {
      throw error;
    }
    logger.error("Error fetching option alerts", error);
    throw new HttpsError("internal", "Failed to fetch alerts");
  }
});

export const deleteOptionAlert = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
      "unauthenticated",
      "The function must be called while authenticated."
    );
  }

  const { alertId } = request.data || {};
  const uid = request.auth.uid;

  // SECURITY: Validate alertId string
  if (typeof alertId !== "string" || !alertId.trim()) {
    throw new HttpsError(
      "invalid-argument",
      "Alert ID is required and must be a valid string."
    );
  }

  try {
    const alertRef = admin.firestore()
      .collection("options_flow_alerts")
      .doc(alertId.trim());

    const doc = await alertRef.get();
    if (!doc.exists) {
      throw new HttpsError("not-found", "Alert not found");
    }

    if (doc.data()?.uid !== uid) {
      throw new HttpsError(
        "permission-denied",
        "Not authorized to delete this alert"
      );
    }

    await alertRef.delete();
    return { success: true };
  } catch (error) {
    if (error instanceof HttpsError) {
      throw error;
    }
    logger.error("Error deleting option alert", error);
    throw new HttpsError("internal", "Failed to delete alert");
  }
});

export interface PreEarningsIvHarvesterResult {
  symbol: string;
  action: "none" | "enter_calendar_spread" | "enter_long_straddle" |
    "exit_before_announcement";
  daysUntil: number | null;
  hoursUntil: number | null;
  sessionLabel: string;
  mandatoryExitAt: string | null;
  rationale: string;
}

/**
 * Evaluates Pre-Earnings IV Expansion Harvester entry (10-14d prior) and
 * mandatory 24h pre-announcement exit signals.
 * @param {object} params Evaluation parameters.
 * @return {PreEarningsIvHarvesterResult} Harvester recommendation.
 */
export function evaluatePreEarningsIvHarvester(params: {
  symbol: string;
  nextEarningsDate: string;
  timing?: string | null;
  hasOpenPosition?: boolean;
  preferStraddle?: boolean;
  entryMinDays?: number;
  entryMaxDays?: number;
  exitHoursBefore?: number;
  nowMs?: number;
}): PreEarningsIvHarvesterResult {
  const symbol = params.symbol.trim().toUpperCase();
  const rawTiming = (params.timing || "").toLowerCase().trim();
  const isBmo = rawTiming === "am" || rawTiming === "bmo";
  const sessionLabel = isBmo ?
    "Before Open" :
    (rawTiming === "pm" || rawTiming === "amc" ? "After Close" : "TBD");

  const parsed = new Date(params.nextEarningsDate);
  if (Number.isNaN(parsed.getTime())) {
    return {
      symbol,
      action: "none",
      daysUntil: null,
      hoursUntil: null,
      sessionLabel,
      mandatoryExitAt: null,
      rationale: "Invalid earnings date.",
    };
  }

  const announcementMs = Date.UTC(
    parsed.getUTCFullYear(),
    parsed.getUTCMonth(),
    parsed.getUTCDate(),
    isBmo ? 14 : 21,
    isBmo ? 30 : 0
  );
  const exitHours = Math.max(1, params.exitHoursBefore ?? 24);
  const mandatoryExitMs = announcementMs - exitHours * 3600000;
  const nowMs = params.nowMs ?? Date.now();
  const hoursUntil = Math.floor((announcementMs - nowMs) / 3600000);
  const nowDate = new Date(nowMs);
  const todayUtc = Date.UTC(
    nowDate.getUTCFullYear(),
    nowDate.getUTCMonth(),
    nowDate.getUTCDate()
  );
  const reportUtc = Date.UTC(
    parsed.getUTCFullYear(),
    parsed.getUTCMonth(),
    parsed.getUTCDate()
  );
  const daysUntil = Math.round((reportUtc - todayUtc) / 86400000);
  const minDays = Math.max(1, params.entryMinDays ?? 10);
  const maxDays = Math.max(minDays, params.entryMaxDays ?? 14);
  const exitIso = new Date(mandatoryExitMs).toISOString();

  if (params.hasOpenPosition && hoursUntil <= exitHours) {
    return {
      symbol,
      action: "exit_before_announcement",
      daysUntil,
      hoursUntil,
      sessionLabel,
      mandatoryExitAt: exitIso,
      rationale: `Mandatory exit (${hoursUntil}h before ${sessionLabel}).`,
    };
  }

  if (!params.hasOpenPosition && daysUntil >= minDays && daysUntil <= maxDays) {
    const action = params.preferStraddle ?
      "enter_long_straddle" : "enter_calendar_spread";
    return {
      symbol,
      action,
      daysUntil,
      hoursUntil,
      sessionLabel,
      mandatoryExitAt: exitIso,
      rationale: `${action} entry (${daysUntil}d to ${sessionLabel}).`,
    };
  }

  return {
    symbol,
    action: "none",
    daysUntil,
    hoursUntil,
    sessionLabel,
    mandatoryExitAt: exitIso,
    rationale: `Outside ${minDays}-${maxDays}d window (${daysUntil}d left).`,
  };
}

export const scanPreEarningsIvHarvester = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
      "unauthenticated",
      "The function must be called while authenticated."
    );
  }
  const symbol = typeof request.data?.symbol === "string" ?
    request.data.symbol.trim().toUpperCase() : "";
  const nextEarningsDate = typeof request.data?.nextEarningsDate === "string" ?
    request.data.nextEarningsDate.trim() : "";
  if (!/^[A-Z0-9.-]{1,10}$/.test(symbol) || !nextEarningsDate) {
    throw new HttpsError(
      "invalid-argument",
      "Valid symbol and nextEarningsDate are required."
    );
  }
  return evaluatePreEarningsIvHarvester({
    symbol,
    nextEarningsDate,
    timing: typeof request.data?.timing === "string" ?
      request.data.timing : null,
    hasOpenPosition: request.data?.hasOpenPosition === true,
    preferStraddle: request.data?.preferStraddle === true,
    entryMinDays: typeof request.data?.entryMinDays === "number" ?
      request.data.entryMinDays : 10,
    entryMaxDays: typeof request.data?.entryMaxDays === "number" ?
      request.data.entryMaxDays : 14,
    exitHoursBefore: typeof request.data?.exitHoursBefore === "number" ?
      request.data.exitHoursBefore : 24,
  });
});
