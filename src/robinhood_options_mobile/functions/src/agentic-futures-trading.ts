import { onCall, HttpsError } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import * as logger from "firebase-functions/logger";
import { getFirestore } from "firebase-admin/firestore";
import * as indicators from "./technical-indicators";
import * as riskguard from "./riskguard-agent";
import { getMarketData } from "./market-data";
import { evaluateMacroEventBlackout } from "./agentic-trading";

const db = getFirestore();

/**
 * Recursively replaces non-finite numbers (NaN, Infinity) with null so
 * Firebase callable JSON serialization never fails with INTERNAL.
 * @param {any} value Value to sanitize.
 * @return {any} JSON-safe value.
 */
function sanitizeForJson(value: any): any {
  if (typeof value === "number") {
    return Number.isFinite(value) ? value : null;
  }
  if (Array.isArray(value)) {
    return value.map(sanitizeForJson);
  }
  if (value && typeof value === "object" && !(value instanceof Date)) {
    const out: Record<string, any> = {};
    for (const [k, v] of Object.entries(value)) {
      if (v !== undefined) {
        out[k] = sanitizeForJson(v);
      }
    }
    return out;
  }
  return value;
}

const ALLOWED_INTERVALS = new Set([
  "1m", "5m", "15m", "30m", "1h", "1d", "1wk", "1mo",
]);
// Prevent path traversal and limit contract ID / symbol formats
const VALID_CONTRACT_REGEX = /^[A-Za-z0-9_.-]{1,64}$/;
const VALID_SYMBOL_REGEX = /^[A-Za-z0-9_=.^/-]{1,64}$/;

interface FuturesSignalConfig {
  tradeQuantity?: number;
  maxContracts?: number;
  maxNotional?: number;
  maxDailyLoss?: number;
  minSignalStrength?: number;
  requireAllIndicatorsGreen?: boolean;
  rsiPeriod?: number;
  rocPeriod?: number;
  smaPeriodFast?: number;
  smaPeriodSlow?: number;
  marketIndexSymbol?: string;
  enabledIndicators?: Record<string, boolean>;
  enableDynamicPositionSizing?: boolean;
  riskPerTrade?: number;
  atrMultiplier?: number;
  skipRiskGuard?: boolean;
  skipSignalUpdate?: boolean;
  multiIntervalAnalysis?: boolean;
  contractMultiplier?: number;
  stopLossPct?: number;
  takeProfitPct?: number;
  trailingStopEnabled?: boolean;
  trailingStopAtrMultiplier?: number;
  macroRiskOffPolicy?: "ignore" | "reduceSize" | "blockEntries";
  riskOffSizeReduction?: number;
  macroEventBlackoutEnabled?: boolean;
  macroPreEventMinutes?: number;
  macroPostEventMinutes?: number;
}

/**
 * Resolves the effective futures entry direction while respecting the user's
 * configured minSignalStrength below the default 70/30 consensus band.
 *
 * Exact 50/50 ties always remain HOLD so neutral markets never fire coin-flip
 * trades.
 *
 * @param {string} baseSignal Consensus signal from indicators.
 * @param {number} signalStrength Normalized strength (0-100).
 * @param {number} minSignalStrength Configured minimum strength threshold.
 * @param {string} baseReason Original consensus summary.
 * @return {object} Resolved signal and reason.
 */
export function resolveFuturesConsensusSignal(
  baseSignal: "BUY" | "SELL" | "HOLD",
  signalStrength: number,
  minSignalStrength: number,
  baseReason: string
): { signal: "BUY" | "SELL" | "HOLD"; reason: string } {
  const sellThreshold = 100 - minSignalStrength;
  if (baseSignal === "HOLD" && minSignalStrength > 0) {
    if (signalStrength > 50 && signalStrength >= minSignalStrength) {
      return {
        signal: "BUY",
        reason:
          `Consensus BUY (Strength ${signalStrength} >= ` +
          `min ${minSignalStrength}): ${baseReason}`,
      };
    }
    if (signalStrength < 50 && signalStrength <= sellThreshold) {
      return {
        signal: "SELL",
        reason:
          `Consensus SELL (Strength ${signalStrength} <= ` +
          `${sellThreshold}): ${baseReason}`,
      };
    }
  }
  if (baseSignal === "BUY" && signalStrength < minSignalStrength) {
    return {
      signal: "HOLD",
      reason:
        `Signal strength ${signalStrength} below minimum ${minSignalStrength}`,
    };
  }
  if (baseSignal === "SELL" && signalStrength > sellThreshold) {
    return {
      signal: "HOLD",
      reason:
        `Signal strength ${signalStrength} above max SELL threshold ` +
        `${sellThreshold}`,
    };
  }
  return { signal: baseSignal, reason: baseReason };
}

