/**
 * Gamma Exposure (GEX) Analysis Module
 *
 * Computes net dealer gamma exposure from options chain data.
 * Positive GEX → dealers are net long gamma (price pinning / mean-reverting).
 * Negative GEX → dealers are net short gamma (trend amplifying).
 *
 * GEX per strike = (call_gamma × call_OI − put_gamma × put_OI)
 *                 × 100 × spotPrice² × 0.01
 * Black-Scholes gamma: Γ = N'(d1) / (S × σ × √T)
 */

import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import { getFirestore } from "firebase-admin/firestore";
import { IndicatorResult } from "./technical-indicators";
import {
  getYahooOptionsResult,
  fetchOptionsFlowForSymbols,
} from "./options-flow-utils";

const db = getFirestore();

// GEX cache collection
const GEX_CACHE_COLLECTION = "gamma_exposure";
const GEX_CACHE_TTL = 4 * 60 * 60 * 1000; // 4 hours
const INTRADAY_GEX_CACHE_TTL = 5 * 60 * 1000; // 5 minutes for 0DTE/1DTE

export interface GexStrikeLevel {
  strike: number;
  callGamma: number;
  putGamma: number;
  callOI: number;
  putOI: number;
  callGEX: number;
  putGEX: number;
  netGEX: number; // positive = long gamma dealer, negative = short gamma dealer
}

export interface GammaExposureData {
  symbol: string;
  spotPrice: number;
  totalCallGEX: number;
  totalPutGEX: number;
  totalNetGEX: number; // sum of all strikes
  gammaFlip: number | null; // strike where net GEX crosses zero
  callWall: number | null; // strike with highest positive GEX
  putWall: number | null; // strike with highest negative GEX
  pTrans?: number | null; // Positive transition
  nTrans?: number | null; // Negative transition
  cotmp?: number | null; // Center of Put Mass
  plusGex?: number | null; // T1 Target (+GEX strike)
  maxGammaStrike: number | null; // strike with highest absolute net GEX
  gexByStrike: GexStrikeLevel[];
  dealerPositioning: "long_gamma" | "short_gamma" | "neutral";
  signalStrength: number; // 0–100 expressing conviction
  updatedAt: number;
  expirationFilter?: string;
  gexRatio: number;
  riskFreeRate: number; // The interest rate used for calculations
  pinMagnetStrike?: number | null;
  pinMagnetStrength?: number;
  charmDecay1h?: number;
  charmDecay3h?: number;
  estimatedRehedgeShares?: number;
  gexSensitivity?: {
    spotMinus2Pct: number;
    spotMinus1Pct: number;
    spotCurrent: number;
    spotPlus1Pct: number;
    spotPlus2Pct: number;
  };
}

/**
 * Convert per-dollar option gamma to dollar exposure for a 1% spot move.
 * @param {number} gamma - Option gamma per $1 underlying move.
 * @param {number} openInterest - Open contract count.
 * @param {number} spotPrice - Current underlying price.
 * @return {number} Dollar gamma exposure for a 1% underlying move.
 */
export function scaleGammaExposure(
  gamma: number,
  openInterest: number,
  spotPrice: number
): number {
  return gamma * openInterest * 100 * spotPrice * spotPrice * 0.01;
}

/**
 * Standard normal PDF (probability density function).
 * @param {number} x - The value to evaluate the PDF at.
 * @return {number} The PDF value.
 */
function normalPDF(x: number): number {
  return Math.exp(-0.5 * x * x) / Math.sqrt(2 * Math.PI);
}

/**
 * Compute Black-Scholes gamma for a single option.
 * @param {number} S - Current underlying price
 * @param {number} K - Strike price
 * @param {number} T - Time to expiration in years
 * @param {number} r - Risk-free rate (default 0.05)
 * @param {number} sigma - Implied volatility (annualized, e.g. 0.25 for 25%)
 * @return {number} Gamma value or 0 on invalid inputs
 */
export function computeBlackScholesGamma(
  S: number,
  K: number,
  T: number,
  r: number,
  sigma: number
): number {
  if (S <= 0 || K <= 0 || T <= 0 || sigma <= 0) return 0;

  const sqrtT = Math.sqrt(T);
  const d1 = (Math.log(S / K) + (r + 0.5 * sigma * sigma) * T) /
    (sigma * sqrtT);

  return normalPDF(d1) / (S * sigma * sqrtT);
}

/**
 * Compute GEX for each strike from options chain data.
 * @param {object} options - Options chain data
 * @param {number} spotPrice - Current underlying price
 * @param {number} riskFreeRate - Risk-free rate (default 0.05)
 * @return {GexStrikeLevel[]} Array of GEX levels per strike
 */
