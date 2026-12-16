import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import {
  MultiIndicatorResult,
  evaluateAllIndicators,
} from "./technical-indicators";
import { getMarketData } from "./market-data";
import { sanitizeNonFiniteNumbers } from "./json-sanitizer";

export type IndicatorClusterName =
  | "Trend"
  | "Momentum"
  | "Volatility"
  | "Volume"
  | "Structure";

export interface IndicatorClusterMeta {
  key: string;
  label: string;
  cluster: IndicatorClusterName;
}

export const INDICATOR_CLUSTER_META: readonly IndicatorClusterMeta[] = [
  // Trend (6)
  { key: "priceMovement", label: "Price Action", cluster: "Trend" },
  { key: "marketDirection", label: "Market Regime", cluster: "Trend" },
  { key: "macd", label: "MACD", cluster: "Trend" },
  { key: "adx", label: "ADX", cluster: "Trend" },
  { key: "ichimoku", label: "Ichimoku", cluster: "Trend" },
  { key: "parabolicSar", label: "Parabolic SAR", cluster: "Trend" },
  // Momentum (5)
  { key: "momentum", label: "RSI", cluster: "Momentum" },
  { key: "stochastic", label: "Stochastic %K", cluster: "Momentum" },
  { key: "williamsR", label: "Williams %R", cluster: "Momentum" },
  { key: "cci", label: "CCI", cluster: "Momentum" },
  { key: "roc", label: "ROC", cluster: "Momentum" },
  // Volatility (2)
  { key: "bollingerBands", label: "Bollinger Bands", cluster: "Volatility" },
  { key: "atr", label: "ATR", cluster: "Volatility" },
  // Volume (4)
  { key: "volume", label: "Volume Surge", cluster: "Volume" },
  { key: "obv", label: "OBV", cluster: "Volume" },
  { key: "vwap", label: "VWAP", cluster: "Volume" },
  { key: "chaikinMoneyFlow", label: "Chaikin MF", cluster: "Volume" },
  // Structure (2)
  { key: "fibonacciRetracements", label: "Fibonacci", cluster: "Structure" },
  { key: "pivotPoints", label: "Pivot Points", cluster: "Structure" },
] as const;

export const HIGH_COLLINEARITY_THRESHOLD = 0.8;

export interface CollinearPair {
  indicatorA: string;
  labelA: string;
  clusterA: IndicatorClusterName;
  indicatorB: string;
  labelB: string;
  clusterB: IndicatorClusterName;
  correlation: number;
}

export interface FactorOrthogonalityMetric {
  key: string;
  label: string;
  cluster: IndicatorClusterName;
  vif: number;
  vifWeight: number;
  orthogonalityScore: number;
  maxAbsCorrelation: number;
}

export interface IndicatorCollinearityResult {
  keys: string[];
  labels: string[];
  clusters: IndicatorClusterName[];
  matrix: number[][];
  metrics: FactorOrthogonalityMetric[];
  highCollinearityPairs: CollinearPair[];
  lookbackBars: number;
  overallRedundancyScore: number;
}

/**
 * Converts a BUY/SELL/HOLD signal into a numeric value (+1, -1, 0).
 * @param {string | undefined} signal Indicator signal string.
 * @return {number} Numeric representation.
 */
export function signalToNumeric(signal?: string): number {
  if (signal === "BUY") return 1;
  if (signal === "SELL") return -1;
  return 0;
}

/**
 * Rounds a number to 4 decimal places if finite, else 0.
 * @param {number} val Input number.
 * @return {number} Rounded finite number.
 */
function round4(val: number): number {
  return Number.isFinite(val) ? Math.round(val * 10000) / 10000 : 0;
}

/**
 * Computes Pearson correlation between two equal-length Float64Arrays.
 * @param {Float64Array} xs First signal series.
 * @param {Float64Array} ys Second signal series.
 * @return {number} Pearson r in [-1, 1].
 */