/**
 * Build and evaluate a futures signal from market data and config.
 * @param {any} request Callable request payload.
 * @return {Promise<object>} Signal evaluation result.
 */
export async function performFuturesSignal(request: any) {
  const data = request.data || {};
  const symbol = data.symbol as string;
  const contractId = data.contractId as string;
  const interval = (data.interval as string) || "1h";
  const config: FuturesSignalConfig = data.config || {};
  const portfolioState = data.portfolioState || {};

  if (
    typeof symbol !== "string" ||
    !VALID_SYMBOL_REGEX.test(symbol) ||
    typeof contractId !== "string" ||
    !VALID_CONTRACT_REGEX.test(contractId) ||
    !ALLOWED_INTERVALS.has(interval) ||
    contractId === "futures_watchlist"
  ) {
    throw new HttpsError(
      "invalid-argument",
      "Invalid or disallowed symbol, contractId, or interval."
    );
  }

  const override = data.marketDataOverride;
  const hasValidOverride =
    override &&
    Array.isArray(override.closes) &&
    override.closes.length >= 30 &&
    Array.isArray(override.opens) &&
    Array.isArray(override.highs) &&
    Array.isArray(override.lows) &&
    Array.isArray(override.volumes);

  const marketData = hasValidOverride ?
    {
      opens: (override.opens as number[]).map(Number),
      highs: (override.highs as number[]).map(Number),
      lows: (override.lows as number[]).map(Number),
      closes: (override.closes as number[]).map(Number),
      volumes: (override.volumes as number[]).map(Number),
      currentPrice: Number(
        override.currentPrice ??
        override.closes[override.closes.length - 1]
      ),
      dataSource: "robinhood_override",
    } :
    await getMarketData(
      symbol,
      config.smaPeriodFast || 10,
      config.smaPeriodSlow || 30,
      interval
    );

  if (!marketData.closes || marketData.closes.length < 30) {
    const barCount = marketData.closes?.length ?? 0;
    return {
      status: "rejected",
      reason: `Insufficient market data (${barCount} bars, need >= 30) ` +
        `for ${symbol}`,
      barCount,
      proposal: {
        symbol,
        contractId,
        action: "HOLD",
        quantity: 0,
        price: marketData.currentPrice ?? 0,
        notional: 0,
        contractMultiplier: config.contractMultiplier || 1,
        interval,
        reason: `Insufficient market data (${barCount} bars)`,
      },
    };
  }

  const rawIndexSymbol = config.marketIndexSymbol || "ES=F";
  // Map Yahoo futures index symbols (e.g. ES=F) to SPY for fresh Twelve Data
  // daily regime lookups without hitting 404 -> Yahoo 429 fallbacks.
  const marketIndexSymbol =
    rawIndexSymbol.toUpperCase() === "ES=F" ? "SPY" : rawIndexSymbol;
  const marketIndexData = await getMarketData(
    marketIndexSymbol,
    config.smaPeriodFast || 10,
    config.smaPeriodSlow || 30,
    "1d"
  );

  const enabledIndicators = config.enabledIndicators ?
    Object.entries(config.enabledIndicators)
      .filter(([, v]) => v === true)
      .map(([k]) => k) :
    undefined;

  const multiIndicatorResult = indicators.evaluateAllIndicators(
    {
      opens: marketData.opens,
      highs: marketData.highs,
      lows: marketData.lows,
      closes: marketData.closes,
      volumes: marketData.volumes,
    },
    marketIndexData,
    {
      rsiPeriod: config.rsiPeriod,
      rocPeriod: config.rocPeriod,
      marketFastPeriod: config.smaPeriodFast,
      marketSlowPeriod: config.smaPeriodSlow,
      enabledIndicators,
    }
  );

  const minSignalStrength = config.minSignalStrength ?? 0;
  const resolved = resolveFuturesConsensusSignal(
    multiIndicatorResult.overallSignal,
    multiIndicatorResult.signalStrength,
    minSignalStrength,
    multiIndicatorResult.reason
  );
  let overallSignal = resolved.signal;
  let reason = resolved.reason;

  // Enforce requireAllIndicatorsGreen when configured
  if (config.requireAllIndicatorsGreen && overallSignal !== "HOLD") {
    const activeEntries = Object.entries(multiIndicatorResult.indicators)
      .filter(([key]) =>
        !enabledIndicators || enabledIndicators.includes(key)
      );
    const allAgree = activeEntries.every(
      ([, ind]) => (ind as any)?.signal === overallSignal
    );
    if (!allAgree) {
      const priorSignal = overallSignal;
      overallSignal = "HOLD";
      reason = `Not all enabled indicators agree with ${priorSignal}`;
    }
  }

  // Multi-interval confirmation (Expert mode)
  if (config.multiIntervalAnalysis && overallSignal !== "HOLD") {
    const higherInterval = interval === "15m" ?
      "1h" : interval === "1h" ? "1d" : null;
    if (higherInterval) {
      const higherData = await getMarketData(
        symbol,
        config.smaPeriodFast || 10,
        config.smaPeriodSlow || 30,
        higherInterval
      );
      const higherResult = indicators.evaluateAllIndicators(
        {
          opens: higherData.opens,
          highs: higherData.highs,
          lows: higherData.lows,
          closes: higherData.closes,
          volumes: higherData.volumes,
        },
        marketIndexData,
        {
          rsiPeriod: config.rsiPeriod,
          rocPeriod: config.rocPeriod,
          marketFastPeriod: config.smaPeriodFast,
          marketSlowPeriod: config.smaPeriodSlow,
          enabledIndicators,
        }
      );
      if (higherResult.overallSignal !== overallSignal) {
        const originalSignal = overallSignal;
        overallSignal = "HOLD";
        reason = `Higher timeframe ${higherInterval} ` +
          `(${higherResult.overallSignal}) disagrees with ${interval} ` +
          `(${originalSignal})`;
      }
    }
  }

  const rawLastPrice = marketData.currentPrice ??
    (marketData.closes.length > 0 ?
      marketData.closes[marketData.closes.length - 1] :
      0);
  // Normalize cent-quoted metals/grains (e.g. HG=F / MHG=F quoted in cents/lb)
  const upperSymbol = symbol.toUpperCase();
  const isCentsQuoted =
    (upperSymbol.startsWith("HG") ||
      upperSymbol.startsWith("MHG") ||
      upperSymbol.startsWith("ZC") ||
      upperSymbol.startsWith("ZW") ||
      upperSymbol.startsWith("ZS")) &&
    rawLastPrice > 50;
  const lastPrice = isCentsQuoted ? rawLastPrice / 100 : rawLastPrice;
  const contractMultiplier = config.contractMultiplier || 1;
  let quantity = config.tradeQuantity || 1;

  if (config.enableDynamicPositionSizing &&
    (overallSignal === "BUY" || overallSignal === "SELL") &&
    multiIndicatorResult.indicators.atr.value &&
    multiIndicatorResult.indicators.atr.value! > 0) {
    const accountValue = riskguard.calculatePortfolioValue(portfolioState);
    const dynamicQty = riskguard.calculateDynamicPositionSize(
      accountValue,
      config.riskPerTrade || 0.01,
      multiIndicatorResult.indicators.atr.value!,
      config.atrMultiplier || 2,
      contractMultiplier
    );
    if (dynamicQty > 0) {
      quantity = dynamicQty;
    }
  }

  // Server-side macro event blackout check (parity with Stock Auto-Trading)
  if (config.macroEventBlackoutEnabled) {
    const macroBlackout = evaluateMacroEventBlackout({
      enabled: true,
      preEventMinutes: config.macroPreEventMinutes ?? 60,
      postEventMinutes: config.macroPostEventMinutes ?? 30,
    });
    if (macroBlackout.isBlocked) {
      return {
        status: "rejected",
        reason: macroBlackout.rejectionReason ||
          "Blocked by macro event blackout window",
        macroBlackoutActive: true,
        macroCatalyst: macroBlackout.macroCatalyst,
        proposal: {
          symbol,
          contractId,
          action: "HOLD",
          quantity: 0,
          price: marketData.currentPrice ?? 0,
          notional: 0,
          contractMultiplier: config.contractMultiplier || 1,
          interval,
          reason: macroBlackout.rejectionReason,
        },
        multiIndicatorResult,
      };
    }
  }

  // Server-side macro Risk-Off policy (parity with client-side gate)
  const marketRegime =
    multiIndicatorResult.indicators.marketDirection?.signal === "SELL" ?
      "BEAR" :
      "BULL";
  const isRiskOff = marketRegime === "BEAR";
  let macroRiskOffApplied = false;
  if (isRiskOff &&
    (overallSignal === "BUY" || overallSignal === "SELL") &&
    config.macroRiskOffPolicy) {
    if (config.macroRiskOffPolicy === "blockEntries" &&
      overallSignal === "BUY") {
      overallSignal = "HOLD";
      reason = "Blocked by macroRiskOffPolicy (BEAR regime)";
      macroRiskOffApplied = true;
    } else if (config.macroRiskOffPolicy === "reduceSize" &&
      overallSignal === "BUY") {
      const reduction = Math.min(
        Math.max(config.riskOffSizeReduction ?? 0.5, 0.1),
        0.9
      );
      quantity = Math.max(1, Math.floor(quantity * (1 - reduction)));
      macroRiskOffApplied = true;
    }
  }

  if (config.maxContracts != null && quantity > config.maxContracts) {
    quantity = config.maxContracts;
  }

  const proposal = {
    symbol,
    contractId,
    action: overallSignal,
    quantity,
    price: lastPrice,
    notional: lastPrice * quantity * contractMultiplier,
    contractMultiplier,
    interval,
    reason,
  };

  const existingOpenNotional = Object.entries(portfolioState).reduce(
    (sum, [key, value]) => {
      if (
        key === "buyingPower" ||
        key === "cashAvailable" ||
        key === "highWaterMark" ||
        key === "dailyPnl" ||
        !value ||
        typeof value !== "object"
      ) {
        return sum;
      }
      const pos = value as { quantity?: number; price?: number };
      const qty = Math.abs(Number(pos.quantity ?? 0));
      const price = Number(pos.price ?? 0);
      return qty > 0 && price > 0 ? sum + qty * price : sum;
    },
    0
  );

  if (
    config.maxNotional != null &&
    existingOpenNotional + proposal.notional > config.maxNotional
  ) {
    const newFmt = Math.round(proposal.notional).toLocaleString("en-US");
    const capFmt = Math.round(config.maxNotional).toLocaleString("en-US");
    const openFmt = Math.round(existingOpenNotional).toLocaleString("en-US");
    return {
      status: "rejected",
      reason: existingOpenNotional > 0 ?
        `Aggregate max notional exceeded ($${openFmt} open + ` +
          `$${newFmt} new > $${capFmt})` :
        `Max notional exceeded ($${newFmt} > $${capFmt})`,
      proposal,
      existingOpenNotional,
      multiIndicatorResult,
    };
  }

  if (config.maxDailyLoss != null &&
    portfolioState?.dailyPnl != null &&
    Number(portfolioState.dailyPnl) < -Math.abs(config.maxDailyLoss)) {
    return {
      status: "rejected",
      reason: "Max daily loss exceeded",
      proposal,
      multiIndicatorResult,
    };
  }

  let assessment: any = { approved: true, skipped: true };
  if (!config.skipRiskGuard && overallSignal !== "HOLD") {
    assessment = await riskguard.assessTrade(
      {
        symbol: contractId,
        quantity,
        price: lastPrice * contractMultiplier,
        action: overallSignal,
      },
      portfolioState,
      {
        maxPositionSize: config.maxContracts,
        maxPortfolioConcentration: 1.0,
      },
      marketData
    );
  }

  if (!config.skipSignalUpdate) {
    const signalDocId = interval === "1d" ?
      `${contractId}` :
      `${contractId}_${interval}`;
    const now = new Date();
    await db.doc(`signals/${signalDocId}`).set({
      timestamp: now.getTime(),
      date: new Date(now.getFullYear(), now.getMonth(), now.getDate()),
      symbol,
      contractId,
      interval,
      signal: overallSignal,
      reason,
      multiIndicatorResult,
      currentPrice: lastPrice,
      config,
      proposal,
      assessment,
    });
  }

  if (overallSignal === "HOLD") {
    return {
      status: "rejected",
      reason,
      proposal,
      multiIndicatorResult,
    };
  }

  if (!assessment?.approved) {
    return {
      status: "rejected",
      reason: assessment?.reason || "RiskGuard rejected",
      proposal,
      assessment,
      multiIndicatorResult,
    };
  }

  return {
    status: "approved",
    proposal,
    assessment,
    multiIndicatorResult,
    marketRegime,
    macroRiskOffApplied,
    dataSource: (marketData as any).dataSource ||
      (marketData as any).metadata?.dataSource ||
      "unknown",
    barCount: marketData.closes.length,
  };
}

