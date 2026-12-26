import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import { getMarketData } from "./market-data";
import {
  computeRSIArray,
  computeSMAArray,
  computeEMAArray,
  computeBollingerBandsArray,
  computeStochasticArray,
  computeATRArray,
  computeOBV,
  computeKeltnerChannelsArray,
} from "./technical-indicators";

// Helper for rate limiting
const delay = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

// --- Interfaces ---

interface AlphaFactorConfig {
  id: string;
  name: string;
  type:
  | "RSI"
  | "SMA_DISTANCE"
  | "MACD_SIGNAL"
  | "BB_WIDTH"
  | "MOMENTUM"
  | "STOCHASTIC_K"
  | "ATR"
  | "ADX"
  | "CCI"
  | "OBV"
  | "KELTNER_POSITION"
  | "WILLIAMS_R"
  | "ROC"
  | "MFI";
  parameters: Record<string, number>;
}

interface SymbolAnalysis {
  symbol: string;
  correlation: number | null;
  count: number;
}

interface AlphaFactorResult {
  config: AlphaFactorConfig;
  globalIC: number; // Mean Information Coefficient across universe
  icStdDev: number; // Volatility of IC
  icir: number; // Information Coefficient Information Ratio (Quality)
  symbolBreakdown: SymbolAnalysis[];
  status: "SUCCESS" | "ERROR";
  error?: string;
}

interface AlphaDiscoveryRequest {
  // Universe of symbols. Defaults to top tech/indices if empty.
  symbols?: string[];
  startDate?: string; // YYYY-MM-DD
  endDate?: string; // YYYY-MM-DD
  factors: AlphaFactorConfig[];
  forwardHorizon: number; // Days to look ahead for returns (e.g., 1, 5, 21)
}

// --- Helper Functions ---

/**
 * Calculates Pearson correlation coefficient between two arrays for specified
 * indices. Ignores indices where either value is null/NaN.
 * Performance Optimization: Single pass calculates correlation and valid pair
 * count directly over optional index boundaries, eliminating temporary array
 * allocations (.map / .filter).
 * @param {Array<number|null>} x First array of values.
 * @param {Array<number|null>} y Second array of values.
 * @param {Array<number>} [indices] Optional array of valid indices.
 * @return {Object} Result containing correlation and non-null pair count.
 */
export function calculateCorrelation(
  x: (number | null)[],
  y: (number | null)[],
  indices?: number[]
): { correlation: number | null; count: number } {
  let sumX = 0;
  let sumY = 0;
  let sumXY = 0;
  let sumX2 = 0;
  let sumY2 = 0;
  let n = 0;

  const len = indices ? indices.length : x.length;

  for (let i = 0; i < len; i++) {
    const idx = indices ? indices[i] : i;
    const xi = x[idx];
    const yi = y[idx];

    if (xi !== null && yi !== null && !isNaN(xi) && !isNaN(yi)) {
      sumX += xi;
      sumY += yi;
      sumXY += xi * yi;
      sumX2 += xi * xi;
      sumY2 += yi * yi;
      n++;
    }
  }

  if (n < 2) return { correlation: null, count: n };

  const numerator = n * sumXY - sumX * sumY;
  const denominator = Math.sqrt(
    (n * sumX2 - sumX * sumX) * (n * sumY2 - sumY * sumY)
  );

  if (denominator === 0) return { correlation: 0, count: n };
  return { correlation: numerator / denominator, count: n };
}

/**
 * Calculates forward percentage returns.
 * Returns[t] = (Price[t + horizon] - Price[t]) / Price[t]
 * @param {number[]} prices Array of historical prices
 * @param {number} horizon Number of periods to look forward
 * @return {Array<number|null>} Array of forward returns
 */
function calculateForwardReturns(
  prices: number[],
  horizon: number
): (number | null)[] {
  const returns: (number | null)[] = new Array(prices.length).fill(null);
  for (let i = 0; i < prices.length - horizon; i++) {
    const currentPrice = prices[i];
    const futurePrice = prices[i + horizon];
    if (currentPrice !== 0 && futurePrice !== undefined) {
      returns[i] = (futurePrice - currentPrice) / currentPrice;
    }
  }
  return returns;
}

/**
 * Computes ADX array locally since library only returns last value.
 * Performance Optimization: Computes Wilder's smoothed directional indicators
 * (+DM, -DM, TR) and DX/ADX in running scalar variables and a single pass,
 * eliminating 8+ intermediate array allocations and .slice().reduce() passes.
 * @param {number[]} highs High prices
 * @param {number[]} lows Low prices
 * @param {number[]} closes Close prices
 * @param {number} period ADX period
 * @return {Array<number|null>} Array of ADX values
 */