export function computePearsonCorrelation(
  xs: Float64Array,
  ys: Float64Array
): number {
  const n = Math.min(xs.length, ys.length);
  if (n < 2) return 0;

  let sumX = 0;
  let sumY = 0;
  let sumX2 = 0;
  let sumY2 = 0;
  let sumXY = 0;

  for (let i = 0; i < n; i++) {
    const x = xs[i];
    const y = ys[i];
    sumX += x;
    sumY += y;
    sumX2 += x * x;
    sumY2 += y * y;
    sumXY += x * y;
  }

  const num = n * sumXY - sumX * sumY;
  const varX = n * sumX2 - sumX * sumX;
  const varY = n * sumY2 - sumY * sumY;
  const denom = Math.sqrt(Math.max(0, varX) * Math.max(0, varY));
  if (!Number.isFinite(denom) || denom <= 1e-12) {
    return 0;
  }
  const r = num / denom;
  return round4(Math.max(-1, Math.min(1, r)));
}

/**
 * Computes VIF via regularized Gauss-Jordan inversion.
 * @param {Array.<Array.<number>>} matrix Square correlation matrix.
 * @return {number[]} VIF value for each indicator.
 */
export function computeVifFromCorrelationMatrix(matrix: number[][]): number[] {
  const n = matrix.length;
  if (n === 0) return [];

  const reg = 1e-3;
  const aug: number[][] = new Array(n);
  for (let i = 0; i < n; i++) {
    const row = new Array(2 * n).fill(0);
    for (let j = 0; j < n; j++) {
      row[j] = (matrix[i]?.[j] ?? 0) + (i === j ? reg : 0);
    }
    row[n + i] = 1;
    aug[i] = row;
  }

  for (let col = 0; col < n; col++) {
    let pivotRow = col;
    let maxVal = Math.abs(aug[col][col]);
    for (let r = col + 1; r < n; r++) {
      const candidate = Math.abs(aug[r][col]);
      if (candidate > maxVal) {
        maxVal = candidate;
        pivotRow = r;
      }
    }
    if (pivotRow !== col) {
      const tmp = aug[col];
      aug[col] = aug[pivotRow];
      aug[pivotRow] = tmp;
    }

    const pivot = aug[col][col];
    if (Math.abs(pivot) < 1e-12) {
      continue;
    }
    for (let j = 0; j < 2 * n; j++) {
      aug[col][j] /= pivot;
    }
    for (let r = 0; r < n; r++) {
      if (r === col) continue;
      const factor = aug[r][col];
      if (factor === 0) continue;
      for (let j = 0; j < 2 * n; j++) {
        aug[r][j] -= factor * aug[col][j];
      }
    }
  }

  const vifs: number[] = new Array(n);
  for (let i = 0; i < n; i++) {
    const diag = aug[i][n + i];
    const bounded = Number.isFinite(diag) ?
      Math.max(1.0, Math.min(50, diag)) :
      1.0;
    vifs[i] = Math.round(bounded * 100) / 100;
  }
  return vifs;
}

/**
 * Builds the 19x19 correlation matrix, VIFs, and >0.80 collinearity pairs.
 * @param {Record<string, Float64Array>} signalSeries Numeric series per key.
 * @param {number} lookbackBars Number of historical bars evaluated.
 * @return {IndicatorCollinearityResult} Collinearity analysis result.
 */