export function computeGEXByStrike(
  options: {
    calls: Array<{
      strike: number;
      impliedVolatility?: number;
      openInterest?: number;
      expiration?: Date | number;
    }>;
    puts: Array<{
      strike: number;
      impliedVolatility?: number;
      openInterest?: number;
      expiration?: Date | number;
    }>;
    expirationDate?: Date;
  },
  spotPrice: number,
  riskFreeRate = 0.05
): GexStrikeLevel[] {
  if (!spotPrice || spotPrice <= 0) return [];

  const now = Date.now();

  // Build a map of strike → { callGamma, callOI, putGamma, putOI }
  const strikeMap: Map<number, Omit<GexStrikeLevel,
    "netGEX" | "callGEX" | "putGEX">> = new Map();

  const processOption = (
    opt: {
      strike: number;
      impliedVolatility?: number;
      openInterest?: number;
      expiration?: Date | number;
    },
    side: "call" | "put",
    defaultExpiration?: Date
  ) => {
    const strike = opt.strike;
    if (!strike || strike <= 0) return;

    // Compute time to expiration in years
    let expirationMs: number | null = null;
    const rawExp = opt.expiration ?? defaultExpiration;
    if (rawExp) {
      expirationMs = rawExp instanceof Date ?
        rawExp.getTime() :
        rawExp as number;
    }
    const T = expirationMs ?
      Math.max((expirationMs - now) / (365 * 24 * 60 * 60 * 1000), 0.001) :
      0.05;

    const sigma = (opt.impliedVolatility || 0);
    const effectiveSigma = sigma > 0 ? sigma : 0.3; // fallback to 30% IV

    const gamma = computeBlackScholesGamma(
      spotPrice, strike, T, riskFreeRate, effectiveSigma
    );
    const oi = opt.openInterest || 0;

    if (!strikeMap.has(strike)) {
      strikeMap.set(strike, {
        strike,
        callGamma: 0,
        putGamma: 0,
        callOI: 0,
        putOI: 0,
      });
    }

    const entry = strikeMap.get(strike)!;
    if (side === "call") {
      entry.callGamma = gamma;
      entry.callOI = oi;
    } else {
      entry.putGamma = gamma;
      entry.putOI = oi;
    }
  };

  for (const call of options.calls || []) {
    processOption(call, "call", options.expirationDate);
  }
  for (const put of options.puts || []) {
    processOption(put, "put", options.expirationDate);
  }

  // Convert to dollar GEX for a 1% underlying move.
  const result: GexStrikeLevel[] = [];
  for (const entry of strikeMap.values()) {
    const callGEX = scaleGammaExposure(
      entry.callGamma, entry.callOI, spotPrice
    );
    const putGEX = scaleGammaExposure(
      entry.putGamma, entry.putOI, spotPrice
    );
    const netGEX = callGEX - putGEX;

    result.push({
      ...entry,
      callGEX,
      putGEX,
      netGEX,
    });
  }

  return result.sort((a, b) => a.strike - b.strike);
}

/**
 * Aggregate GEX across all option expirations.
 * @param {Array<Array<GexStrikeLevel>>} allExpirationGEX - Levels.
 * @return {Array<GexStrikeLevel>} Aggregatd levels.
 */
export function aggregateGEXByStrike(
  allExpirationGEX: GexStrikeLevel[][]
): GexStrikeLevel[] {
  const aggregateMap: Map<number, GexStrikeLevel> = new Map();

  for (const strikeList of allExpirationGEX) {
    for (const level of strikeList) {
      if (aggregateMap.has(level.strike)) {
        const existing = aggregateMap.get(level.strike)!;
        existing.callGamma += level.callGamma;
        existing.putGamma += level.putGamma;
        existing.callOI += level.callOI;
        existing.putOI += level.putOI;
        existing.callGEX += level.callGEX;
        existing.putGEX += level.putGEX;
        existing.netGEX += level.netGEX;
      } else {
        aggregateMap.set(level.strike, { ...level });
      }
    }
  }

  return Array.from(aggregateMap.values()).sort((a, b) => a.strike - b.strike);
}

/**
 * Find the gamma flip point — the strike where cumulative GEX
 * transitions from positive to negative (or vice versa) nearest to spot price.
 * @param {GexStrikeLevel[]} gexByStrike - GEX levels.
 * @param {number} spotPrice - Spot price.
 * @return {number | null} Gamma flip level.
 */
export function computeGammaFlipLevel(
  gexByStrike: GexStrikeLevel[],
  spotPrice: number
): number | null {
  if (gexByStrike.length < 2) return null;

  // Defensive check: Only clone and sort if not already in sorted order
  let isSorted = true;
  for (let i = 1; i < gexByStrike.length; i++) {
    if (gexByStrike[i].strike < gexByStrike[i - 1].strike) {
      isSorted = false;
      break;
    }
  }
  const sorted = isSorted ?
    gexByStrike :
    [...gexByStrike].sort((a, b) => a.strike - b.strike);

  let flipStrike: number | null = null;
  let closestDistance = Infinity;

  for (let i = 1; i < sorted.length; i++) {
    const prev = sorted[i - 1];
    const curr = sorted[i];

    if (prev.netGEX !== 0 && curr.netGEX !== 0 &&
      Math.sign(prev.netGEX) !== Math.sign(curr.netGEX)) {
      // Linear interpolation for the exact crossing
      const crossingStrike = prev.strike +
        (curr.strike - prev.strike) * Math.abs(prev.netGEX) /
        (Math.abs(prev.netGEX) + Math.abs(curr.netGEX));

      const dist = Math.abs(crossingStrike - spotPrice);
      if (dist < closestDistance) {
        closestDistance = dist;
        flipStrike = Math.round(crossingStrike * 100) / 100;
      }
    }
  }

  return flipStrike;
}

/**
 * Find all strike levels where GEX transitions between positive and negative.
 * @param {GexStrikeLevel[]} gexByStrike - GEX levels.
 * @return {number[]} Array of transition strikes.
 */
function findFlipStrikes(gexByStrike: GexStrikeLevel[]): number[] {
  if (gexByStrike.length < 2) return [];

  let isSorted = true;
  for (let i = 1; i < gexByStrike.length; i++) {
    if (gexByStrike[i].strike < gexByStrike[i - 1].strike) {
      isSorted = false;
      break;
    }
  }
  const sorted = isSorted ?
    gexByStrike :
    [...gexByStrike].sort((a, b) => a.strike - b.strike);

  const flips: number[] = [];

  for (let i = 1; i < sorted.length; i++) {
    const prev = sorted[i - 1];
    const curr = sorted[i];

    if (prev.netGEX !== 0 && curr.netGEX !== 0 &&
      Math.sign(prev.netGEX) !== Math.sign(curr.netGEX)) {
      const crossingStrike = prev.strike +
        (curr.strike - prev.strike) * Math.abs(prev.netGEX) /
        (Math.abs(prev.netGEX) + Math.abs(curr.netGEX));
      flips.push(Math.round(crossingStrike * 100) / 100);
    }
  }
  return flips.sort((a, b) => a - b);
}

/**
 * Find the strike with the highest absolute net GEX (strongest gravity well).
 * @param {GexStrikeLevel[]} gexByStrike - GEX levels.
 * @return {number | null} Strike with highest absolute net GEX.
 */
export function findMaxGammaStrike(
  gexByStrike: GexStrikeLevel[]
): number | null {
  if (gexByStrike.length === 0) return null;
  return gexByStrike.reduce((maxLevel, level) =>
    Math.abs(level.netGEX) > Math.abs(maxLevel.netGEX) ? level : maxLevel
  ).strike;
}

