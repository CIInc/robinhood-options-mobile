export type SectorAlignment = "leading" | "neutral" | "lagging";

export interface SectorVelocityItem {
  etf: string;
  sectorName: string;
  return5d: number;
  return20d: number;
  relative5dVsSpy: number;
  relative20dVsSpy: number;
  velocityScore: number;
  alignment: SectorAlignment;
}

export interface SectorBreadthSnapshot {
  sectors: SectorVelocityItem[];
  spyReturn5d: number;
  spyReturn20d: number;
  breadthPositive20dRatio: number;
  breadthOutperformingSpyRatio: number;
  computedAtMs: number;
  source: string;
}

export interface SectorGateEvaluation {
  isBlocked: boolean;
  alignment: SectorAlignment;
  sectorEtf: string | null;
  sectorName: string | null;
  velocityScore: number | null;
  rejectionReason: string | null;
}

export const SPDR_SECTOR_ETFS: Record<string, string> = {
  XLK: "Technology",
  XLF: "Financials",
  XLE: "Energy",
  XLV: "Health Care",
  XLY: "Consumer Discretionary",
  XLP: "Consumer Staples",
  XLI: "Industrials",
  XLU: "Utilities",
  XLB: "Materials",
  XLRE: "Real Estate",
  XLC: "Communication Services",
};

const SYMBOL_TO_ETF: Record<string, string> = {
  AAPL: "XLK",
  MSFT: "XLK",
  NVDA: "XLK",
  AVGO: "XLK",
  AMD: "XLK",
  ADBE: "XLK",
  CRM: "XLK",
  ORCL: "XLK",
  INTC: "XLK",
  QCOM: "XLK",
  JPM: "XLF",
  BAC: "XLF",
  WFC: "XLF",
  GS: "XLF",
  MS: "XLF",
  BLK: "XLF",
  V: "XLF",
  MA: "XLF",
  XOM: "XLE",
  CVX: "XLE",
  COP: "XLE",
  SLB: "XLE",
  UNH: "XLV",
  LLY: "XLV",
  JNJ: "XLV",
  ABBV: "XLV",
  MRK: "XLV",
  PFE: "XLV",
  AMZN: "XLY",
  TSLA: "XLY",
  HD: "XLY",
  MCD: "XLY",
  NKE: "XLY",
  LOW: "XLY",
  PG: "XLP",
  KO: "XLP",
  PEP: "XLP",
  WMT: "XLP",
  COST: "XLP",
  CAT: "XLI",
  BA: "XLI",
  HON: "XLI",
  UPS: "XLI",
  GE: "XLI",
  RTX: "XLI",
  NEE: "XLU",
  DUK: "XLU",
  SO: "XLU",
  LIN: "XLB",
  APD: "XLB",
  SHW: "XLB",
  PLD: "XLRE",
  AMT: "XLRE",
  EQIX: "XLRE",
  GOOGL: "XLC",
  GOOG: "XLC",
  META: "XLC",
  NFLX: "XLC",
  DIS: "XLC",
  TMUS: "XLC",
};

/**
 * Computes N-bar return in O(1) auxiliary space without slicing closes.
 * @param {number[]} closes Daily close series.
 * @param {number} lookbackBars Lookback window in bars.
 * @return {number} Simple return over lookbackBars.
 */
export function computePeriodReturn(
  closes: number[],
  lookbackBars: number
): number {
  if (
    !Array.isArray(closes) ||
    closes.length <= lookbackBars ||
    lookbackBars <= 0
  ) {
    return 0;
  }
  const last = closes[closes.length - 1];
  const prev = closes[closes.length - 1 - lookbackBars];
  if (!Number.isFinite(last) || !Number.isFinite(prev) || prev <= 0) {
    return 0;
  }
  return (last - prev) / prev;
}

/**
 * Resolves a symbol or sector hint to one of the 11 SPDR sector ETFs.
 * @param {string} symbol Ticker symbol.
 * @param {string} sectorHint Optional sector string.
 * @return {string | null} SPDR ETF symbol or null.
 */
export function resolveSectorEtf(
  symbol: string,
  sectorHint?: string | null
): string | null {
  const upperSym = String(symbol || "").trim().toUpperCase();
  if (SPDR_SECTOR_ETFS[upperSym]) return upperSym;
  if (SYMBOL_TO_ETF[upperSym]) return SYMBOL_TO_ETF[upperSym];

  const hint = String(sectorHint || "").trim().toLowerCase();
  if (!hint) return null;
  if (
    hint.includes("tech") ||
    hint.includes("software") ||
    hint.includes("semi")
  ) {
    return "XLK";
  }
  if (
    hint.includes("financ") ||
    hint.includes("bank") ||
    hint.includes("insur")
  ) {
    return "XLF";
  }
  if (
    hint.includes("energy") ||
    hint.includes("oil") ||
    hint.includes("gas")
  ) {
    return "XLE";
  }
  if (
    hint.includes("health") ||
    hint.includes("biotech") ||
    hint.includes("pharma")
  ) {
    return "XLV";
  }
  if (
    hint.includes("discretion") ||
    hint.includes("retail") ||
    hint.includes("auto")
  ) {
    return "XLY";
  }
  if (
    hint.includes("staple") ||
    hint.includes("beverage") ||
    hint.includes("food")
  ) {
    return "XLP";
  }
  if (
    hint.includes("industr") ||
    hint.includes("aero") ||
    hint.includes("defense")
  ) {
    return "XLI";
  }
  if (hint.includes("utilit")) return "XLU";
  if (
    hint.includes("material") ||
    hint.includes("chem") ||
    hint.includes("metal")
  ) {
    return "XLB";
  }
  if (hint.includes("real estate") || hint.includes("reit")) return "XLRE";
  if (
    hint.includes("communicat") ||
    hint.includes("media") ||
    hint.includes("telecom")
  ) {
    return "XLC";
  }
  return null;
}