export function computeIndicatorCollinearityFromSignals(
  signalSeries: Record<string, Float64Array>,
  lookbackBars: number
): IndicatorCollinearityResult {
  const n = INDICATOR_CLUSTER_META.length;
  const keys = INDICATOR_CLUSTER_META.map((m) => m.key);
  const labels = INDICATOR_CLUSTER_META.map((m) => m.label);
  const clusters = INDICATOR_CLUSTER_META.map((m) => m.cluster);

  const matrix: number[][] = Array.from({ length: n }, () =>
    new Array(n).fill(0)
  );
  const highCollinearityPairs: CollinearPair[] = [];

  for (let i = 0; i < n; i++) {
    matrix[i][i] = 1;
    const xs = signalSeries[keys[i]];
    for (let j = i + 1; j < n; j++) {
      const ys = signalSeries[keys[j]];
      const r = xs && ys ? computePearsonCorrelation(xs, ys) : 0;
      matrix[i][j] = r;
      matrix[j][i] = r;

      if (Math.abs(r) > HIGH_COLLINEARITY_THRESHOLD) {
        highCollinearityPairs.push({
          indicatorA: keys[i],
          labelA: labels[i],
          clusterA: clusters[i],
          indicatorB: keys[j],
          labelB: labels[j],
          clusterB: clusters[j],
          correlation: r,
        });
      }
    }
  }

  highCollinearityPairs.sort(
    (a, b) => Math.abs(b.correlation) - Math.abs(a.correlation)
  );

  const vifs = computeVifFromCorrelationMatrix(matrix);
  const metrics: FactorOrthogonalityMetric[] = [];
  let sumRedundancy = 0;

  for (let i = 0; i < n; i++) {
    let maxAbs = 0;
    for (let j = 0; j < n; j++) {
      if (i === j) continue;
      const absR = Math.abs(matrix[i][j]);
      if (absR > maxAbs) maxAbs = absR;
    }
    const vif = vifs[i];
    const vifWeight = Math.round((1 / vif) * 10000) / 10000;
    const orthogonalityScore = Math.round((1 - maxAbs) * 100);
    sumRedundancy += maxAbs;

    metrics.push({
      key: keys[i],
      label: labels[i],
      cluster: clusters[i],
      vif,
      vifWeight,
      orthogonalityScore,
      maxAbsCorrelation: round4(maxAbs),
    });
  }

  const overallRedundancyScore = Math.round((sumRedundancy / n) * 100);

  return {
    keys,
    labels,
    clusters,
    matrix,
    metrics,
    highCollinearityPairs,
    lookbackBars,
    overallRedundancyScore,
  };
}

/**
 * Extracts a numeric signal from MultiIndicatorResult for a given key.
 * @param {MultiIndicatorResult} res Multi-indicator evaluation output.
 * @param {string} key Indicator key.
 * @return {number} +1 (BUY), -1 (SELL), or 0 (HOLD).
 */
function extractIndicatorSignal(
  res: MultiIndicatorResult,
  key: string
): number {
  const rec = (
    res as unknown as Record<string, { signal?: string } | undefined>
  )[key];
  return signalToNumeric(rec?.signal);
}

/**
 * Evaluates all 19 indicators over historical bars in O(1) aux space per bar
 * (using index-bounded endIndex) and computes the 19x19 collinearity matrix.
 * @param {object} symbolData Symbol OHLCV arrays.
 * @param {object} marketData Benchmark (SPY) close/volume arrays.
 * @param {object} config Optional indicator period overrides.
 * @param {number} lookbackBars Number of trailing bars to sample (default 60).
 * @return {IndicatorCollinearityResult} Collinearity matrix and VIF metrics.
 */