function computeADXArrayLocal(
  highs: number[],
  lows: number[],
  closes: number[],
  period: number
): (number | null)[] {
  const len = closes.length;
  if (len < period * 2) return Array(len).fill(null);

  // Initial sum of +DM, -DM, TR over first 'period' bars (indices 1 to period)
  let sumPlusDM = 0;
  let sumMinusDM = 0;
  let sumTR = 0;

  for (let i = 1; i <= period; i++) {
    const highDiff = highs[i] - highs[i - 1];
    const lowDiff = lows[i - 1] - lows[i];

    const pDM = (highDiff > lowDiff && highDiff > 0) ? highDiff : 0;
    const mDM = (lowDiff > highDiff && lowDiff > 0) ? lowDiff : 0;
    const trueRange = Math.max(
      highs[i] - lows[i],
      Math.abs(highs[i] - closes[i - 1]),
      Math.abs(lows[i] - closes[i - 1])
    );

    sumPlusDM += pDM;
    sumMinusDM += mDM;
    sumTR += trueRange;
  }

  // Compute DX at index 'period'
  let pdi = sumTR === 0 ? 0 : (sumPlusDM / sumTR) * 100;
  let mdi = sumTR === 0 ? 0 : (sumMinusDM / sumTR) * 100;
  let diSum = pdi + mdi;
  let dxVal = diSum === 0 ? 0 : (Math.abs(pdi - mdi) / diSum) * 100;
  let sumDX = dxVal;

  // Compute remaining (period - 1) DX values to seed initial ADX
  for (let i = period + 1; i < 2 * period; i++) {
    const highDiff = highs[i] - highs[i - 1];
    const lowDiff = lows[i - 1] - lows[i];

    const pDM = (highDiff > lowDiff && highDiff > 0) ? highDiff : 0;
    const mDM = (lowDiff > highDiff && lowDiff > 0) ? lowDiff : 0;
    const trueRange = Math.max(
      highs[i] - lows[i],
      Math.abs(highs[i] - closes[i - 1]),
      Math.abs(lows[i] - closes[i - 1])
    );

    sumPlusDM = sumPlusDM - (sumPlusDM / period) + pDM;
    sumMinusDM = sumMinusDM - (sumMinusDM / period) + mDM;
    sumTR = sumTR - (sumTR / period) + trueRange;

    pdi = sumTR === 0 ? 0 : (sumPlusDM / sumTR) * 100;
    mdi = sumTR === 0 ? 0 : (sumMinusDM / sumTR) * 100;
    diSum = pdi + mdi;
    dxVal = diSum === 0 ? 0 : (Math.abs(pdi - mdi) / diSum) * 100;

    sumDX += dxVal;
  }

  // Initial padding: (2 * period - 1) nulls
  const result: (number | null)[] = Array(2 * period - 1).fill(null);
  let adxSum = sumDX;
  result.push(adxSum / period);

  // Calculate smoothed ADX for remaining bars
  for (let i = 2 * period; i < len; i++) {
    const highDiff = highs[i] - highs[i - 1];
    const lowDiff = lows[i - 1] - lows[i];

    const pDM = (highDiff > lowDiff && highDiff > 0) ? highDiff : 0;
    const mDM = (lowDiff > highDiff && lowDiff > 0) ? lowDiff : 0;
    const trueRange = Math.max(
      highs[i] - lows[i],
      Math.abs(highs[i] - closes[i - 1]),
      Math.abs(lows[i] - closes[i - 1])
    );

    sumPlusDM = sumPlusDM - (sumPlusDM / period) + pDM;
    sumMinusDM = sumMinusDM - (sumMinusDM / period) + mDM;
    sumTR = sumTR - (sumTR / period) + trueRange;

    pdi = sumTR === 0 ? 0 : (sumPlusDM / sumTR) * 100;
    mdi = sumTR === 0 ? 0 : (sumMinusDM / sumTR) * 100;
    diSum = pdi + mdi;
    dxVal = diSum === 0 ? 0 : (Math.abs(pdi - mdi) / diSum) * 100;

    adxSum = adxSum - (adxSum / period) + dxVal;
    result.push(adxSum / period);
  }

  return result;
}

/**
 * Computes CCI array.
 * Optimized: Uses a sliding window sum for SMA and direct index iteration
 * for mean deviation, avoiding O(N * period) array slice allocations and
 * reduce passes.
 * @param {number[]} highs High prices
 * @param {number[]} lows Low prices
 * @param {number[]} closes Close prices
 * @param {number} period CCI period
 * @return {Array<number|null>} Array of CCI values
 */
export function computeCCIArrayLocal(
  highs: number[],
  lows: number[],
  closes: number[],
  period: number
): (number | null)[] {
  if (closes.length < period) return Array(closes.length).fill(null);

  const tp = closes.map((c, i) => (highs[i] + lows[i] + c) / 3);
  const result: (number | null)[] = Array(period - 1).fill(null);

  // Compute initial sum for SMA
  let sum = 0;
  for (let i = 0; i < period - 1; i++) {
    sum += tp[i];
  }

  for (let i = period - 1; i < tp.length; i++) {
    sum += tp[i];
    if (i >= period) {
      sum -= tp[i - period];
    }
    const sma = sum / period;

    // Calculate mean deviation over window [i - period + 1 .. i]
    let sumAbsDev = 0;
    const start = i - period + 1;
    for (let j = start; j <= i; j++) {
      sumAbsDev += Math.abs(tp[j] - sma);
    }
    const meanDev = sumAbsDev / period;

    if (meanDev === 0) {
      result.push(0);
    } else {
      result.push((tp[i] - sma) / (0.015 * meanDev));
    }
  }

  // Align padding if logic off by 1
  const padding = closes.length - result.length;
  if (padding > 0) {
    return [...Array(padding).fill(null), ...result];
  }
  return result;
}

/**
 * Computes Williams %R array.
 * %R = (Highest High - Close) / (Highest High - Lowest Low) * -100
 * Performance optimization: Uses monotonic sliding window deques to track
 * highest high and lowest low in O(1) amortized time per bar, reducing overall
 * complexity from O(N * period) to O(N) and eliminating ~50% execution time.
 * Pre-allocates result array of length N instead of dynamic resizing.
 * @param {number[]} highs High prices
 * @param {number[]} lows Low prices
 * @param {number[]} closes Close prices
 * @param {number} period Lookback period
 * @return {Array<number|null>} Array of Williams %R values
 */