/**
 * Helper to compute total Net GEX at a specific hypothetical spot price.
 * Performance Optimization: Directly computes net GEX scalar sum across
 * options contracts without instantiating strike Map objects, per-strike
 * level records, or array sorting.
 * @param {any} optionsChain - Options chain object.
 * @param {number} spotPrice - Spot price to evaluate at.
 * @param {number} riskFreeRate - Risk-free interest rate.
 * @return {number} The computed GEX value.
 */
function computeTotalNetGexAtSpot(
  optionsChain: any,
  spotPrice: number,
  riskFreeRate: number
): number {
  if (!spotPrice || spotPrice <= 0 || !optionsChain?.options) return 0;

  const now = Date.now();
  let totalNetGEX = 0;

  for (const expiration of optionsChain.options) {
    const defaultExp = expiration.expirationDate;

    for (const side of ["calls", "puts"] as const) {
      const opts = expiration[side];
      if (!opts) continue;
      const isCall = side === "calls";

      for (let i = 0; i < opts.length; i++) {
        const opt = opts[i];
        const strike = opt.strike;
        if (!strike || strike <= 0) continue;

        let expirationMs: number | null = null;
        const rawExp = opt.expiration ?? defaultExp;
        if (rawExp) {
          expirationMs = rawExp instanceof Date ?
            rawExp.getTime() :
            (typeof rawExp === "number" ?
              rawExp :
              new Date(rawExp as string).getTime());
        }
        const T = expirationMs && !isNaN(expirationMs) ?
          Math.max((expirationMs - now) / (365 * 24 * 60 * 60 * 1000), 0.001) :
          0.05;

        const sigma = opt.impliedVolatility || 0;
        const effectiveSigma = sigma > 0 ? sigma : 0.3;

        const gamma = computeBlackScholesGamma(
          spotPrice, strike, T, riskFreeRate, effectiveSigma
        );
        const oi = opt.openInterest || 0;

        if (gamma > 0 && oi > 0) {
          const dollarGex = scaleGammaExposure(gamma, oi, spotPrice);
          if (isCall) {
            totalNetGEX += dollarGex;
          } else {
            totalNetGEX -= dollarGex;
          }
        }
      }
    }
  }

  return totalNetGEX;
}

/**
 * Compute full GammaExposureData from options chain.
 * @param {string} symbol - Ticker symbol.
 * @param {number} spotPrice - Current price.
 * @param {object} optionsChain - Options chain information.
 * @param {number} [riskFreeRate] - Risk-free rate (optional, defaults to 0.05).
 * @return {GammaExposureData} Gamma exposure summary.
 */
