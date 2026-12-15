import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import * as alphaagent from "./alpha-agent";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import { POPULAR_SYMBOLS } from "./sentiment-analysis";
import { ALL_STOCKS } from "./stock-list";
import { getMarketData } from "./market-data";
import { evaluateSectorVelocityGate } from "./sector-velocity";

const db = getFirestore();

const STALE_DATA_DISCLAIMER =
  "This signal was calculated using cached market data that may be " +
  "outdated. Confirm current market conditions before making a trading " +
  "decision.";
const CALCULATION_ERROR_DISCLAIMER =
  "The latest signal calculation could not be completed. The displayed " +
  "signal may be outdated; confirm current market conditions before making " +
  "a trading decision.";

/**
 * Merges user-facing calculation diagnostics into an existing signal.
 * Avoids creating an incomplete signal document before the first success.
 * @param {string} symbol Instrument symbol.
 * @param {string} interval Signal interval.
 * @param {Record<string, unknown>} values Diagnostic values to merge.
 * @return {Promise<void>}
 */
async function updateExistingSignalDiagnostics(
  symbol: string,
  interval: string,
  values: Record<string, unknown>
) {
  const signalDocId = interval === "1d" ? symbol : `${symbol}_${interval}`;
  const docRef = db.doc(`signals/${signalDocId}`);

  try {
    const updates = Object.fromEntries(
      Object.entries(values).map(([key, value]) => [
        `diagnostics.${key}`,
        value,
      ])
    );
    await docRef.update(updates);
  } catch (error) {
    const errorCode = (error as { code?: string | number })?.code;
    if (errorCode === 5 || errorCode === "not-found") return;
    logger.warn(`Failed to update calculation diagnostics for ${symbol}`, {
      interval,
      error,
    });
  }
}

// getMarketData moved to market-data.ts

export interface EarningsBlackoutEvaluation {
  isBlocked: boolean;
  rejectionReason: string | null;
  nextEarningsDate: string | null;
  sessionLabel: string;
  daysUntil: number | null;
}

/**
 * Evaluates whether a symbol falls inside the pre-earnings blackout window.
 * @param {object} params Blackout parameters.
 * @return {EarningsBlackoutEvaluation} Blackout evaluation result.
 */
export function evaluateEarningsBlackout(params: {
  enabled: boolean;
  blackoutDays: number;
  nextEarningsDate?: string | null;
  timing?: string | null;
  failClosedOnMissingDate?: boolean;
  nowMs?: number;
}): EarningsBlackoutEvaluation {
  const rawTiming = (params.timing || "").toLowerCase().trim();
  const sessionLabel =
    rawTiming === "am" || rawTiming === "bmo" ?
      "Before Open" :
      (rawTiming === "pm" || rawTiming === "amc" ? "After Close" : "TBD");

  if (!params.enabled) {
    return {
      isBlocked: false,
      rejectionReason: null,
      nextEarningsDate: params.nextEarningsDate || null,
      sessionLabel,
      daysUntil: null,
    };
  }

  if (!params.nextEarningsDate) {
    if (params.failClosedOnMissingDate) {
      return {
        isBlocked: true,
        rejectionReason: "Earnings date unavailable (fail-closed)",
        nextEarningsDate: null,
        sessionLabel,
        daysUntil: null,
      };
    }
    return {
      isBlocked: false,
      rejectionReason: null,
      nextEarningsDate: null,
      sessionLabel,
      daysUntil: null,
    };
  }

  const parsed = new Date(params.nextEarningsDate);
  if (Number.isNaN(parsed.getTime())) {
    return {
      isBlocked: Boolean(params.failClosedOnMissingDate),
      rejectionReason: params.failClosedOnMissingDate ?
        "Invalid earnings date (fail-closed)" : null,
      nextEarningsDate: null,
      sessionLabel,
      daysUntil: null,
    };
  }

  const now = new Date(params.nowMs ?? Date.now());
  const todayUtc = Date.UTC(
    now.getUTCFullYear(), now.getUTCMonth(), now.getUTCDate()
  );
  const reportUtc = Date.UTC(
    parsed.getUTCFullYear(), parsed.getUTCMonth(), parsed.getUTCDate()
  );
  const daysUntil = Math.round((reportUtc - todayUtc) / 86400000);
  const windowDays = Math.max(0, Math.floor(params.blackoutDays));

  if (daysUntil >= 0 && daysUntil <= windowDays) {
    const unit = daysUntil === 1 ? "day" : "days";
    return {
      isBlocked: true,
      rejectionReason: `Earnings announcement in ${daysUntil} ${unit}`,
      nextEarningsDate: parsed.toISOString(),
      sessionLabel,
      daysUntil,
    };
  }

  return {
    isBlocked: false,
    rejectionReason: null,
    nextEarningsDate: parsed.toISOString(),
    sessionLabel,
    daysUntil,
  };
}