/**
 * Computes a 11-sector SPDR relative velocity & breadth snapshot vs. SPY.
 * @param {number[]} spyCloses Daily close series for SPY.
 * @param {Record<string, number[]>} sectorCloses Close series per SPDR ETF.
 * @param {number} nowMs Current UTC timestamp in ms.
 * @return {SectorBreadthSnapshot} Computed sector breadth snapshot.
 */
export function computeSectorBreadthSnapshot(
  spyCloses: number[],
  sectorCloses: Record<string, number[]>,
  nowMs: number = Date.now()
): SectorBreadthSnapshot {
  const spyReturn5d = computePeriodReturn(spyCloses, 5);
  const spyReturn20d = computePeriodReturn(spyCloses, 20);
  const rawItems: SectorVelocityItem[] = [];

  for (const [etf, sectorName] of Object.entries(SPDR_SECTOR_ETFS)) {
    const closes = sectorCloses[etf];
    if (!Array.isArray(closes) || closes.length < 6) continue;
    const return5d = computePeriodReturn(closes, 5);
    const return20d = computePeriodReturn(closes, 20);
    const relative5dVsSpy = return5d - spyReturn5d;
    const relative20dVsSpy = return20d - spyReturn20d;
    const velocityScore = 0.6 * relative5dVsSpy + 0.4 * relative20dVsSpy;
    rawItems.push({
      etf,
      sectorName,
      return5d,
      return20d,
      relative5dVsSpy,
      relative20dVsSpy,
      velocityScore,
      alignment: "neutral",
    });
  }

  if (rawItems.length === 0) {
    return {
      sectors: [],
      spyReturn5d,
      spyReturn20d,
      breadthPositive20dRatio: 0,
      breadthOutperformingSpyRatio: 0,
      computedAtMs: nowMs,
      source: "SPDR 11-Sector Relative Velocity",
    };
  }

  rawItems.sort((a, b) => b.velocityScore - a.velocityScore);
  const count = rawItems.length;
  const topQuartileCount = count >= 4 ? Math.ceil(count / 4) : 1;
  const bottomQuartileStart = count >= 4 ? count - Math.ceil(count / 4) : count;

  let positive20d = 0;
  let outperformingSpy = 0;
  const classified: SectorVelocityItem[] = [];

  for (let i = 0; i < count; i++) {
    const item = rawItems[i];
    if (item.return20d > 0) positive20d++;
    if (item.velocityScore > 0) outperformingSpy++;

    let alignment: SectorAlignment = "neutral";
    if (item.velocityScore <= -0.02 || i >= bottomQuartileStart) {
      alignment = "lagging";
    } else if (i < topQuartileCount && item.velocityScore > 0) {
      alignment = "leading";
    }
    classified.push({ ...item, alignment });
  }

  return {
    sectors: classified,
    spyReturn5d,
    spyReturn20d,
    breadthPositive20dRatio: positive20d / count,
    breadthOutperformingSpyRatio: outperformingSpy / count,
    computedAtMs: nowMs,
    source: "SPDR 11-Sector Relative Velocity",
  };
}

/**
 * Evaluates a symbol against a SectorBreadthSnapshot pre-entry BUY gate.
 * @param {object} params Gate parameters.
 * @return {SectorGateEvaluation} Gate evaluation result.
 */
export function evaluateSectorVelocityGate(params: {
  enabled: boolean;
  symbol: string;
  sectorHint?: string | null;
  snapshot?: SectorBreadthSnapshot | null;
}): SectorGateEvaluation {
  const sectorEtf = resolveSectorEtf(params.symbol, params.sectorHint);
  if (
    !sectorEtf ||
    !params.snapshot ||
    !Array.isArray(params.snapshot.sectors) ||
    params.snapshot.sectors.length === 0
  ) {
    return {
      isBlocked: false,
      alignment: "neutral",
      sectorEtf,
      sectorName: sectorEtf ? SPDR_SECTOR_ETFS[sectorEtf] : null,
      velocityScore: null,
      rejectionReason: null,
    };
  }

  const item = params.snapshot.sectors.find((s) => s.etf === sectorEtf);
  if (!item) {
    return {
      isBlocked: false,
      alignment: "neutral",
      sectorEtf,
      sectorName: SPDR_SECTOR_ETFS[sectorEtf] || null,
      velocityScore: null,
      rejectionReason: null,
    };
  }

  const isBlocked = params.enabled && item.alignment === "lagging";
  const pct = (item.velocityScore * 100).toFixed(1);
  return {
    isBlocked,
    alignment: item.alignment,
    sectorEtf: item.etf,
    sectorName: item.sectorName,
    velocityScore: item.velocityScore,
    rejectionReason: isBlocked ?
      `Sector Breadth Gate: ${item.sectorName} (${item.etf}) ` +
      `lagging SPY (${pct}% velocity)` :
      null,
  };
}