export function computeGammaExposure(
  symbol: string,
  spotPrice: number,
  optionsChain: {
    options: Array<{
      calls?: Array<{
        strike: number;
        impliedVolatility?: number;
        openInterest?: number;
        expiration?: Date | number;
      }>;
      puts?: Array<{
        strike: number;
        impliedVolatility?: number;
        openInterest?: number;
        expiration?: Date | number;
      }>;
      expirationDate?: Date;
    }>;
  },
  riskFreeRate = 0.05
): GammaExposureData {
  const allExpirationGEX: GexStrikeLevel[][] = [];

  for (const expiration of optionsChain.options || []) {
    const gex = computeGEXByStrike(
      {
        calls: expiration.calls || [],
        puts: expiration.puts || [],
        expirationDate: expiration.expirationDate,
      },
      spotPrice,
      riskFreeRate
    );
    if (gex.length > 0) {
      allExpirationGEX.push(gex);
    }
  }

  const gexByStrike = aggregateGEXByStrike(allExpirationGEX);

  const totalCallGEX = gexByStrike.reduce((sum, l) => sum + l.callGEX, 0);
  const totalPutGEX = gexByStrike.reduce((sum, l) => sum + l.putGEX, 0);
  const totalNetGEX = totalCallGEX - totalPutGEX;

  const gammaFlip = computeGammaFlipLevel(
    gexByStrike, spotPrice
  );
  const maxGammaStrike = findMaxGammaStrike(gexByStrike);

  // Find call/put walls
  let callWall: number | null = null;
  let maxCallGEXVal = -1;
  let putWall: number | null = null;
  let maxPutGEXVal = -1;

  for (const s of gexByStrike) {
    if (s.callGEX > maxCallGEXVal && s.callOI > 0) {
      maxCallGEXVal = s.callGEX;
      callWall = s.strike;
    }
    if (s.putGEX > maxPutGEXVal && s.putOI > 0) {
      maxPutGEXVal = s.putGEX;
      putWall = s.strike;
    }
  }

  const gexRatio = (totalCallGEX + totalPutGEX) > 0 ?
    totalCallGEX / (totalCallGEX + totalPutGEX) :
    0.5;

  let dealerPositioning: "long_gamma" | "short_gamma" | "neutral";
  const absGEX = Math.abs(totalNetGEX);
  const threshold = 1e6; // $1M threshold for neutral zone
  if (absGEX < threshold) {
    dealerPositioning = "neutral";
  } else if (totalNetGEX > 0) {
    dealerPositioning = "long_gamma";
  } else {
    dealerPositioning = "short_gamma";
  }

  // Normalize signal strength 0–100 based on GEX magnitude
  // relative to typical range
  // Use $1B as the "max" scale (very high GEX for mega-caps)
  const gexMagnitude = Math.min(Math.abs(totalNetGEX) / 1e9, 1.0);
  const signalStrength = Math.round(gexMagnitude * 100);

  // Stress Testing Spot-Shifting sensitivity
  const gexSensitivity = {
    spotMinus2Pct: computeTotalNetGexAtSpot(
      optionsChain, spotPrice * 0.98, riskFreeRate),
    spotMinus1Pct: computeTotalNetGexAtSpot(
      optionsChain, spotPrice * 0.99, riskFreeRate),
    spotCurrent: totalNetGEX,
    spotPlus1Pct: computeTotalNetGexAtSpot(
      optionsChain, spotPrice * 1.01, riskFreeRate),
    spotPlus2Pct: computeTotalNetGexAtSpot(
      optionsChain, spotPrice * 1.02, riskFreeRate),
  };

  // 11 Rules Terminology Mapping
  // pTrans: Positive transition (regime flip above/at spot)
  // nTrans: Negative transition (regime flip below spot)
  let pTrans: number | null = gammaFlip;
  let nTrans: number | null = gammaFlip;

  // Refined transition detection: Look for flips specifically above/below spot
  const sortedFlips = findFlipStrikes(gexByStrike);
  if (sortedFlips.length > 0) {
    const flipsAbove = sortedFlips.filter((s) => s >= spotPrice);
    const flipsBelow = sortedFlips.filter((s) => s < spotPrice);

    if (flipsAbove.length > 0) {
      pTrans = flipsAbove[0]; // Nearest flip above/at spot
    }
    if (flipsBelow.length > 0) {
      nTrans = flipsBelow[flipsBelow.length - 1]; // Nearest flip below spot
    }

    // Ensure Rule 4 compatibility: pTrans sits above nTrans
    if (pTrans !== null && nTrans !== null && pTrans <= nTrans) {
      // If we only have one flip or they are inverted,
      // check if we have other flips
      if (flipsAbove.length > 1) {
        pTrans = flipsAbove[1];
      } else if (flipsBelow.length > 1) {
        nTrans = flipsBelow[flipsBelow.length - 2];
      }
    }
  }

  const plusGex = callWall || maxGammaStrike ||
    (spotPrice > 0 ? Math.round(spotPrice * 1.05 * 100) / 100 : null);
  const cotmp = putWall || maxGammaStrike ||
    (spotPrice > 0 ? Math.round(spotPrice * 0.95 * 100) / 100 : null);

  // Robust structural fallbacks if no zero-crossings exist in the options chain
  if (pTrans === null) {
    if (totalNetGEX >= 0) {
      // In net long gamma regime, structural support is provided
      // at COTMP/putWall
      pTrans = cotmp || (spotPrice > 0 ?
        Math.round(spotPrice * 0.98 * 100) / 100 : null);
    } else {
      // In net short gamma regime, positive transition is above spot
      pTrans = plusGex || (spotPrice > 0 ?
        Math.round(spotPrice * 1.02 * 100) / 100 : null);
    }
  }

  if (nTrans === null) {
    if (totalNetGEX >= 0) {
      nTrans = pTrans !== null ?
        Math.round(pTrans * 0.95 * 100) / 100 :
        (spotPrice > 0 ? Math.round(spotPrice * 0.93 * 100) / 100 : null);
    } else {
      nTrans = cotmp || (spotPrice > 0 ?
        Math.round(spotPrice * 0.95 * 100) / 100 : null);
    }
  }

  // Ensure Rule 4 compatibility: pTrans sits above nTrans
  if (pTrans !== null && nTrans !== null && pTrans <= nTrans) {
    if (totalNetGEX >= 0) {
      nTrans = Math.round(pTrans * 0.95 * 100) / 100;
    } else {
      pTrans = Math.round(nTrans * 1.05 * 100) / 100;
    }
  }

  const intradayMetrics = computePinMagnetAndCharm(
    optionsChain,
    gexByStrike,
    spotPrice,
    riskFreeRate
  );

  return {
    symbol,
    spotPrice,
    totalCallGEX,
    totalPutGEX,
    totalNetGEX,
    gammaFlip,
    callWall,
    putWall,
    pTrans,
    nTrans,
    cotmp,
    plusGex,
    maxGammaStrike,
    gexByStrike,
    dealerPositioning,
    signalStrength,
    updatedAt: Date.now(),
    gexRatio,
    riskFreeRate,
    pinMagnetStrike: intradayMetrics.pinMagnetStrike,
    pinMagnetStrength: intradayMetrics.pinMagnetStrength,
    charmDecay1h: intradayMetrics.charmDecay1h,
    charmDecay3h: intradayMetrics.charmDecay3h,
    estimatedRehedgeShares: intradayMetrics.estimatedRehedgeShares,
    gexSensitivity,
  };
}

/**
 * Computes 4:00 PM Pin Magnet Strike and 1h/3h intraday Charm decay.
 * @param {any} optionsChain - Options chain object.
 * @param {GexStrikeLevel[]} gexByStrike - Aggregated GEX by strike.
 * @param {number} spotPrice - Current underlying price.
 * @param {number} riskFreeRate - Risk-free interest rate.
 * @return {object} Pin magnet and charm decay metrics.
 */