export interface MacroCatalystEventInput {
  type: string;
  label?: string;
  scheduledAtMs: number;
  easternTimeLabel?: string;
  source?: string;
}

export interface MacroEventBlackoutEvaluation {
  isBlocked: boolean;
  rejectionReason: string | null;
  macroCatalyst: MacroCatalystEventInput | null;
}

/**
 * Computes the UTC ms of the nth Sunday of a month.
 * @param {number} year UTC year.
 * @param {number} monthZeroBased 0-indexed month.
 * @param {number} nth 1-indexed occurrence.
 * @param {number} hourUtc UTC hour.
 * @return {number} UTC timestamp in ms.
 */
function nthSundayUtc(
  year: number,
  monthZeroBased: number,
  nth: number,
  hourUtc: number
): number {
  const first = new Date(Date.UTC(year, monthZeroBased, 1, hourUtc));
  const offset = (7 - first.getUTCDay()) % 7;
  const day = 1 + offset + (nth - 1) * 7;
  return Date.UTC(year, monthZeroBased, day, hourUtc);
}

/**
 * Returns true when utcMs falls inside US Eastern Daylight Time.
 * @param {number} utcMs UTC timestamp in ms.
 * @return {boolean} Whether EDT is active.
 */
function isUsEasternDstMs(utcMs: number): boolean {
  const d = new Date(utcMs);
  const year = d.getUTCFullYear();
  const start = nthSundayUtc(year, 2, 2, 7);
  const end = nthSundayUtc(year, 10, 1, 6);
  return utcMs >= start && utcMs < end;
}

/**
 * Converts an Eastern Time wall-clock timestamp to UTC ms.
 * @param {number} year Calendar year.
 * @param {number} monthZeroBased 0-indexed month.
 * @param {number} day Day of month.
 * @param {number} hourEt Hour in ET.
 * @param {number} minuteEt Minute in ET.
 * @return {number} UTC timestamp in ms.
 */
function easternToUtcMs(
  year: number,
  monthZeroBased: number,
  day: number,
  hourEt: number,
  minuteEt: number
): number {
  const estGuess = Date.UTC(year, monthZeroBased, day, hourEt + 5, minuteEt);
  if (isUsEasternDstMs(estGuess)) {
    return Date.UTC(year, monthZeroBased, day, hourEt + 4, minuteEt);
  }
  return estGuess;
}

/**
 * Returns the day of month for the nth weekday.
 * @param {number} year Calendar year.
 * @param {number} monthZeroBased 0-indexed month.
 * @param {number} weekday Day of week (0-6).
 * @param {number} nth 1-indexed occurrence.
 * @return {number} Day of month.
 */
function nthWeekdayOfMonth(
  year: number,
  monthZeroBased: number,
  weekday: number,
  nth: number
): number {
  const first = new Date(Date.UTC(year, monthZeroBased, 1));
  const offset = (weekday - first.getUTCDay() + 7) % 7;
  return 1 + offset + (nth - 1) * 7;
}

/**
 * Returns the day of month for the last weekday.
 * @param {number} year Calendar year.
 * @param {number} monthZeroBased 0-indexed month.
 * @param {number} weekday Day of week (0-6).
 * @return {number} Day of month.
 */
function lastWeekdayOfMonth(
  year: number,
  monthZeroBased: number,
  weekday: number
): number {
  const last = new Date(Date.UTC(year, monthZeroBased + 1, 0));
  const offset = (last.getUTCDay() - weekday + 7) % 7;
  return last.getUTCDate() - offset;
}