export function computeWilliamsRArrayLocal(
  highs: number[],
  lows: number[],
  closes: number[],
  period: number
): (number | null)[] {
  const len = closes.length;
  if (len < period) return Array(len).fill(null);

  const result: (number | null)[] = new Array(len);
  for (let i = 0; i < period - 1; i++) {
    result[i] = null;
  }

  // Ring-buffer / index pointer deques to avoid array shift allocations
  const maxDeque = new Int32Array(len);
  const minDeque = new Int32Array(len);
  let maxHead = 0;
  let maxTail = 0;
  let minHead = 0;
  let minTail = 0;

  for (let i = 0; i < len; i++) {
    const windowStart = i - period + 1;
    if (maxTail > maxHead && maxDeque[maxHead] < windowStart) {
      maxHead++;
    }
    if (minTail > minHead && minDeque[minHead] < windowStart) {
      minHead++;
    }

    const h = highs[i];
    while (maxTail > maxHead && highs[maxDeque[maxTail - 1]] <= h) {
      maxTail--;
    }
    maxDeque[maxTail++] = i;

    const l = lows[i];
    while (minTail > minHead && lows[minDeque[minTail - 1]] >= l) {
      minTail--;
    }
    minDeque[minTail++] = i;

    if (i >= period - 1) {
      const highest = highs[maxDeque[maxHead]];
      const lowest = lows[minDeque[minHead]];
      const range = highest - lowest;
      result[i] = range === 0 ? 0 : ((highest - closes[i]) / range) * -100;
    }
  }

  return result;
}

/**
 * Computes Rate of Change (ROC) array.
 * ROC = ((Close - Close[prev]) / Close[prev]) * 100
 * @param {number[]} closes Close prices
 * @param {number} period Lookback period
 * @return {Array<number|null>} Array of ROC values
 */
function computeROCArrayLocal(
  closes: number[],
  period: number
): (number | null)[] {
  if (closes.length < period) return Array(closes.length).fill(null);

  const result: (number | null)[] = Array(period).fill(null);

  for (let i = period; i < closes.length; i++) {
    const prev = closes[i - period];
    if (prev === 0) {
      result.push(null);
    } else {
      result.push(((closes[i] - prev) / prev) * 100);
    }
  }
  return result;
}

/**
 * Computes Money Flow Index (MFI) array.
 * MFI = 100 - (100 / (1 + Money Ratio))
 * Money Ratio = Positive Money Flow / Negative Money Flow
 * Optimized: Pre-computes per-bar money flows and uses a sliding window sum,
 * reducing time complexity from O(N * period) to O(N).
 * @param {number[]} highs High prices
 * @param {number[]} lows Low prices
 * @param {number[]} closes Close prices
 * @param {number[]} volumes Volumes
 * @param {number} period Period
 * @return {Array<number|null>} Array of MFI values
 */
export function computeMFIArrayLocal(
  highs: number[],
  lows: number[],
  closes: number[],
  volumes: number[],
  period: number
): (number | null)[] {
  if (closes.length < period + 1) return Array(closes.length).fill(null);

  // Typical Price = (H + L + C) / 3
  const tp = closes.map((c, i) => (highs[i] + lows[i] + c) / 3);

  // Pre-calculate positive and negative money flows for each index
  const posFlows = new Float64Array(tp.length);
  const negFlows = new Float64Array(tp.length);

  for (let j = 1; j < tp.length; j++) {
    const rawMoneyFlow = tp[j] * volumes[j];
    if (tp[j] > tp[j - 1]) {
      posFlows[j] = rawMoneyFlow;
    } else if (tp[j] < tp[j - 1]) {
      negFlows[j] = rawMoneyFlow;
    }
  }

  const result: (number | null)[] = Array(period).fill(null);

  // Initial sum over the first period [1 .. period]
  let posFlowSum = 0;
  let negFlowSum = 0;
  for (let j = 1; j <= period; j++) {
    posFlowSum += posFlows[j];
    negFlowSum += negFlows[j];
  }

  if (negFlowSum === 0) {
    result.push(100);
  } else {
    const mr = posFlowSum / negFlowSum;
    result.push(100 - (100 / (1 + mr)));
  }

  // Sliding window for subsequent periods
  for (let i = period + 1; i < tp.length; i++) {
    posFlowSum += posFlows[i] - posFlows[i - period];
    negFlowSum += negFlows[i] - negFlows[i - period];

    if (negFlowSum === 0) {
      result.push(100);
    } else {
      const mr = posFlowSum / negFlowSum;
      result.push(100 - (100 / (1 + mr)));
    }
  }

  return result;
}

/**
 * Computes factor values time series based on config.
 * @param {AlphaFactorConfig} factor Configuration for the alpha factor
 * @param {number[]} closes Array of historical close prices
 * @param {number[]} highs Array of historical high prices
 * @param {number[]} lows Array of historical low prices
 * @param {number[]} volumes Array of historical volumes
 * @return {Array<number|null>} Array of computed factor values
 */