export function computePinMagnetAndCharm(
  optionsChain: {
    options: Array<{
      calls?: Array<{
        strike: number;
        impliedVolatility?: number;
        openInterest?: number;
        expiration?: Date | number;
      }>;
      puts?: Array<{
        strike: number;
        impliedVolatility?: number;
        openInterest?: number;
        expiration?: Date | number;
      }>;
      expirationDate?: Date;
    }>;
  },
  gexByStrike: GexStrikeLevel[],
  spotPrice: number,
  riskFreeRate = 0.05
): {
  pinMagnetStrike: number | null;
  pinMagnetStrength: number;
  charmDecay1h: number;
  charmDecay3h: number;
  estimatedRehedgeShares: number;
} {
  let pinMagnetStrike: number | null = null;
  let bestScore = -1;
  let bestStrikeAbsGex = 0;
  let totalAbsGex = 0;

  for (const s of gexByStrike) {
    const absGex = Math.abs(s.netGEX);
    totalAbsGex += absGex;
    const totalOi = s.callOI + s.putOI;
    if (totalOi <= 0) continue;
    const regimeWeight = s.netGEX > 0 ? s.netGEX : absGex * 0.25;
    const score = regimeWeight * Math.log1p(totalOi);
    if (score > bestScore) {
      bestScore = score;
      pinMagnetStrike = s.strike;
      bestStrikeAbsGex = absGex;
    }
  }

  const pinMagnetStrength = totalAbsGex > 0 ?
    Math.min(100, Math.round((bestStrikeAbsGex / totalAbsGex) * 100)) :
    0;

  let annualCharmDelta = 0;
  const now = Date.now();
  const yrMs = 365 * 24 * 60 * 60 * 1000;

  if (spotPrice > 0) {
    for (const exp of optionsChain.options || []) {
      const accumSide = (
        list: Array<{
          strike: number;
          impliedVolatility?: number;
          openInterest?: number;
          expiration?: Date | number;
        }>,
        sign: number
      ) => {
        for (const opt of list) {
          const oi = opt.openInterest || 0;
          if (oi <= 0 || !opt.strike || opt.strike <= 0) continue;
          const rawExp = opt.expiration ?? exp.expirationDate;
          const expMs = rawExp instanceof Date ?
            rawExp.getTime() :
            (typeof rawExp === "number" ? rawExp : now + 0.05 * yrMs);
          const T = Math.max((expMs - now) / yrMs, 0.002);
          const sigma = opt.impliedVolatility && opt.impliedVolatility > 0 ?
            opt.impliedVolatility :
            0.3;
          const sqrtT = Math.sqrt(T);
          const denom = sigma * sqrtT;
          if (denom <= 0) continue;
          const d1 = (Math.log(spotPrice / opt.strike) +
            (riskFreeRate + 0.5 * sigma * sigma) * T) / denom;
          const d2 = d1 - denom;
          const nPrime = Math.exp(-0.5 * d1 * d1) / Math.sqrt(2 * Math.PI);
          const charm = -nPrime *
            (2 * riskFreeRate * T - d2 * denom) / (2 * T * denom);
          if (Number.isFinite(charm)) {
            annualCharmDelta += sign * oi * 100 * charm;
          }
        }
      };
      accumSide(exp.calls || [], 1);
      accumSide(exp.puts || [], -1);
    }
  }

  const charmDecay1h = Math.round(annualCharmDelta / (365 * 24));
  const charmDecay3h = Math.round((annualCharmDelta * 3) / (365 * 24));
  const estimatedRehedgeShares = -charmDecay1h;

  return {
    pinMagnetStrike,
    pinMagnetStrength,
    charmDecay1h,
    charmDecay3h,
    estimatedRehedgeShares,
  };
}

/**
 * Evaluate GEX as a trading indicator signal.
 * Positive GEX (dealers long) → price pinning / mean-reversion → HOLD/BUY.
 * Negative GEX (dealers short) → trend amplification.
 * If price is above gamma flip → BUY context; below → SELL context.
 * @param {GammaExposureData} gexData - Gamma exposure data.
 * @return {IndicatorResult} Indicator signal.
 */
export function evaluateGammaExposure(
  gexData: GammaExposureData
): IndicatorResult {
  const {
    totalNetGEX, gammaFlip, spotPrice, dealerPositioning, maxGammaStrike,
    callWall, putWall, gexRatio,
  } = gexData;

  const absGEX = Math.abs(totalNetGEX);
  const threshold = 1e6;

  if (absGEX < threshold) {
    const valueStr = (totalNetGEX / 1e6).toFixed(0);
    return {
      value: totalNetGEX,
      signal: "HOLD",
      reason: `GEX near zero($${valueStr}M): neutral dealer positioning`,
      metadata: {
        dealerPositioning,
        gammaFlip,
        maxGammaStrike,
        callWall,
        putWall,
        pTrans: gexData.pTrans,
        nTrans: gexData.nTrans,
        cotmp: gexData.cotmp,
        plusGex: gexData.plusGex,
        gexRatio,
      },
    };
  }

  // Key signal logic:
  // 1. Price above gamma flip + dealers long gamma → BUY (supports pinning)
  // 2. Price below gamma flip + dealers short gamma → SELL (acceleration)
  // 3. Dealers long gamma regardless → mild BUY (stabilizing)
  // 4. Dealers short gamma regardless → mild SELL (amplifying)
  let signal: "BUY" | "SELL" | "HOLD";
  let reason: string;

  const gexMillions = (totalNetGEX / 1e6).toFixed(0);
  const flipStr = gammaFlip ? `$${gammaFlip.toFixed(2)}` : "N/A";
  const maxStr = maxGammaStrike ? `$${maxGammaStrike.toFixed(2)}` : "N/A";

  if (gammaFlip !== null) {
    if (spotPrice > gammaFlip && dealerPositioning === "long_gamma") {
      signal = "BUY";
      reason = `GEX + $${gexMillions}M: dealers long gamma, ` +
        `price above flip ${flipStr} → pinning support.` +
        `Max gamma @${maxStr}`;
    } else if (spotPrice < gammaFlip && dealerPositioning === "short_gamma") {
      signal = "SELL";
      reason = `GEX $${gexMillions}M: dealers short gamma, ` +
        `price below flip ${flipStr} → trend amplification risk.` +
        `Max gamma @${maxStr}`;
    } else if (spotPrice > gammaFlip && dealerPositioning === "short_gamma") {
      signal = "SELL";
      reason = `GEX $${gexMillions}M: dealers short gamma above flip` +
        ` ${flipStr} → potential breakdown.Max gamma @${maxStr}`;
    } else {
      // Below flip, long gamma → stabilizing below flip
      signal = "HOLD";
      reason = `GEX + $${gexMillions}M: dealers long gamma, ` +
        `price below flip ${flipStr} → mixed signals.` +
        `Max gamma @${maxStr}`;
    }
  } else {
    // No gamma flip (all same sign)
    if (dealerPositioning === "long_gamma") {
      signal = "BUY";
      reason = `GEX + $${gexMillions}M: dealers uniformly long gamma` +
        `→ strong pinning regime.Max gamma @${maxStr}`;
    } else {
      signal = "SELL";
      reason = `GEX $${gexMillions}M: dealers uniformly short gamma` +
        `→ trending / volatile regime.Max gamma @${maxStr}`;
    }
  }

  return {
    value: totalNetGEX,
    signal,
    reason,
    metadata: {
      dealerPositioning,
      gammaFlip,
      maxGammaStrike,
      totalNetGEX,
      callWall,
      putWall,
      pTrans: gexData.pTrans,
      nTrans: gexData.nTrans,
      cotmp: gexData.cotmp,
      plusGex: gexData.plusGex,
      gexRatio,
    },
  };
}