/**
 * Generates deterministic Tier-1 US macro catalyst timestamps around nowMs.
 * @param {number} nowMs Current UTC timestamp in milliseconds.
 * @return {MacroCatalystEventInput[]} Upcoming/recent Tier-1 catalysts.
 */
export function generateDeterministicMacroCatalysts(
  nowMs: number = Date.now()
): MacroCatalystEventInput[] {
  const base = new Date(nowMs);
  const events: MacroCatalystEventInput[] = [];
  for (let delta = -1; delta <= 1; delta++) {
    const d = new Date(Date.UTC(
      base.getUTCFullYear(),
      base.getUTCMonth() + delta,
      1
    ));
    const year = d.getUTCFullYear();
    const month = d.getUTCMonth();

    let nfpDay = nthWeekdayOfMonth(year, month, 5, 1);
    if ((month === 0 && nfpDay === 1) || (month === 6 && nfpDay === 4)) {
      nfpDay += 7;
    }
    events.push({
      type: "NFP",
      label: "Non-Farm Payrolls",
      scheduledAtMs: easternToUtcMs(year, month, nfpDay, 8, 30),
      source: "Deterministic US Macro Calendar",
    });

    const cpiDay = nthWeekdayOfMonth(year, month, 3, 2);
    events.push({
      type: "CPI",
      label: "US CPI Release",
      scheduledAtMs: easternToUtcMs(year, month, cpiDay, 8, 30),
      source: "Deterministic US Macro Calendar",
    });

    const pceDay = lastWeekdayOfMonth(year, month, 5);
    events.push({
      type: "PCE",
      label: "Core PCE Print",
      scheduledAtMs: easternToUtcMs(year, month, pceDay, 8, 30),
      source: "Deterministic US Macro Calendar",
    });

    if (month === 2 || month === 5 || month === 8 || month === 11) {
      const opexDay = nthWeekdayOfMonth(year, month, 5, 3);
      events.push({
        type: "OPEX",
        label: "Triple Witching OPEX",
        scheduledAtMs: easternToUtcMs(year, month, opexDay, 16, 0),
        source: "Deterministic US Macro Calendar",
      });
    }

    if (new Set([0, 2, 4, 5, 6, 8, 10, 11]).has(month)) {
      const nth = month === 4 || month === 10 ? 1 : 3;
      const fomcDay = nthWeekdayOfMonth(year, month, 3, nth);
      events.push({
        type: "FOMC",
        label: "FOMC Rate Decision",
        scheduledAtMs: easternToUtcMs(year, month, fomcDay, 14, 0),
        source: "Deterministic US Macro Calendar",
      });
    }
  }
  return events.sort((a, b) => a.scheduledAtMs - b.scheduledAtMs);
}

/**
 * Evaluates whether nowMs falls inside a Tier-1 macro catalyst blackout.
 * @param {object} params Macro blackout parameters.
 * @return {MacroEventBlackoutEvaluation} Blackout evaluation result.
 */
export function evaluateMacroEventBlackout(params: {
  enabled: boolean;
  preEventMinutes: number;
  postEventMinutes: number;
  catalysts?: MacroCatalystEventInput[] | null;
  nowMs?: number;
}): MacroEventBlackoutEvaluation {
  if (!params.enabled) {
    return {
      isBlocked: false,
      rejectionReason: null,
      macroCatalyst: null,
    };
  }

  const nowMs = params.nowMs ?? Date.now();
  const preMin = Number.isFinite(params.preEventMinutes) ?
    Math.min(240, Math.max(0, Math.floor(params.preEventMinutes))) : 60;
  const postMin = Number.isFinite(params.postEventMinutes) ?
    Math.min(240, Math.max(0, Math.floor(params.postEventMinutes))) : 30;
  const preMs = preMin * 60000;
  const postMs = postMin * 60000;

  const events = Array.isArray(params.catalysts) &&
    params.catalysts.length > 0 ?
    params.catalysts :
    generateDeterministicMacroCatalysts(nowMs);

  for (const event of events) {
    if (!event || !Number.isFinite(event.scheduledAtMs)) continue;
    if (nowMs >= event.scheduledAtMs - preMs &&
        nowMs <= event.scheduledAtMs + postMs) {
      const label = event.label || event.type || "Macro Catalyst";
      return {
        isBlocked: true,
        rejectionReason:
          `Macro Catalyst Blackout: ${label} ` +
          `(window -${preMin}m/+${postMin}m)`,
        macroCatalyst: event,
      };
    }
  }

  return {
    isBlocked: false,
    rejectionReason: null,
    macroCatalyst: null,
  };
}