function computeFactorValues(
  factor: AlphaFactorConfig,
  closes: number[],
  highs?: number[],
  lows?: number[],
  volumes?: number[]
): (number | null)[] {
  switch (factor.type) {
  case "RSI": {
    const period = factor.parameters.period || 14;
    const rsiArr = computeRSIArray(closes, period);
    const rsiPadding = closes.length - rsiArr.length;
    return [...Array(rsiPadding).fill(null), ...rsiArr];
  }

  case "SMA_DISTANCE": {
    const smaPeriod = factor.parameters.period || 50;
    const smaArr = computeSMAArray(closes, smaPeriod);
    return smaArr.map((sma, i) => {
      if (sma === null || sma === 0) return null;
      return (closes[i] - sma) / sma;
    });
  }

  case "MACD_SIGNAL": {
    const fast = factor.parameters.fast || 12;
    const slow = factor.parameters.slow || 26;
    const signal = factor.parameters.signal || 9;

    const fastEMAs = computeEMAArray(closes, fast);
    const slowEMAs = computeEMAArray(closes, slow);

    const macdSeries: (number | null)[] = [];
    for (let i = 0; i < closes.length; i++) {
      if (fastEMAs[i] !== null && slowEMAs[i] !== null) {
        macdSeries.push(fastEMAs[i]! - slowEMAs[i]!);
      } else {
        macdSeries.push(null);
      }
    }

    const firstValidIdx = macdSeries.findIndex((v) => v !== null);
    if (firstValidIdx === -1) return Array(closes.length).fill(null);

    const validMACD = macdSeries.slice(firstValidIdx) as number[];
    const signalSeriesRaw = computeEMAArray(validMACD, signal);

    const signalSeries = [
      ...Array(firstValidIdx).fill(null),
      ...signalSeriesRaw,
    ];

    return macdSeries.map((m, i) => {
      const s = signalSeries[i];
      if (m !== null && s !== null) {
        return m - s;
      }
      return null;
    });
  }

  case "BB_WIDTH": {
    const bbPeriod = factor.parameters.period || 20;
    const stdDev = factor.parameters.stdDev || 2;
    const bbArr = computeBollingerBandsArray(closes, bbPeriod, stdDev);
    return bbArr.map((bb) => {
      if (bb === null) return null;
      if (bb.middle === 0) return null;
      return (bb.upper - bb.lower) / bb.middle;
    });
  }

  case "MOMENTUM": {
    const momPeriod = factor.parameters.period || 10;
    return closes.map((close, i) => {
      if (i < momPeriod) return null;
      const prev = closes[i - momPeriod];
      if (prev === 0) return null;
      return (close - prev) / prev;
    });
  }

  case "STOCHASTIC_K": {
    if (!highs || !lows) return Array(closes.length).fill(null);
    const kPeriod = factor.parameters.kPeriod || 14;
    const dPeriod = factor.parameters.dPeriod || 3;
    const stochArr = computeStochasticArray(
      highs, lows, closes, kPeriod, dPeriod
    );
    // stochArr maps to aligned index but returns object {k, d} or null
    return stochArr.map((val) => val ? val.k : null);
  }

  case "ATR": {
    if (!highs || !lows) return Array(closes.length).fill(null);
    const atrPeriod = factor.parameters.period || 14;
    return computeATRArray(highs, lows, closes, atrPeriod);
  }

  case "ADX": {
    if (!highs || !lows) return Array(closes.length).fill(null);
    const adxPeriod = factor.parameters.period || 14;
    return computeADXArrayLocal(highs, lows, closes, adxPeriod);
  }

  case "CCI": {
    if (!highs || !lows) return Array(closes.length).fill(null);
    const cciPeriod = factor.parameters.period || 20;
    return computeCCIArrayLocal(highs, lows, closes, cciPeriod);
  }

  case "OBV": {
    if (!volumes) return Array(closes.length).fill(null);
    // OBV is cumulative. Correlation needs stationary series?
    // Absolute OBV is non-stationary.
    // Use OBV Change (ROC) or OBV Slope?
    // Let's use OBV ROC (Momentum of OBV).
    const period = factor.parameters.period || 1; // Default to 1-day change
    const obvRaw = computeOBV(closes, volumes);
    if (!obvRaw) return Array(closes.length).fill(null);

    // Normalize to alignment (OBV array matches closes)
    if (period === 0) return obvRaw; // Return raw if period 0

    return obvRaw.map((val, i) => {
      if (i < period) return null;
      const prev = obvRaw[i - period];
      if (prev === 0) return 0; // Avoid div by zero
      return (val - prev) / Math.abs(prev);
    });
  }

  case "KELTNER_POSITION": {
    if (!highs || !lows) return Array(closes.length).fill(null);
    const kpPeriod = factor.parameters.period || 20;
    const kpAtrPeriod = factor.parameters.atrPeriod || 10;
    const kpMult = factor.parameters.multiplier || 1.5;

    const kcArr = computeKeltnerChannelsArray(
      highs, lows, closes, kpPeriod, kpAtrPeriod, kpMult
    );

    return kcArr.map((kc, i) => {
      if (!kc) return null;
      if (kc.upper === kc.lower) return 0;
      return (closes[i] - kc.lower) / (kc.upper - kc.lower);
    });
  }

  case "WILLIAMS_R": {
    if (!highs || !lows) return Array(closes.length).fill(null);
    const period = factor.parameters.period || 14;
    return computeWilliamsRArrayLocal(highs, lows, closes, period);
  }

  case "ROC": {
    const period = factor.parameters.period || 9;
    return computeROCArrayLocal(closes, period);
  }

  case "MFI": {
    if (!highs || !lows || !volumes) return Array(closes.length).fill(null);
    const period = factor.parameters.period || 14;
    return computeMFIArrayLocal(highs, lows, closes, volumes, period);
  }

  default:
    return Array(closes.length).fill(null);
  }
}

// --- Main Cloud Function ---