// ─── Firestore Cache ────────────────────────────────────────────────────────

const getCachedGEX = async (
  sym: string,
  ignoreExpiration = false,
  ttlMs = GEX_CACHE_TTL
): Promise<GammaExposureData | null> => {
  try {
    const coll = GEX_CACHE_COLLECTION;
    const doc = await db.collection(coll).doc(sym).get();
    if (!doc.exists) return null;
    const data = doc.data() as any;

    // Handle potential Firestore Timestamp
    let updatedAt = data.updatedAt;
    if (updatedAt && typeof updatedAt.toDate === "function") {
      updatedAt = updatedAt.toDate().getTime();
    }
    const updatedAtMs = typeof updatedAt === "number" ? updatedAt : 0;

    if (!ignoreExpiration && Date.now() - updatedAtMs > ttlMs) {
      logger.info(`GEX cache expired for ${sym}`);
      return null;
    }
    return { ...data, updatedAt: updatedAtMs } as GammaExposureData;
  } catch (e) {
    logger.warn(`Error reading GEX cache for ${sym}`, e);
    return null;
  }
};

const saveGEXCache = async (
  data: GammaExposureData,
  cacheKey: string
): Promise<void> => {
  try {
    await db.collection(GEX_CACHE_COLLECTION).doc(cacheKey).set(data);
  } catch (e) {
    logger.warn(`Error saving GEX cache for ${cacheKey}`, e);
  }
};

/**
 * Filter options chain based on the expiration filter.
 * @param {any} optionsChain - Options chain
 * @param {string} [filter] - Expiration filter
 * @return {any} Filtered options chain.
 */
function filterOptionsByExpiration(
  optionsChain: any,
  filter?: string
): any {
  if (!filter || filter === "all" || !optionsChain.options) {
    return optionsChain;
  }
  const now = Date.now();
  const filteredOptions = optionsChain.options.filter((opt: any) => {
    let expDate = opt.expirationDate;
    if (!expDate) {
      const c = opt.calls?.[0];
      const p = opt.puts?.[0];
      const exp = c?.expiration || p?.expiration;
      if (exp) expDate = new Date(exp);
    }
    if (!expDate) return false;

    const d = expDate instanceof Date ? expDate : new Date(expDate);
    const diffTime = d.getTime() - now;
    const days = Math.round(diffTime / (1000 * 60 * 60 * 24));
    const dayMs = 24 * 60 * 60 * 1000;

    if (filter === "0dte") {
      return diffTime >= -12 * 60 * 60 * 1000 && diffTime <= dayMs;
    }
    if (filter === "1dte") {
      return diffTime > dayMs && diffTime <= 2 * dayMs;
    }
    if (filter === "0-7") return days >= -1 && days <= 7;
    if (filter === "8-30") return days > 7 && days <= 30;
    if (filter === "30+") return days > 30;
    return true;
  });

  return { ...optionsChain, options: filteredOptions };
}

/**
 * Try to retrieve a dynamic risk-free rate from the latest macro assessment.
 * Falls back to 0.05 if unavailable.
 */
async function getDynamicRiskFreeRate(): Promise<number> {
  try {
    const snapshot = await db.collection("macro_assessments")
      .orderBy("timestamp", "desc")
      .limit(1)
      .get();
    if (!snapshot.empty) {
      const data = snapshot.docs[0].data();
      const tnxValue = data.indicators?.tnx?.value;
      if (typeof tnxValue === "number" && tnxValue > 0) {
        // Normalize TNX if it's like 42.5 (index value) vs 4.25 (percentage)
        const normTnx = tnxValue > 20 ? tnxValue / 10 : tnxValue;
        const rate = normTnx / 100;
        if (rate > 0 && rate < 0.15) { // sensible sanity checks
          return rate;
        }
      }
    }
  } catch (e) {
    logger.warn(
      "Error fetching dynamic risk-free rate from macro_assessments",
      e
    );
  }
  return 0.05;
}

/**
 * Compute GEX for a symbol by fetching its options chain.
 * Uses existing Firestore-cached options data to avoid rate limits.
 * @param {string} symbol - Ticker symbol.
 * @param {number} [providedSpotPrice] - Optional spot price from client.
 * @param {string} [expirationFilter] - Optional expiration date filter.
 * @param {number} [providedRiskFreeRate] - Optional interest/risk-free rate.
 * @param {boolean} [onlyUseCache] - If true, do not perform live data fetches.
 * @return {Promise<GammaExposureData | null>} Gamma exposure data or null.
 */