/**
 * Executes a trade proposal based on agentic analysis.
 * @param {any} request The callable request object.
 * @return {Promise<object>} The trade proposal result.
 */
export async function performTradeProposal(request: any) {
  const rawMacroPolicy = request.data.macroRiskOffPolicy;
  const macroRiskOffPolicy =
    rawMacroPolicy === "ignore" ||
    rawMacroPolicy === "reduceSize" ||
    rawMacroPolicy === "blockEntries" ?
      rawMacroPolicy :
      (request.data.reduceSizeOnRiskOff ? "reduceSize" : "ignore");
  const rawRiskOffReduction = request.data.riskOffSizeReduction;
  const rawSizingMode = request.data.positionSizingMode;
  const positionSizingMode =
    rawSizingMode === "fixedShares" ||
    rawSizingMode === "targetDollar" ||
    rawSizingMode === "dynamicRisk" ?
      rawSizingMode :
      (request.data.enableDynamicPositionSizing ?
        "dynamicRisk" : "fixedShares");
  const rawLimitMode = request.data.positionLimitMode;
  const positionLimitMode =
    rawLimitMode === "maxPercent" ? "maxPercent" : "maxShares";
  const config = {
    smaPeriodFast: request.data.smaPeriodFast || 10,
    smaPeriodSlow: request.data.smaPeriodSlow || 30,
    tradeQuantity: request.data.tradeQuantity || 1,
    positionSizingMode,
    positionLimitMode,
    targetDollarAllocation:
      typeof request.data.targetDollarAllocation === "number" ?
        request.data.targetDollarAllocation : 500,
    maxPositionSize: request.data.maxPositionSize || 100,
    maxPortfolioConcentration: request.data.maxPortfolioConcentration || 0.5,
    totalCapitalBudgetPercent:
      typeof request.data.totalCapitalBudgetPercent === "number" ?
        request.data.totalCapitalBudgetPercent : 0.5,
    enableDynamicPositionSizing:
      positionSizingMode === "dynamicRisk" ||
      request.data.enableDynamicPositionSizing || false,
    riskPerTrade: request.data.riskPerTrade || 0.01,
    atrMultiplier: request.data.atrMultiplier || 2,
    rsiPeriod: request.data.rsiPeriod || 14,
    rocPeriod: request.data.rocPeriod || 9,
    enableSectorLimits: request.data.enableSectorLimits || false,
    maxSectorExposure: request.data.maxSectorExposure || 0.2,
    enableCorrelationChecks: request.data.enableCorrelationChecks || false,
    maxCorrelation: request.data.maxCorrelation || 0.8,
    enableVolatilityFilters: request.data.enableVolatilityFilters || false,
    minVolatility: request.data.minVolatility || 0,
    maxVolatility: request.data.maxVolatility || 100,
    enableDrawdownProtection: request.data.enableDrawdownProtection || false,
    maxDrawdown: request.data.maxDrawdown || 0.2,
    reduceSizeOnRiskOff: macroRiskOffPolicy === "reduceSize",
    macroRiskOffPolicy,
    riskOffSizeReduction:
      typeof rawRiskOffReduction === "number" &&
      Number.isFinite(rawRiskOffReduction) ?
        Math.min(1, Math.max(0, rawRiskOffReduction)) : 0.5,
    skipSignalUpdate: request.data.skipSignalUpdate || false,
    skipRiskGuard: request.data.skipRiskGuard || false,
    earningsBlackoutEnabled:
      request.data.earningsBlackoutEnabled ?? false,
    earningsBlackoutDays:
      typeof request.data.earningsBlackoutDays === "number" &&
      Number.isFinite(request.data.earningsBlackoutDays) ?
        Math.max(0, Math.floor(request.data.earningsBlackoutDays)) : 3,
    macroEventBlackoutEnabled:
      request.data.macroEventBlackoutEnabled ?? false,
    macroPreEventMinutes:
      typeof request.data.macroPreEventMinutes === "number" &&
      Number.isFinite(request.data.macroPreEventMinutes) ?
        Math.min(240, Math.max(0,
          Math.floor(request.data.macroPreEventMinutes))) : 60,
    macroPostEventMinutes:
      typeof request.data.macroPostEventMinutes === "number" &&
      Number.isFinite(request.data.macroPostEventMinutes) ?
        Math.min(240, Math.max(0,
          Math.floor(request.data.macroPostEventMinutes))) : 30,
    enableSectorBreadthFilter:
      Boolean(request.data.enableSectorBreadthFilter ?? false),
    tradingMode: request.data.tradingMode || "systematic",
    marketDataCacheOnly: request.data.marketDataCacheOnly || false,
    gexCacheOnly: request.data.gexCacheOnly ?? true,
    ...(request.data.enabledIndicators !== undefined ? {
      enabledIndicators: request.data.enabledIndicators,
    } : {}),
  };

  logger.info("Initiated Trade Proposal for symbol " +
    `${request.data.symbol}`, config, { structuredData: true });

  const symbol = request.data.symbol || "SPY";
  const interval = request.data.interval || "1d";
  const range = request.data.range;
  const portfolioState = request.data.portfolioState || {};
  const lastAttemptAt = Date.now();

  if (config.macroEventBlackoutEnabled) {
    const macroBlackout = evaluateMacroEventBlackout({
      enabled: true,
      preEventMinutes: config.macroPreEventMinutes,
      postEventMinutes: config.macroPostEventMinutes,
      catalysts: Array.isArray(request.data.macroCatalysts) ?
        request.data.macroCatalysts : undefined,
    });
    if (macroBlackout.isBlocked) {
      return {
        status: "rejected",
        rejectionReason: macroBlackout.rejectionReason,
        macroBlackoutActive: true,
        macroCatalyst: macroBlackout.macroCatalyst,
      };
    }
  }

  if (config.earningsBlackoutEnabled) {
    const blackout = evaluateEarningsBlackout({
      enabled: true,
      blackoutDays: config.earningsBlackoutDays,
      nextEarningsDate: request.data.nextEarningsDate,
      timing: request.data.earningsTiming,
      failClosedOnMissingDate:
        request.data.failClosedOnMissingEarnings === true,
    });
    if (blackout.isBlocked) {
      return {
        status: "rejected",
        rejectionReason: blackout.rejectionReason,
        earningsBlackoutActive: true,
        nextEarningsDate: blackout.nextEarningsDate,
        earningsSession: blackout.sessionLabel,
      };
    }
  }

  if (config.enableSectorBreadthFilter) {
    let sectorSnapshot = request.data.sectorBreadth ?? null;
    if (!sectorSnapshot) {
      try {
        const latestMacro = await db.collection("macro_assessments")
          .orderBy("timestamp", "desc")
          .limit(1)
          .get();
        if (!latestMacro.empty) {
          sectorSnapshot = latestMacro.docs[0].data()?.sectorBreadth ?? null;
        }
      } catch (_) {
        // Non-fatal if macro_assessments snapshot is unavailable.
      }
    }
    const sectorGate = evaluateSectorVelocityGate({
      enabled: true,
      symbol,
      sectorHint: request.data.sector ?? null,
      snapshot: sectorSnapshot,
    });
    if (sectorGate.isBlocked) {
      return {
        status: "rejected",
        rejectionReason: sectorGate.rejectionReason,
        sectorBreadthBlocked: true,
        sectorAlignment: sectorGate.alignment,
        sectorEtf: sectorGate.sectorEtf,
        sectorVelocityScore: sectorGate.velocityScore,
      };
    }
  }

  await updateExistingSignalDiagnostics(symbol, interval, {
    lastAttemptAt,
    calculationStatus: "running",
    warning: null,
  });

  // Delegate to Alpha agent implementation which will call RiskGuard internally
  try {
    const marketData = await getMarketData(symbol,
      config.smaPeriodFast, config.smaPeriodSlow, interval, range,
      config.marketDataCacheOnly);
    if (!Array.isArray(marketData?.closes) || marketData.closes.length === 0) {
      throw new Error(`No usable ${interval} market data for ${symbol}`);
    }
    const result = await alphaagent.handleAlphaTask(marketData,
      portfolioState, config, interval);

    const completedAt = Date.now();
    const metadata = marketData?.metadata || {};
    const hasUsableMarketData = Array.isArray(marketData?.closes) &&
      marketData.closes.length > 0;
    const calculationFailed = result?.status === "error" ||
      !hasUsableMarketData;
    const usedStaleCache = metadata.usedStaleCache === true;

    await updateExistingSignalDiagnostics(symbol, interval, {
      lastAttemptAt,
      ...(calculationFailed ? {} : {
        lastSuccessfulCalculationAt: completedAt,
      }),
      marketDataAsOf: metadata.marketDataAsOf || null,
      usedStaleCache,
      dataSource: metadata.dataSource || "unknown",
      calculationStatus: calculationFailed ? "failed" :
        (usedStaleCache ? "stale_data" : "success"),
      warning: calculationFailed ? CALCULATION_ERROR_DISCLAIMER :
        (usedStaleCache ? STALE_DATA_DISCLAIMER : null),
      interval,
      barCount: marketData?.closes?.length || 0,
    });

    return result;
  } catch (err) {
    logger.error("Error in initiateTradeProposal", err);
    await updateExistingSignalDiagnostics(symbol, interval, {
      lastAttemptAt,
      calculationStatus: "failed",
      warning: CALCULATION_ERROR_DISCLAIMER,
      interval,
    });
    return { status: "error", message: (err as Error).message || String(err) };
  }
}