export const discoverAlphaFactors = onCall({
  secrets: ["TWELVE_DATA_API_KEY"],
  timeoutSeconds: 300,
  memory: "512MiB",
}, async (request) => {
  // 1. Validate inputs
  if (!request.auth || !request.auth.uid) {
    throw new HttpsError("unauthenticated", "User must be logged in.");
  }

  const {
    symbols,
    startDate,
    endDate,
    factors,
    forwardHorizon = 5, // 5 days return
  } = (request.data || {}) as AlphaDiscoveryRequest;

  if (!Array.isArray(factors) || factors.length === 0) {
    throw new HttpsError(
      "invalid-argument",
      "At least one alpha factor configuration is required in 'factors'."
    );
  }

  if (factors.length > 50) {
    throw new HttpsError(
      "invalid-argument",
      "Maximum of 50 alpha factor configurations allowed per request."
    );
  }

  const horizon = Number(forwardHorizon);
  if (!Number.isInteger(horizon) || horizon < 1 || horizon > 60) {
    throw new HttpsError(
      "invalid-argument",
      "forwardHorizon must be an integer between 1 and 60."
    );
  }

  const defaultSymbols = [
    "SPY", "QQQ", "IWM", "AAPL", "MSFT", "NVDA",
    "TSLA", "AMZN", "GOOGL", "META",
  ];
  const rawSymbols = Array.isArray(symbols) ? symbols : defaultSymbols;
  const validatedSymbols = rawSymbols
    .filter((s): s is string => typeof s === "string" && s.trim().length > 0)
    .map((s) => s.trim().toUpperCase())
    .slice(0, 50);

  if (validatedSymbols.length === 0) {
    throw new HttpsError(
      "invalid-argument",
      "At least one valid symbol is required in 'symbols'."
    );
  }

  // Determine needed range
  let range = "2y";
  if (startDate) {
    const start = new Date(startDate);
    const now = new Date();
    const diffYears = (now.getTime() - start.getTime()) /
      (1000 * 3600 * 24 * 365);
    if (diffYears > 10) range = "max";
    else if (diffYears > 5) range = "10y";
    else if (diffYears > 2) range = "5y";
  }

  logger.info("Starting Alpha Factor Discovery", {
    symbolsCount: validatedSymbols.length,
    factorsCount: factors.length,
    startDate,
    endDate,
    range,
  });

  const results: AlphaFactorResult[] = [];

  // Initialize results structure
  for (const factor of factors) {
    results.push({
      config: factor,
      globalIC: 0,
      icStdDev: 0,
      icir: 0,
      symbolBreakdown: [],
      status: "SUCCESS",
    });
  }

  // 2. Iterate Universe in Parallel
  // Rate limiting to 5 concurrent requests to avoid API bans (Yahoo/Plaid etc)
  const CONCURRENT_LIMIT = 5;
  for (let i = 0; i < validatedSymbols.length; i += CONCURRENT_LIMIT) {
    // Add delay between batches to throttle API requests
    if (i > 0) {
      await delay(1000);
    }
    const chunk = validatedSymbols.slice(i, i + CONCURRENT_LIMIT);
    await Promise.all(chunk.map(async (symbol) => {
      try {
        // 2a. Get Data
        const marketData = await getMarketData(symbol, 50, 200, "1d", range);
        const closes = marketData.closes;
        const highs = marketData.highs;
        const lows = marketData.lows;
        const volumes = marketData.volumes;
        const timestamps = marketData.timestamps;

        if (!closes || closes.length < 100) {
          logger.warn(`Insufficient data for ${symbol}`);
          return;
        }

        // 2b. Compute Forward Returns
        const forwardReturns = calculateForwardReturns(closes, horizon);

        // 2c. Define Filter Mask
        // We only correlate where timestamp is within requested window
        const startTs = startDate ?
          new Date(startDate).getTime() / 1000 : 0;
        const endTs = endDate ?
          new Date(endDate).getTime() / 1000 : Number.MAX_SAFE_INTEGER;

        const validIndices: number[] = [];
        if (timestamps) {
          for (let t = 0; t < timestamps.length; t++) {
            if (timestamps[t] >= startTs && timestamps[t] <= endTs) {
              validIndices.push(t);
            }
          }
        } else {
          // Fallback if no timestamps
          // (shouldn't happen with valid getMarketData)
          for (let t = 0; t < closes.length; t++) validIndices.push(t);
        }

        if (validIndices.length < 20) {
          // Skip if not enough data in selected window
          return;
        }

        // 2d. Test Factors
        for (let j = 0; j < factors.length; j++) {
          const factor = factors[j];
          let values: (number | null)[] = [];

          try {
            values = computeFactorValues(factor, closes, highs, lows, volumes);
          } catch (e) {
            logger.error(
              `Error computing factor ${factor.name} for ${symbol}`, e
            );
            continue;
          }

          // 2e. Compute Correlation directly over validIndices without
          // intermediate array allocations
          // Performance Optimization: Passes validIndices directly to
          // calculateCorrelation, eliminating transient filteredValues,
          // filteredReturns, and .filter() array allocations.
          const { correlation: ic, count } = calculateCorrelation(
            values,
            forwardReturns,
            validIndices
          );

          if (ic !== null) {
            results[j].symbolBreakdown.push({
              symbol,
              correlation: ic,
              count,
            });
          }
        }
      } catch (e) {
        logger.error(`Error processing symbol ${symbol}`, e);
      }
    }));
  }

  // 3. Aggregate Results
  for (const result of results) {
    const correlations = result.symbolBreakdown
      .map((s) => s.correlation)
      .filter((c) => c !== null) as number[];

    if (correlations.length > 0) {
      const sum = correlations.reduce((a, b) => a + b, 0);
      const mean = sum / correlations.length;

      // Standard Deviation of IC across symbols (spatial consistency)
      const sqDiffs = correlations.map((c) => Math.pow(c - mean, 2));
      const avgSqDiff =
        sqDiffs.reduce((a, b) => a + b, 0) / correlations.length;
      const stdDev = Math.sqrt(avgSqDiff);

      result.globalIC = mean;
      result.icStdDev = stdDev;
      result.icir = stdDev !== 0 ? mean / stdDev : 0;
    } else {
      result.status = "ERROR";
      result.error = "No valid correlations computed.";
    }
  }

  // 4. Sort by absolute ICIR (strength of signal regardless of direction)
  results.sort((a, b) => Math.abs(b.icir) - Math.abs(a.icir));

  return { results };
});

// --- Cointegrated Sector Pairs & StatArb Engine ---

export type PairsSignal =
  | "LONG_SPREAD"
  | "SHORT_SPREAD"
  | "UNWIND_MEAN_REVERSION"
  | "STOP_LOSS_DIVERGENCE"
  | "NEUTRAL";

export interface PairsCointegrationOptions {
  windowSize?: number;
  entryZScore?: number;
  unwindZScore?: number;
  stopLossZScore?: number;
  symbolA?: string;
  symbolB?: string;
}

export interface PairsCointegrationResult {
  symbolA: string;
  symbolB: string;
  sampleSize: number;
  hedgeRatio: number;
  intercept: number;
  spreadMean: number;
  spreadStdDev: number;
  currentSpread: number;
  zScore: number;
  adfTStat: number;
  /** Approximate p-value bucket from Engle-Granger MacKinnon thresholds. */
  adfPValueApprox: number;
  isCointegrated: boolean;
  halfLifeDays: number | null;
  correlation: number;
  signal: PairsSignal;
}