export const getFuturesSignals = onCall(
  {
    invoker: "public",
    secrets: ["TWELVE_DATA_API_KEY"],
  },
  async (request) => {
    if (!request.auth || !request.auth.uid) {
      throw new HttpsError(
        "unauthenticated",
        "Authentication is required to get futures signals."
      );
    }
    // SECURITY: Non-admin users cannot mutate global signals or trigger
    // notification broadcasts; enforce skipSignalUpdate for non-admins.
    const isAdmin = request.auth.token?.role === "admin";
    const sanitizedRequest = {
      ...request,
      data: {
        ...request.data,
        config: {
          ...(request.data?.config || {}),
          skipSignalUpdate: !isAdmin ||
            request.data?.config?.skipSignalUpdate === true,
        },
      },
    };
    try {
      const result = await performFuturesSignal(sanitizedRequest);
      return sanitizeForJson(result);
    } catch (err) {
      if (err instanceof HttpsError) {
        throw err;
      }
      logger.error("getFuturesSignals failed", err);
      throw new HttpsError(
        "internal",
        "An unexpected error occurred while evaluating futures signals."
      );
    }
  });

/**
 * Scheduled readiness monitor for users who opted into Futures Auto-Trading.
 * Runs every 15 minutes during 24x5 futures sessions without placing orders.
 */
export const futuresAutoTradingCron = onSchedule(
  {
    schedule: "every 15 minutes",
    timeZone: "America/New_York",
  },
  async () => {
    const snap = await db
      .collection("user")
      .where("futuresTradingConfig.autoTradeEnabled", "==", true)
      .limit(100)
      .get();
    if (snap.empty) {
      logger.info("futuresAutoTradingCron: no active futures users.");
      return;
    }
    let eligible = 0;
    let emergencyStopped = 0;
    for (const doc of snap.docs) {
      const data = doc.data();
      if (data?.futuresEmergencyStopActivated === true) {
        emergencyStopped++;
        continue;
      }
      const cfg = data?.futuresTradingConfig;
      const contracts = cfg?.strategyConfig?.contractIds;
      if (Array.isArray(contracts) && contracts.length > 0) {
        eligible++;
      }
    }
    logger.info("futuresAutoTradingCron heartbeat", {
      totalEnabled: snap.size,
      eligible,
      emergencyStopped,
    });
  }
);