export const initiateTradeProposal = onCall({
  secrets: ["TWELVE_DATA_API_KEY", "GEMINI_API_KEY"],
}, async (request) => {
  if (!request.auth) {
    throw new HttpsError(
      "unauthenticated",
      "Authentication is required to initiate trade proposals."
    );
  }
  return performTradeProposal({
    ...request,
    data: {
      ...request.data,
      gexCacheOnly: true,
    },
  });
});

const AUTO_TRADE_DIAGNOSTIC_PHASES = new Set([
  "started", "completed", "blocked", "failed",
]);
const AUTO_TRADE_DIAGNOSTIC_TRIGGERS = new Set([
  "foreground", "background", "manual",
]);
const AUTO_TRADE_DIAGNOSTIC_REASONS = new Set([
  "cycle_started", "cycle_completed", "cycle_error", "cycle_in_progress",
  "lease_unavailable", "lease_held", "lease_claim_failed",
  "missing_user_document", "emergency_stop", "missing_dependencies",
  "auto_trade_disabled", "missing_live_account", "quote_source_unavailable",
  "quote_service_unavailable", "oauth_unavailable", "account_unavailable",
  "market_closed", "stale_quote", "config_missing", "cycle_blocked",
  "no_signals", "no_qualified_signals", "signal_fetch_failed",
]);
const AUTO_TRADE_DIAGNOSTIC_COUNTERS = [
  "signalsFetched", "signalsEvaluated", "signalsAccepted", "ordersExecuted",
  "positionsMonitored", "exitsExecuted", "durationMs",
] as const;