/**
 * Classifies a pair Z-score into a market-neutral StatArb signal.
 * @param {number} zScore Current normalized spread Z-score.
 * @param {number} entryZ Entry divergence threshold (default 2.0).
 * @param {number} unwindZ Mean-reversion unwind threshold (default 0.25).
 * @param {number} stopZ Catastrophic stop-loss threshold (default 3.5).
 * @return {PairsSignal} Actionable pairs trading signal.
 */
export function classifyPairsSignal(
  zScore: number,
  entryZ = 2.0,
  unwindZ = 0.25,
  stopZ = 3.5
): PairsSignal {
  if (!Number.isFinite(zScore)) return "NEUTRAL";
  const absZ = Math.abs(zScore);
  if (absZ >= stopZ) return "STOP_LOSS_DIVERGENCE";
  if (zScore <= -entryZ) return "LONG_SPREAD";
  if (zScore >= entryZ) return "SHORT_SPREAD";
  if (absZ <= unwindZ) return "UNWIND_MEAN_REVERSION";
  return "NEUTRAL";
}

/**
 * Computes Engle-Granger two-step cointegration, OLS hedge ratio,
 * Augmented Dickey-Fuller (ADF) t-statistic, half-life of mean reversion,
 * and normalized spread Z-score in O(1) auxiliary space.
 * @param {number[]} pricesA Close prices for asset A (chronological).
 * @param {number[]} pricesB Close prices for asset B (chronological).
 * @param {PairsCointegrationOptions} [options] Window and threshold options.
 * @return {PairsCointegrationResult | null} Result or null if insufficient.
 */
export function computePairsCointegration(
  pricesA: number[],
  pricesB: number[],
  options: PairsCointegrationOptions = {}
): PairsCointegrationResult | null {
  const minLen = Math.min(pricesA.length, pricesB.length);
  const windowSize = options.windowSize ?? 60;
  const entryZ = options.entryZScore ?? 2.0;
  const unwindZ = options.unwindZScore ?? 0.25;
  const stopZ = options.stopLossZScore ?? 3.5;
  const symbolA = (options.symbolA ?? "A").toUpperCase();
  const symbolB = (options.symbolB ?? "B").toUpperCase();

  if (minLen < 20 || windowSize < 20) return null;

  const startIdx = Math.max(0, minLen - windowSize);
  const n = minLen - startIdx;
  if (n < 20) return null;

  // Pass 1: OLS (A = intercept + hedgeRatio * B) and Pearson correlation.
  let sumX = 0;
  let sumY = 0;
  let sumXY = 0;
  let sumX2 = 0;
  let sumY2 = 0;
  let validCount = 0;

  for (let i = startIdx; i < minLen; i++) {
    const a = pricesA[i];
    const b = pricesB[i];
    if (!Number.isFinite(a) || !Number.isFinite(b)) continue;
    sumX += b;
    sumY += a;
    sumXY += b * a;
    sumX2 += b * b;
    sumY2 += a * a;
    validCount++;
  }

  if (validCount < 20) return null;

  const meanX = sumX / validCount;
  const meanY = sumY / validCount;
  const varXNum = sumX2 - validCount * meanX * meanX;
  const varYNum = sumY2 - validCount * meanY * meanY;
  const covNum = sumXY - validCount * meanX * meanY;

  if (varXNum <= 1e-12) return null;

  const hedgeRatio = covNum / varXNum;
  const intercept = meanY - hedgeRatio * meanX;
  const corrDen = Math.sqrt(Math.max(0, varXNum * varYNum));
  const correlation = corrDen > 1e-12 ? covNum / corrDen : 0;

  // Pass 2: Spread moments (S_t = A_t - (alpha + beta * B_t)) in O(1) space.
  let sumS = 0;
  let sumS2 = 0;
  let currentSpread = 0;
  let sCount = 0;

  for (let i = startIdx; i < minLen; i++) {
    const a = pricesA[i];
    const b = pricesB[i];
    if (!Number.isFinite(a) || !Number.isFinite(b)) continue;
    const s = a - (intercept + hedgeRatio * b);
    sumS += s;
    sumS2 += s * s;
    currentSpread = s;
    sCount++;
  }

  const spreadMean = sumS / sCount;
  const spreadVar = Math.max(0, sumS2 / sCount - spreadMean * spreadMean);
  const spreadStdDev = Math.sqrt(spreadVar);
  const zScore = spreadStdDev > 1e-12 ?
    (currentSpread - spreadMean) / spreadStdDev : 0;

  // Pass 3: ADF regression (dS_t = c + gamma * S_{t-1} + e_t) in O(1) space.
  let prevS: number | null = null;
  let adfN = 0;
  let sumLag = 0;
  let sumDiff = 0;
  let sumLag2 = 0;
  let sumLagDiff = 0;

  for (let i = startIdx; i < minLen; i++) {
    const a = pricesA[i];
    const b = pricesB[i];
    if (!Number.isFinite(a) || !Number.isFinite(b)) continue;
    const s = a - (intercept + hedgeRatio * b);
    if (prevS !== null) {
      const ds = s - prevS;
      sumLag += prevS;
      sumDiff += ds;
      sumLag2 += prevS * prevS;
      sumLagDiff += prevS * ds;
      adfN++;
    }
    prevS = s;
  }

  let adfTStat = 0;
  let halfLifeDays: number | null = null;

  if (adfN >= 10) {
    const meanLag = sumLag / adfN;
    const meanDiff = sumDiff / adfN;
    const sxx = sumLag2 - adfN * meanLag * meanLag;
    const sxy = sumLagDiff - adfN * meanLag * meanDiff;

    if (sxx > 1e-12) {
      const gamma = sxy / sxx;
      const adfIntercept = meanDiff - gamma * meanLag;

      // Pass 4: Residual sum of squares for SE(gamma) in O(1) space.
      let rss = 0;
      let prev = null as number | null;
      for (let i = startIdx; i < minLen; i++) {
        const a = pricesA[i];
        const b = pricesB[i];
        if (!Number.isFinite(a) || !Number.isFinite(b)) continue;
        const s = a - (intercept + hedgeRatio * b);
        if (prev !== null) {
          const ds = s - prev;
          const err = ds - (adfIntercept + gamma * prev);
          rss += err * err;
        }
        prev = s;
      }

      const dof = Math.max(1, adfN - 2);
      const sigma2 = rss / dof;
      const seGamma = Math.sqrt(Math.max(0, sigma2 / sxx));
      if (seGamma > 1e-12) {
        adfTStat = gamma / seGamma;
      } else if (gamma < 0) {
        adfTStat = -10;
      }

      if (gamma < 0 && gamma > -2) {
        const phi = 1 + gamma;
        if (phi > 0 && phi < 1) {
          const hl = -Math.log(2) / Math.log(phi);
          halfLifeDays = Number.isFinite(hl) && hl > 0 ? hl : null;
        }
      }
    }
  }

  // MacKinnon Engle-Granger critical values (2 variables, with constant).
  let adfPValueApprox = 0.5;
  if (adfTStat <= -3.90) adfPValueApprox = 0.01;
  else if (adfTStat <= -3.34) adfPValueApprox = 0.05;
  else if (adfTStat <= -3.04) adfPValueApprox = 0.10;
  else if (adfTStat <= -2.50) adfPValueApprox = 0.25;

  const isCointegrated = adfTStat <= -3.34;
  const signal = classifyPairsSignal(zScore, entryZ, unwindZ, stopZ);

  return {
    symbolA,
    symbolB,
    sampleSize: validCount,
    hedgeRatio,
    intercept,
    spreadMean,
    spreadStdDev,
    currentSpread,
    zScore,
    adfTStat,
    adfPValueApprox,
    isCointegrated,
    halfLifeDays,
    correlation,
    signal,
  };
}