export function computeIndicatorCollinearityMatrix(
  symbolData: {
    closes: number[];
    highs?: number[];
    lows?: number[];
    opens?: number[];
    volumes?: number[];
  },
  marketData: { closes: number[]; volumes?: number[] },
  config: {
    rsiPeriod?: number;
    rocPeriod?: number;
    marketFastPeriod?: number;
    marketSlowPeriod?: number;
  } = {},
  lookbackBars = 60
): IndicatorCollinearityResult {
  const totalBars = symbolData.closes.length;
  const minWarmup = 30;
  const startBar = Math.max(minWarmup, totalBars - lookbackBars);
  const sampleCount = Math.max(0, totalBars - startBar);

  const series: Record<string, Float64Array> = {};
  for (const meta of INDICATOR_CLUSTER_META) {
    series[meta.key] = new Float64Array(sampleCount);
  }

  const allKeys = INDICATOR_CLUSTER_META.map((m) => m.key);
  const marketTotal = marketData.closes.length;

  for (let idx = 0; idx < sampleCount; idx++) {
    const endIndex = startBar + idx + 1;
    const marketEndIndex = Math.min(marketTotal, endIndex);
    const evalResult = evaluateAllIndicators(
      symbolData,
      marketData,
      { ...config, enabledIndicators: allKeys },
      undefined,
      endIndex,
      marketEndIndex
    );

    for (let k = 0; k < allKeys.length; k++) {
      const key = allKeys[k];
      series[key][idx] = extractIndicatorSignal(evalResult, key);
    }
  }

  return computeIndicatorCollinearityFromSignals(series, sampleCount);
}

/**
 * Computes a VIF-weighted signal confidence score (0..100) so collinear
 * indicators do not artificially inflate conviction.
 * @param {Record<string, string>} signals Map of key to BUY/SELL/HOLD.
 * @param {Record<string, number>} vifWeights Map of key -> 1/VIF weight.
 * @return {number} Weighted net conviction score (-100 to +100).
 */
export function computeVifWeightedSignalScore(
  signals: Record<string, string>,
  vifWeights: Record<string, number>
): number {
  let weightedSum = 0;
  let totalWeight = 0;

  for (const [key, sig] of Object.entries(signals)) {
    const w = vifWeights[key];
    const weight =
      typeof w === "number" && Number.isFinite(w) && w > 0 ?
        w :
        1;
    weightedSum += signalToNumeric(sig) * weight;
    totalWeight += weight;
  }

  if (totalWeight <= 0) return 0;
  return Math.round((weightedSum / totalWeight) * 100);
}

export const getIndicatorCollinearityCall = onCall(
  {
    secrets: ["TWELVE_DATA_API_KEY"],
  },
  async (request) => {
    if (!request.auth || !request.auth.uid) {
      throw new HttpsError(
        "unauthenticated",
        "Authentication is required to compute indicator collinearity."
      );
    }

    const rawSymbol =
      typeof request.data?.symbol === "string" ?
        request.data.symbol.trim().toUpperCase() :
        "";
    if (!/^[A-Z0-9.^=-]{1,15}$/.test(rawSymbol)) {
      throw new HttpsError(
        "invalid-argument",
        "A valid ticker symbol is required."
      );
    }

    const rawLookback = Number(request.data?.lookbackBars ?? 60);
    const lookbackBars = Number.isFinite(rawLookback) ?
      Math.max(20, Math.min(120, Math.round(rawLookback))) :
      60;

    try {
      const [symData, spyData] = await Promise.all([
        getMarketData(rawSymbol, 50, 200, "1d", "1y"),
        rawSymbol === "SPY" ?
          Promise.resolve(null) :
          getMarketData("SPY", 50, 200, "1d", "1y"),
      ]);

      if (!symData || !symData.closes || symData.closes.length < 35) {
        throw new HttpsError(
          "not-found",
          `Insufficient historical bars for ${rawSymbol}.`
        );
      }

      const marketData = spyData ?? symData;
      const result = computeIndicatorCollinearityMatrix(
        {
          closes: symData.closes,
          highs: symData.highs,
          lows: symData.lows,
          opens: symData.opens,
          volumes: symData.volumes,
        },
        {
          closes: marketData.closes,
          volumes: marketData.volumes,
        },
        {},
        lookbackBars
      );

      return sanitizeNonFiniteNumbers(result);
    } catch (err) {
      if (err instanceof HttpsError) throw err;
      logger.error("Error computing indicator collinearity", err);
      throw new HttpsError(
        "internal",
        "Failed to compute indicator collinearity."
      );
    }
  }
);