/**
 * Receives a small, sanitized client cycle summary for Cloud Logging.
 * No symbols, prices, quantities, portfolio data, or credentials are accepted.
 * @param {any} request The callable request.
 * @return {object} Whether the diagnostic event was recorded.
 */
export const logAgenticTradingCycle = onCall(async (request) => {
  if (!request.auth) {
    throw new HttpsError(
      "unauthenticated",
      "Authentication is required to log an auto-trade cycle."
    );
  }

  const data = request.data;
  if (!data || typeof data !== "object" || Array.isArray(data)) {
    throw new HttpsError("invalid-argument", "Cycle diagnostics are required.");
  }

  const { phase, trigger, reason, cycleId } = data;
  if (typeof cycleId !== "string" ||
      !/^[A-Za-z0-9_-]{8,80}$/.test(cycleId) ||
      !AUTO_TRADE_DIAGNOSTIC_PHASES.has(phase) ||
      !AUTO_TRADE_DIAGNOSTIC_TRIGGERS.has(trigger) ||
      !AUTO_TRADE_DIAGNOSTIC_REASONS.has(reason)) {
    throw new HttpsError(
      "invalid-argument",
      "Invalid cycle diagnostic fields."
    );
  }

  if (data.paperMode !== undefined && typeof data.paperMode !== "boolean") {
    throw new HttpsError("invalid-argument", "paperMode must be a boolean.");
  }
  if (data.tradingMode !== undefined &&
      !["systematic", "reasoning"].includes(data.tradingMode)) {
    throw new HttpsError("invalid-argument", "Invalid trading mode.");
  }
  if (data.quoteSource !== undefined &&
      !["selectedBrokerage", "robinhood", "schwab"].includes(
        data.quoteSource
      )) {
    throw new HttpsError("invalid-argument", "Invalid quote source.");
  }

  const counters: Record<string, number> = {};
  for (const field of AUTO_TRADE_DIAGNOSTIC_COUNTERS) {
    const value = data[field];
    if (value === undefined) continue;
    const maximum = field === "durationMs" ? 300000 : 10000;
    if (!Number.isInteger(value) || value < 0 || value > maximum) {
      throw new HttpsError("invalid-argument", `Invalid ${field}.`);
    }
    counters[field] = value;
  }

  logger.info("Agentic trading cycle diagnostics", {
    uid: request.auth.uid,
    cycleId,
    phase,
    trigger,
    reason,
    ...(data.paperMode !== undefined ? { paperMode: data.paperMode } : {}),
    ...(data.tradingMode ? { tradingMode: data.tradingMode } : {}),
    ...(data.quoteSource ? { quoteSource: data.quoteSource } : {}),
    ...counters,
  });

  return { recorded: true };
});