export async function fetchGammaExposure(
  symbol: string,
  providedSpotPrice?: number,
  expirationFilter?: string,
  providedRiskFreeRate?: number,
  onlyUseCache = false
): Promise<GammaExposureData | null> {
  const filter = expirationFilter || "all";
  const cacheKey = filter === "all" ? symbol : `${symbol}_${filter} `;
  const ttlMs = (filter === "0dte" || filter === "1dte") ?
    INTRADAY_GEX_CACHE_TTL :
    GEX_CACHE_TTL;

  // Check GEX cache first
  const cached = await getCachedGEX(cacheKey, false, ttlMs);
  const getFallbackGEX = async (): Promise<GammaExposureData | null> => {
    if (onlyUseCache) return null;
    return getCachedGEX(cacheKey, true);
  };

  // If we have a cache and either no provided price or price matches, use cache
  if (cached && (!providedSpotPrice ||
    Math.abs(cached.spotPrice - providedSpotPrice) /
    cached.spotPrice < 0.001)) {
    return cached;
  }

  try {
    // Attempt cache fetch first
    let optionsResult = await getYahooOptionsResult(symbol);

    if (!optionsResult || !optionsResult.options ||
      optionsResult.options.length === 0) {
      if (onlyUseCache) {
        logger.info(
          `onlyUseCache is active. Skipping live fetch for ${symbol}`
        );
        return null;
      }

      logger.info(
        `Options cache miss / empty for GEX: ${symbol}. ` +
        "Fetching live options."
      );
      // Triggers live API fetch & caching to firestore under the hood
      // The flow cache can be fresh while the options-chain cache is missing
      // or expired. Bypass it here so the provider chain is refreshed for GEX.
      await fetchOptionsFlowForSymbols([symbol], "all", true);
      // Retrieve again from cache
      optionsResult = await getYahooOptionsResult(symbol);
    }

    if (!optionsResult || !optionsResult.options ||
      optionsResult.options.length === 0) {
      logger.warn(
        `No options data available after live fetch for GEX: ${symbol} `
      );
      // Fallback to expired cache if available
      return await getFallbackGEX();
    }

    // Filter by options expiration date if requested
    const filteredResult = filterOptionsByExpiration(
      optionsResult,
      filter
    );

    if (!filteredResult.options || filteredResult.options.length === 0) {
      logger.warn(`No options found after filter ${filter}: ${symbol} `);
      return await getFallbackGEX();
    }

    // Prioritize provided spot price, then Yahoo quote
    const spotPrice = providedSpotPrice ||
      optionsResult.quote?.regularMarketPrice || 0;

    if (spotPrice <= 0) {
      logger.warn(`No spot price available for GEX: ${symbol} `);
      return await getFallbackGEX();
    }

    const riskFreeRate = providedRiskFreeRate || await getDynamicRiskFreeRate();

    // Compute GEX using the filtered chain
    const gexData = computeGammaExposure(
      symbol,
      spotPrice,
      filteredResult as any,
      riskFreeRate
    );

    gexData.expirationFilter = filter;

    // Save to GEX cache
    await saveGEXCache(gexData, cacheKey);

    return gexData;
  } catch (e) {
    logger.error(`Error computing GEX for ${symbol}`, e);
    return await getFallbackGEX();
  }
}

// ─── Firebase Callable ──────────────────────────────────────────────────────

/**
 * Callable Firebase Function to fetch Gamma Exposure data for a symbol.
 * @param req - Request.
 */
export const getGammaExposure = onCall({
  secrets: ["TWELVE_DATA_API_KEY"],
}, async (req) => {
  if (!req.auth) {
    throw new HttpsError("unauthenticated", "Authentication required.");
  }

  const symbol: string = req.data?.symbol;
  const spotPrice: number | undefined = req.data?.spotPrice;
  const expirationFilter: string | undefined = req.data?.expirationFilter;
  const riskFreeRate: number | undefined = req.data?.riskFreeRate;

  if (!symbol || typeof symbol !== "string") {
    throw new HttpsError("invalid-argument", "symbol is required.");
  }

  logger.info(`getGammaExposure called for ${symbol}`, {
    spotPrice,
    expirationFilter,
    riskFreeRate,
  });

  const gexData = await fetchGammaExposure(
    symbol.toUpperCase(),
    spotPrice,
    expirationFilter,
    riskFreeRate
  );

  if (!gexData) {
    return {
      status: "error",
      message: `Unable to compute GEX for ${symbol}.Data unavailable.`,
    };
  }

  return {
    status: "ok",
    data: gexData,
  };
});

const defaultTopGammaExposureSymbols = [
  "SPY", "QQQ", "IWM", "TSLA", "NVDA", "AAPL", "MSFT", "AMZN",
  "META", "GOOGL", "AMD", "NFLX", "COIN", "SMCI",
];

/**
 * Resolves normalized symbols for general or portfolio-only GEX requests.
 *
 * @param {unknown} additionalSymbols Symbols supplied by the caller.
 * @param {boolean} includeDefaults Whether to include market defaults.
 * @return {string[]} Up to 100 unique, normalized symbols.
 */
export function resolveGammaExposureSymbols(
  additionalSymbols: unknown,
  includeDefaults = true
): string[] {
  const uniqueSymbols = new Set(
    includeDefaults ? defaultTopGammaExposureSymbols : []
  );
  if (Array.isArray(additionalSymbols)) {
    additionalSymbols
      .map((symbol) => typeof symbol === "string" ?
        symbol.trim().toUpperCase() : "")
      .filter((symbol) => symbol.length > 0)
      .forEach((symbol) => uniqueSymbols.add(symbol));
  }
  return Array.from(uniqueSymbols).slice(0, 100);
}

/**
 * Callable Firebase Function to fetch Gamma Exposure data for a collection
 * of top symbols.
 */
export const getTopGammaExposure = onCall({
  secrets: ["TWELVE_DATA_API_KEY"],
  memory: "512MiB",
  timeoutSeconds: 300,
}, async (req) => {
  if (!req.auth) {
    throw new HttpsError("unauthenticated", "Authentication required.");
  }

  // General dashboards include market defaults. Portfolio callers can opt out
  // so the response contains only symbols supplied from current holdings.
  const symbols = resolveGammaExposureSymbols(
    req.data?.symbols,
    req.data?.includeDefaults !== false
  );

  logger.info(`getTopGammaExposure called with ${symbols.length} symbols`);

  const results: GammaExposureData[] = [];
  const CONCURRENT_LIMIT = 5;
  const delay = (ms: number) =>
    new Promise((resolve) => setTimeout(resolve, ms));

  for (let i = 0; i < symbols.length; i += CONCURRENT_LIMIT) {
    if (i > 0) {
      await delay(200);
    }
    const chunk = symbols.slice(i, i + CONCURRENT_LIMIT);
    await Promise.all(chunk.map(async (symbol) => {
      try {
        // Since getTopGammaExposure handles up to 100 symbols bulk-retrieval,
        // we specify onlyUseCache=true to prevent heavy, blocking live queries
        // that cause client DEADLINE_EXCEEDED timeouts.
        const gexData = (await fetchGammaExposure(
          symbol,
          undefined,
          "all",
          undefined,
          true
        )) ?? (await getCachedGEX(symbol, true));
        if (gexData) {
          // Strip out huge gexByStrike to save network size transfer
          const summary = { ...gexData };
          delete (summary as any).gexByStrike;
          results.push(summary);
        }
      } catch (e) {
        logger.warn(`Error fetching GEX for symbol ${symbol}`, e);
      }
    }));
  }

  // Sort by absolute Net GEX descending
  const sorted = [...results].sort(
    (a, b) => Math.abs(b.totalNetGEX) - Math.abs(a.totalNetGEX)
  );

  return {
    status: "ok",
    data: sorted,
  };
});