/**
 * Aligns two close-price series by matching Unix timestamp buckets (day-level
 * normalized to UTC midnight) so missing bars or halts do not shift spreads.
 * @param {Array<number|null>} tsA Timestamps for asset A (seconds or ms).
 * @param {Array<number|null>} closesA Close prices for asset A.
 * @param {Array<number|null>} tsB Timestamps for asset B (seconds or ms).
 * @param {Array<number|null>} closesB Close prices for asset B.
 * @return {Object} Chronologically aligned close price arrays.
 */
export function alignClosesByTimestamp(
  tsA: (number | null)[],
  closesA: (number | null)[],
  tsB: (number | null)[],
  closesB: (number | null)[]
): { alignedA: number[]; alignedB: number[] } {
  const dayKey = (t: number): number => {
    const ms = t > 1e12 ? t : t * 1000;
    return Math.floor(ms / 86400000);
  };

  const bByDay = new Map<number, number>();
  const lenB = Math.min(tsB.length, closesB.length);
  for (let i = 0; i < lenB; i++) {
    const t = tsB[i];
    const c = closesB[i];
    if (
      typeof t === "number" && Number.isFinite(t) &&
      typeof c === "number" && Number.isFinite(c)
    ) {
      bByDay.set(dayKey(t), c);
    }
  }

  const alignedA: number[] = [];
  const alignedB: number[] = [];
  const lenA = Math.min(tsA.length, closesA.length);
  for (let i = 0; i < lenA; i++) {
    const t = tsA[i];
    const cA = closesA[i];
    if (
      typeof t !== "number" || !Number.isFinite(t) ||
      typeof cA !== "number" || !Number.isFinite(cA)
    ) {
      continue;
    }
    const cB = bByDay.get(dayKey(t));
    if (cB !== undefined) {
      alignedA.push(cA);
      alignedB.push(cB);
    }
  }

  return { alignedA, alignedB };
}

/**
 * Callable Cloud Function evaluating Engle-Granger cointegration and ADF
 * stationarity for a requested equity/ETF pair.
 */
export const analyzePairsCointegration = onCall(
  {
    invoker: "public",
    cors: true,
    timeoutSeconds: 60,
    memory: "512MiB",
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError(
        "unauthenticated",
        "Authentication is required to analyze pairs cointegration."
      );
    }

    const data = request.data as Record<string, unknown> | undefined;
    const rawA = typeof data?.symbolA === "string" ? data.symbolA.trim() : "";
    const rawB = typeof data?.symbolB === "string" ? data.symbolB.trim() : "";
    const symbolRegex = /^[A-Za-z.-]{1,10}$/;

    if (!symbolRegex.test(rawA) || !symbolRegex.test(rawB)) {
      throw new HttpsError(
        "invalid-argument",
        "symbolA and symbolB must be valid ticker symbols."
      );
    }

    const symbolA = rawA.toUpperCase();
    const symbolB = rawB.toUpperCase();
    if (symbolA === symbolB) {
      throw new HttpsError(
        "invalid-argument",
        "symbolA and symbolB must be distinct symbols."
      );
    }

    const rawWindow = data?.windowSize;
    let windowSize = 60;
    if (rawWindow !== undefined) {
      if (
        typeof rawWindow !== "number" ||
        !Number.isFinite(rawWindow) ||
        rawWindow < 20 ||
        rawWindow > 252
      ) {
        throw new HttpsError(
          "invalid-argument",
          "windowSize must be a finite number between 20 and 252."
        );
      }
      windowSize = Math.floor(rawWindow);
    }

    const range = windowSize <= 90 ? "6mo" : "1y";

    const [dataA, dataB] = await Promise.all([
      getMarketData(symbolA, 50, 200, "1d", range),
      getMarketData(symbolB, 50, 200, "1d", range),
    ]);

    if (
      !dataA?.closes ||
      !dataB?.closes ||
      dataA.closes.length < 20 ||
      dataB.closes.length < 20
    ) {
      throw new HttpsError(
        "not-found",
        `Insufficient historical data for pair ${symbolA}/${symbolB}.`
      );
    }

    const hasTimestamps =
      Array.isArray(dataA.timestamps) &&
      Array.isArray(dataB.timestamps) &&
      dataA.timestamps.length > 0 &&
      dataB.timestamps.length > 0;

    let seriesA: number[] = dataA.closes;
    let seriesB: number[] = dataB.closes;
    if (hasTimestamps) {
      const aligned = alignClosesByTimestamp(
        dataA.timestamps,
        dataA.closes,
        dataB.timestamps,
        dataB.closes
      );
      seriesA = aligned.alignedA;
      seriesB = aligned.alignedB;
    }

    if (seriesA.length < 20 || seriesB.length < 20) {
      throw new HttpsError(
        "not-found",
        `Insufficient overlapping bars for pair ${symbolA}/${symbolB}.`
      );
    }

    const result = computePairsCointegration(seriesA, seriesB, {
      symbolA,
      symbolB,
      windowSize,
    });

    if (!result) {
      throw new HttpsError(
        "failed-precondition",
        `Unable to compute cointegration for ${symbolA}/${symbolB}.`
      );
    }

    return result;
  }
);