/**
 * Seeds the charts collection with chart documents for popular
 * symbols. This can be run manually to ensure all popular symbols are
 * monitored.
 */
export const seedAgenticTrading = onCall({
  secrets: ["TWELVE_DATA_API_KEY", "GEMINI_API_KEY"],
}, async (request) => {
  if (!request.auth) {
    throw new HttpsError(
      "unauthenticated",
      "Authentication is required to seed agentic trading."
    );
  }
  if (request.auth.token?.role !== "admin") {
    throw new HttpsError(
      "permission-denied",
      "Only admin users can seed agentic trading."
    );
  }
  const inputSymbols = request.data.symbols;
  const useFullList = request.data.full === true;

  let targetSymbols: string[] = [];

  if (inputSymbols && Array.isArray(inputSymbols)) {
    targetSymbols = inputSymbols;
  } else if (useFullList) {
    targetSymbols = Array.from(new Set([...POPULAR_SYMBOLS, ...ALL_STOCKS]));
  } else {
    // Default to strict popular list unless full requested
    targetSymbols = POPULAR_SYMBOLS;
  }

  let addedCount = 0;
  const errors: any[] = [];
  let processedCount = 0;

  logger.info("Seeding agentic trading for " + targetSymbols.length +
    " symbols");

  // Process in chunks of 50 to avoid limits
  const CHUNK_SIZE = 50;
  for (let i = 0; i < targetSymbols.length; i += CHUNK_SIZE) {
    const chunk = targetSymbols.slice(i, i + CHUNK_SIZE);
    const promises = chunk.map(async (symbol) => {
      const docRef = db.doc(`charts/${symbol}`);
      try {
        const doc = await docRef.get();
        if (!doc.exists) {
          // Create an empty placeholder
          // the cron job or getMarketData will populate it
          await docRef.set({
            symbol,
            created: FieldValue.serverTimestamp(),
            seeded: true,
            chart: null, // Explicitly null to force cache miss
          });
          logger.info(`Created chart document for ${symbol}`);
          return 1;
        }
        return 0;
      } catch (e) {
        logger.error(`Error checking/creating ${symbol}`, e);
        errors.push({ symbol, error: String(e) });
        return 0;
      }
    });

    const results = await Promise.all(promises);
    addedCount += results.reduce<number>((a, b) => a + b, 0);
    processedCount += chunk.length;
    logger.info(`Processed ${processedCount}/${targetSymbols.length}`);
  }

  return {
    status: "success",
    addedCount,
    totalProcessed: targetSymbols.length,
    errors,
  };
});