const SYMBOL_RE = /^[A-Z][A-Z0-9.-]{0,9}$/;
const CONTRIBUTE_FRESH_MS = 30 * 60 * 1000;
const MAX_CONTRIBUTED_STRIKES = 500;

/**
 * Accepts sanitized strike-level GEX numbers computed on-device from a user's
 * brokerage chain, recomputes all aggregates server-side, and refreshes the
 * shared `gamma_exposure` cache when stale or missing. Zero user/account
 * identifiers are accepted or stored.
 */
export const contributeGammaExposureCache = onCall({
  invoker: "public",
}, async (req) => {
  if (!req.auth) {
    throw new HttpsError("unauthenticated", "Authentication required.");
  }

  const rawSymbol = req.data?.symbol;
  const spotPrice = req.data?.spotPrice;
  const rawStrikes = req.data?.gexByStrike;

  if (typeof rawSymbol !== "string") {
    throw new HttpsError("invalid-argument", "symbol is required.");
  }
  const symbol = rawSymbol.trim().toUpperCase();
  if (!SYMBOL_RE.test(symbol)) {
    throw new HttpsError("invalid-argument", "Invalid symbol format.");
  }
  if (
    typeof spotPrice !== "number" ||
    !Number.isFinite(spotPrice) ||
    spotPrice <= 0 ||
    spotPrice >= 1e7
  ) {
    throw new HttpsError("invalid-argument", "Invalid spotPrice.");
  }
  if (
    !Array.isArray(rawStrikes) ||
    rawStrikes.length === 0 ||
    rawStrikes.length > MAX_CONTRIBUTED_STRIKES
  ) {
    throw new HttpsError("invalid-argument", "Invalid gexByStrike array.");
  }

  const existing = await getCachedGEX(symbol, false, CONTRIBUTE_FRESH_MS);
  if (existing) {
    return { status: "skipped", reason: "fresh_cache" };
  }

  const scale = 100 * spotPrice * spotPrice * 0.01;
  const gexByStrike: GexStrikeLevel[] = [];
  let totalCallGEX = 0;
  let totalPutGEX = 0;
  let callWall: number | null = null;
  let maxCallGEX = 0;
  let putWall: number | null = null;
  let maxPutMag = 0;
  let maxGammaStrike: number | null = null;
  let maxAbsNet = 0;

  for (const row of rawStrikes) {
    const strike = row?.strike;
    const callGamma = row?.callGamma;
    const putGamma = row?.putGamma;
    const callOI = row?.callOI;
    const putOI = row?.putOI;

    const validNums = [strike, callGamma, putGamma, callOI, putOI].every(
      (n) => typeof n === "number" && Number.isFinite(n)
    );
    if (
      !validNums ||
      strike <= 0 ||
      callGamma < 0 ||
      putGamma < 0 ||
      callOI < 0 ||
      putOI < 0
    ) {
      throw new HttpsError("invalid-argument", "Invalid strike metrics.");
    }

    const callGEX = callGamma * callOI * scale;
    const putGEX = -(putGamma * putOI * scale);
    const netGEX = callGEX + putGEX;

    totalCallGEX += callGEX;
    totalPutGEX += putGEX;
    if (callGEX > maxCallGEX) {
      maxCallGEX = callGEX;
      callWall = strike;
    }
    if (Math.abs(putGEX) > maxPutMag) {
      maxPutMag = Math.abs(putGEX);
      putWall = strike;
    }
    if (Math.abs(netGEX) > maxAbsNet) {
      maxAbsNet = Math.abs(netGEX);
      maxGammaStrike = strike;
    }

    gexByStrike.push({
      strike,
      callGamma,
      putGamma,
      callOI,
      putOI,
      callGEX,
      putGEX,
      netGEX,
    });
  }

  gexByStrike.sort((a, b) => a.strike - b.strike);
  const totalNetGEX = totalCallGEX + totalPutGEX;
  const grossGEX = Math.abs(totalCallGEX) + Math.abs(totalPutGEX);
  if (grossGEX <= 0) {
    throw new HttpsError("invalid-argument", "Empty GEX contribution.");
  }

  const gexRatio = Math.max(
    0,
    Math.min(1, Math.abs(totalCallGEX) / grossGEX)
  );
  const dealerPositioning =
    totalNetGEX > grossGEX * 0.05 ?
      "long_gamma" :
      totalNetGEX < -grossGEX * 0.05 ?
        "short_gamma" :
        "neutral";
  const signalStrength = Math.max(
    0,
    Math.min(100, Math.round((Math.abs(totalNetGEX) / grossGEX) * 100))
  );

  // Find cumulative net-GEX zero-crossing flip strike.
  let gammaFlip: number | null = null;
  let cum = 0;
  let prevCum: number | null = null;
  let prevStrike: number | null = null;
  for (const level of gexByStrike) {
    cum += level.netGEX;
    if (prevCum !== null && prevStrike !== null) {
      if ((prevCum < 0 && cum >= 0) || (prevCum > 0 && cum <= 0)) {
        const span = Math.abs(cum - prevCum);
        gammaFlip =
          span > 0 ?
            prevStrike + (Math.abs(prevCum) / span) *
              (level.strike - prevStrike) :
            level.strike;
        break;
      }
    }
    prevCum = cum;
    prevStrike = level.strike;
  }

  const payload: GammaExposureData = {
    symbol,
    spotPrice,
    totalCallGEX,
    totalPutGEX,
    totalNetGEX,
    gammaFlip,
    maxGammaStrike,
    gexByStrike,
    dealerPositioning,
    signalStrength,
    updatedAt: Date.now(),
    expirationFilter: "brokerage_local",
    callWall,
    putWall,
    gexRatio,
    riskFreeRate: 0.05,
  };

  await saveGEXCache(payload, symbol);
  logger.info(`Contributed GEX cache for ${symbol}`, {
    strikes: gexByStrike.length,
  });
  return { status: "ok", symbol };
});