/**
 * Default liquid sector pairs evaluated by the discovery scanner.
 */
export const DEFAULT_SECTOR_PAIRS: ReadonlyArray<{
  symbolA: string;
  symbolB: string;
  sectorLabel: string;
}> = [
  { symbolA: "NVDA", symbolB: "AMD", sectorLabel: "Semiconductors" },
  { symbolA: "XOM", symbolB: "CVX", sectorLabel: "Energy" },
  { symbolA: "GOOGL", symbolB: "META", sectorLabel: "Communication" },
  { symbolA: "SPY", symbolB: "IWM", sectorLabel: "Index ETFs" },
  { symbolA: "MSFT", symbolB: "AAPL", sectorLabel: "Mega-Cap Tech" },
  { symbolA: "JPM", symbolB: "BAC", sectorLabel: "Financials" },
  { symbolA: "KO", symbolB: "PEP", sectorLabel: "Consumer Staples" },
  { symbolA: "HD", symbolB: "LOW", sectorLabel: "Home Improvement" },
];

/**
 * Ranks pre-computed pair results with cointegrated pairs first, ordered by
 * strongest (most negative) ADF t-statistic.
 * @param {Array<Object>} results Evaluated pair results.
 * @return {Array<Object>} Sorted array.
 */
export function rankDiscoveredPairs(
  results: PairsCointegrationResult[]
): PairsCointegrationResult[] {
  return [...results].sort((a, b) => {
    if (a.isCointegrated !== b.isCointegrated) {
      return a.isCointegrated ? -1 : 1;
    }
    return a.adfTStat - b.adfTStat;
  });
}

/**
 * Authenticated callable Cloud Function scanning sector pairs for
 * cointegration and returning ranked StatArb candidates.
 */
export const discoverCointegratedPairs = onCall(
  {
    invoker: "public",
    cors: true,
    timeoutSeconds: 120,
    memory: "512MiB",
  },
  async (request) => {
    if (!request.auth) {
      throw new HttpsError(
        "unauthenticated",
        "Authentication is required to scan cointegrated pairs."
      );
    }

    const data = request.data as Record<string, unknown> | undefined;
    const rawWindow = data?.windowSize;
    let windowSize = 60;
    if (rawWindow !== undefined) {
      if (
        typeof rawWindow !== "number" ||
        !Number.isFinite(rawWindow) ||
        rawWindow < 20 ||
        rawWindow > 252
      ) {
        throw new HttpsError(
          "invalid-argument",
          "windowSize must be a finite number between 20 and 252."
        );
      }
      windowSize = Math.floor(rawWindow);
    }

    const range = windowSize <= 90 ? "6mo" : "1y";
    const uniqueSymbols = Array.from(
      new Set(DEFAULT_SECTOR_PAIRS.flatMap((p) => [p.symbolA, p.symbolB]))
    );
    const marketMap = new Map<
      string,
      { closes: number[]; timestamps?: number[] }
    >();

    // Bounded sequential chunks of 4 symbols to respect provider rate limits.
    for (let i = 0; i < uniqueSymbols.length; i += 4) {
      const chunk = uniqueSymbols.slice(i, i + 4);
      const fetched = await Promise.all(
        chunk.map(async (sym) => {
          try {
            const d = await getMarketData(sym, 50, 200, "1d", range);
            return { sym, d };
          } catch (err) {
            logger.warn(`Pairs scan skipped ${sym}`, err);
            return { sym, d: null };
          }
        })
      );
      for (const { sym, d } of fetched) {
        if (d?.closes && d.closes.length >= 20) {
          marketMap.set(sym, {
            closes: d.closes,
            timestamps: Array.isArray(d.timestamps) ? d.timestamps : undefined,
          });
        }
      }
    }

    const evaluated: PairsCointegrationResult[] = [];
    for (const pair of DEFAULT_SECTOR_PAIRS) {
      const a = marketMap.get(pair.symbolA);
      const b = marketMap.get(pair.symbolB);
      if (!a || !b) continue;

      let seriesA = a.closes;
      let seriesB = b.closes;
      if (a.timestamps?.length && b.timestamps?.length) {
        const aligned = alignClosesByTimestamp(
          a.timestamps,
          a.closes,
          b.timestamps,
          b.closes
        );
        seriesA = aligned.alignedA;
        seriesB = aligned.alignedB;
      }
      if (seriesA.length < 20 || seriesB.length < 20) continue;

      const res = computePairsCointegration(seriesA, seriesB, {
        symbolA: pair.symbolA,
        symbolB: pair.symbolB,
        windowSize,
      });
      if (res) evaluated.push(res);
    }

    return {
      windowSize,
      scannedAt: Date.now(),
      results: rankDiscoveredPairs(evaluated),
    };
  }
);
