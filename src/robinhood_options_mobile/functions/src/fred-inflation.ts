import * as logger from "firebase-functions/logger";
import { getFirestore } from "firebase-admin/firestore";
import { generateDeterministicMacroCatalysts } from "./agentic-trading";

export const OFFICIAL_INFLATION_TTL_MS = 30 * 24 * 60 * 60 * 1000;
const FRED_CACHE_COLLECTION = "macroAssessment";
const FRED_CACHE_DOC = "officialInflation";
const REQUEST_TIMEOUT_MS = 8000;

export const FRED_SERIES_IDS = {
  cpi: "CPIAUCSL",
  coreCpi: "CPILFESL",
  corePce: "PCEPILFE",
  fedFunds: "FEDFUNDS",
  tipsBreakeven10Y: "T10YIE",
} as const;

export interface FredObservation {
  date: string;
  value: number;
}

export interface SeriesYoYResult {
  seriesId: string;
  yoyPercent: number;
  momPercent: number | null;
  yoyDelta: number | null;
  latestValue: number;
  priorYearValue: number;
  releaseDate: string;
}

export interface SeriesLatestResult {
  seriesId: string;
  value: number;
  releaseDate: string;
}

export interface OfficialInflationData {
  cpiYoY: number | null;
  cpiMoM?: number | null;
  cpiYoYDelta?: number | null;
  coreCpiYoY: number | null;
  coreCpiMoM?: number | null;
  coreCpiYoYDelta?: number | null;
  corePceYoY: number | null;
  corePceMoM?: number | null;
  corePceYoYDelta?: number | null;
  fedFundsRate?: number | null;
  fedFundsReleaseDate?: string | null;
  realPolicyRate?: number | null;
  tipsBreakeven10Y?: number | null;
  tipsBreakevenReleaseDate?: string | null;
  cpiReleaseDate: string | null;
  coreCpiReleaseDate: string | null;
  corePceReleaseDate: string | null;
  latestReleaseDate: string | null;
  source: string;
  fetchedAt: number;
  expiresAt: number;
  isFallback: boolean;
}

export interface OfficialInflationDeps {
  fetchFn?: typeof fetch;
  apiKey?: string;
  nowMs?: () => number;
  db?: FirebaseFirestore.Firestore;
}

/**
 * Parses FRED JSON observations into sorted, finite numeric observations.
 * @param {unknown} payload Raw JSON response from FRED API.
 * @return {FredObservation[]} Descending-sorted observations.
 */
export function parseFredJsonObservations(
  payload: unknown
): FredObservation[] {
  if (!payload || typeof payload !== "object") {
    return [];
  }
  const rawList = (payload as { observations?: unknown }).observations;
  if (!Array.isArray(rawList)) {
    return [];
  }
  const parsed: FredObservation[] = [];
  for (const item of rawList) {
    if (!item || typeof item !== "object") continue;
    const rec = item as { date?: unknown; value?: unknown };
    if (typeof rec.date !== "string" || !/^\d{4}-\d{2}-\d{2}$/.test(rec.date)) {
      continue;
    }
    const num = Number(rec.value);
    if (!Number.isFinite(num) || num <= 0) {
      continue;
    }
    parsed.push({ date: rec.date, value: num });
  }
  parsed.sort((a, b) => b.date.localeCompare(a.date));
  return parsed;
}

/**
 * Parses FRED CSV output (fredgraph.csv) into descending observations.
 * @param {string} csvText Raw CSV text.
 * @return {FredObservation[]} Descending-sorted observations.
 */
export function parseFredCsvObservations(csvText: string): FredObservation[] {
  if (!csvText || typeof csvText !== "string") {
    return [];
  }
  const lines = csvText.trim().split(/\r?\n/);
  const parsed: FredObservation[] = [];
  for (let i = 1; i < lines.length; i++) {
    const line = lines[i].trim();
    if (!line) continue;
    const parts = line.split(",");
    if (parts.length < 2) continue;
    const date = parts[0].trim();
    const num = Number(parts[1].trim());
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) continue;
    if (!Number.isFinite(num) || num <= 0) continue;
    parsed.push({ date, value: num });
  }
  parsed.sort((a, b) => b.date.localeCompare(a.date));
  return parsed;
}

/**
 * Rounds a number to 2 decimal places if finite, else returns null.
 * @param {number} val Input number.
 * @return {number | null} Rounded value or null.
 */
function round2(val: number): number | null {
  return Number.isFinite(val) ? Math.round(val * 100) / 100 : null;
}

/**
 * Computes YoY %, MoM %, and prior-month YoY delta from descending monthly obs.
 * @param {string} seriesId FRED series identifier.
 * @param {FredObservation[]} observations Descending-sorted observations.
 * @return {SeriesYoYResult | null} Computed YoY result or null if insufficient.
 */
export function computeYoYFromObservations(
  seriesId: string,
  observations: FredObservation[]
): SeriesYoYResult | null {
  if (observations.length < 13) {
    return null;
  }
  const latest = observations[0];
  const [yearStr, monthStr] = latest.date.split("-");
  const targetPrefix = `${Number(yearStr) - 1}-${monthStr}`;
  const matchedPrior = observations.find((obs) =>
    obs.date.startsWith(targetPrefix)
  );
  const prior = matchedPrior ?? observations[12];
  if (!prior || !Number.isFinite(prior.value) || prior.value <= 0) {
    return null;
  }
  const rawYoY = ((latest.value - prior.value) / prior.value) * 100;
  const yoyPercent = round2(rawYoY);
  if (yoyPercent === null) {
    return null;
  }

  let momPercent: number | null = null;
  let yoyDelta: number | null = null;
  if (observations.length >= 2 && observations[1].value > 0) {
    const prevObs = observations[1];
    momPercent = round2(
      ((latest.value - prevObs.value) / prevObs.value) * 100
    );
    if (observations.length >= 14) {
      const [pYear, pMonth] = prevObs.date.split("-");
      const pTargetPrefix = `${Number(pYear) - 1}-${pMonth}`;
      const prevPrior =
        observations.find((o) => o.date.startsWith(pTargetPrefix)) ??
        observations[13];
      if (prevPrior && prevPrior.value > 0) {
        const prevYoY =
          ((prevObs.value - prevPrior.value) / prevPrior.value) * 100;
        yoyDelta = round2(yoyPercent - prevYoY);
      }
    }
  }

  return {
    seriesId,
    yoyPercent,
    momPercent,
    yoyDelta,
    latestValue: latest.value,
    priorYearValue: prior.value,
    releaseDate: latest.date,
  };
}

/**
 * Fetches raw descending observations for a FRED series.
 * @param {string} seriesId FRED series identifier.
 * @param {OfficialInflationDeps} deps Optional injected dependencies.
 * @return {Promise<FredObservation[]>} Descending observations.
 */
async function fetchFredObservations(
  seriesId: string,
  deps: OfficialInflationDeps = {}
): Promise<FredObservation[]> {
  const fetchImpl = deps.fetchFn ?? fetch;
  const apiKey = (deps.apiKey ?? process.env.FRED_API_KEY ?? "").trim();

  if (apiKey.length > 0) {
    const url =
      "https://api.stlouisfed.org/fred/series/observations" +
      `?series_id=${encodeURIComponent(seriesId)}` +
      `&api_key=${encodeURIComponent(apiKey)}` +
      "&file_type=json&sort_order=desc&limit=24";
    const resp = await fetchImpl(url, {
      signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
    });
    if (!resp.ok) {
      throw new Error(`FRED API HTTP ${resp.status} for ${seriesId}`);
    }
    const json = await resp.json();
    return parseFredJsonObservations(json);
  }

  const csvUrl =
    "https://fred.stlouisfed.org/graph/fredgraph.csv" +
    `?id=${encodeURIComponent(seriesId)}`;
  const resp = await fetchImpl(csvUrl, {
    signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
  });
  if (!resp.ok) {
    throw new Error(`FRED CSV HTTP ${resp.status} for ${seriesId}`);
  }
  const text = await resp.text();
  return parseFredCsvObservations(text);
}

/**
 * Fetches a single FRED series and computes YoY + MoM statistics.
 * @param {string} seriesId FRED series identifier.
 * @param {OfficialInflationDeps} deps Optional injected dependencies.
 * @return {Promise<SeriesYoYResult | null>} Parsed YoY result or null.
 */
export async function fetchFredSeriesYoY(
  seriesId: string,
  deps: OfficialInflationDeps = {}
): Promise<SeriesYoYResult | null> {
  const obs = await fetchFredObservations(seriesId, deps);
  return computeYoYFromObservations(seriesId, obs);
}

/**
 * Fetches the latest observation value for a rate series (e.g. FEDFUNDS).
 * @param {string} seriesId FRED series identifier.
 * @param {OfficialInflationDeps} deps Optional injected dependencies.
 * @return {Promise<SeriesLatestResult | null>} Latest observation or null.
 */
export async function fetchFredLatestValue(
  seriesId: string,
  deps: OfficialInflationDeps = {}
): Promise<SeriesLatestResult | null> {
  const obs = await fetchFredObservations(seriesId, deps);
  if (obs.length === 0) return null;
  const val = round2(obs[0].value);
  if (val === null) return null;
  return {
    seriesId,
    value: val,
    releaseDate: obs[0].date,
  };
}

/**
 * Returns true if a scheduled CPI or PCE release occurred after fetchedAtMs.
 * @param {number} fetchedAtMs Timestamp when cache was last fetched.
 * @param {number} nowMs Current timestamp in milliseconds.
 * @return {boolean} True if cache should be invalidated for a new release.
 */
export function hasInflationReleaseSince(
  fetchedAtMs: number,
  nowMs: number
): boolean {
  if (nowMs <= fetchedAtMs) return false;
  const events = generateDeterministicMacroCatalysts(nowMs);
  return events.some(
    (e) =>
      (e.type === "CPI" || e.type === "PCE") &&
      e.scheduledAtMs > fetchedAtMs &&
      e.scheduledAtMs <= nowMs
  );
}

/**
 * Picks the most recent YYYY-MM-DD release date among non-null dates.
 * @param {Array<string | null>} dates Candidate release dates.
 * @return {string | null} Latest date string or null.
 */
function pickLatestDate(dates: Array<string | null>): string | null {
  const valid = dates.filter((d): d is string => Boolean(d));
  if (valid.length === 0) return null;
  valid.sort((a, b) => b.localeCompare(a));
  return valid[0];
}

/**
 * Reads cached official inflation from `macroAssessment/officialInflation`
 * or refreshes from FRED when missing, past 30-day TTL, or after a release.
 * @param {boolean} forceRefresh Bypass TTL cache and fetch fresh FRED data.
 * @param {OfficialInflationDeps} deps Optional dependencies for testing.
 * @return {Promise<OfficialInflationData | null>} Official inflation or null.
 */
export async function getOfficialInflationData(
  forceRefresh = false,
  deps: OfficialInflationDeps = {}
): Promise<OfficialInflationData | null> {
  const db = deps.db ?? getFirestore();
  const now = (deps.nowMs ?? Date.now)();
  const docRef = db.collection(FRED_CACHE_COLLECTION).doc(FRED_CACHE_DOC);

  let cachedData: OfficialInflationData | null = null;
  try {
    const snap = await docRef.get();
    if (snap.exists) {
      const raw = snap.data() as Partial<OfficialInflationData> | undefined;
      if (raw && typeof raw.fetchedAt === "number") {
        cachedData = {
          cpiYoY: typeof raw.cpiYoY === "number" ? raw.cpiYoY : null,
          cpiMoM: typeof raw.cpiMoM === "number" ? raw.cpiMoM : null,
          cpiYoYDelta:
            typeof raw.cpiYoYDelta === "number" ? raw.cpiYoYDelta : null,
          coreCpiYoY:
            typeof raw.coreCpiYoY === "number" ? raw.coreCpiYoY : null,
          coreCpiMoM:
            typeof raw.coreCpiMoM === "number" ? raw.coreCpiMoM : null,
          coreCpiYoYDelta:
            typeof raw.coreCpiYoYDelta === "number" ?
              raw.coreCpiYoYDelta :
              null,
          corePceYoY:
            typeof raw.corePceYoY === "number" ? raw.corePceYoY : null,
          corePceMoM:
            typeof raw.corePceMoM === "number" ? raw.corePceMoM : null,
          corePceYoYDelta:
            typeof raw.corePceYoYDelta === "number" ?
              raw.corePceYoYDelta :
              null,
          fedFundsRate:
            typeof raw.fedFundsRate === "number" ? raw.fedFundsRate : null,
          fedFundsReleaseDate: raw.fedFundsReleaseDate ?? null,
          realPolicyRate:
            typeof raw.realPolicyRate === "number" ? raw.realPolicyRate : null,
          cpiReleaseDate: raw.cpiReleaseDate ?? null,
          coreCpiReleaseDate: raw.coreCpiReleaseDate ?? null,
          corePceReleaseDate: raw.corePceReleaseDate ?? null,
          latestReleaseDate: raw.latestReleaseDate ?? null,
          source: raw.source ?? "FRED (BLS / BEA)",
          fetchedAt: raw.fetchedAt,
          expiresAt:
            typeof raw.expiresAt === "number" ?
              raw.expiresAt :
              raw.fetchedAt + OFFICIAL_INFLATION_TTL_MS,
          isFallback: Boolean(raw.isFallback),
        };
      }
    }
  } catch (cacheReadErr) {
    logger.warn("Failed reading cached official inflation", cacheReadErr);
  }

  const releaseOccurred = cachedData ?
    hasInflationReleaseSince(cachedData.fetchedAt, now) :
    false;

  if (
    !forceRefresh &&
    !releaseOccurred &&
    cachedData &&
    now < cachedData.expiresAt &&
    (cachedData.cpiYoY !== null ||
      cachedData.coreCpiYoY !== null ||
      cachedData.corePceYoY !== null)
  ) {
    return cachedData;
  }

  try {
    const [cpiRes, coreCpiRes, corePceRes, fedFundsRes, breakevenRes] =
      await Promise.allSettled([
        fetchFredSeriesYoY(FRED_SERIES_IDS.cpi, deps),
        fetchFredSeriesYoY(FRED_SERIES_IDS.coreCpi, deps),
        fetchFredSeriesYoY(FRED_SERIES_IDS.corePce, deps),
        fetchFredLatestValue(FRED_SERIES_IDS.fedFunds, deps),
        fetchFredLatestValue(FRED_SERIES_IDS.tipsBreakeven10Y, deps),
      ]);

    const cpi = cpiRes.status === "fulfilled" ? cpiRes.value : null;
    const coreCpi =
      coreCpiRes.status === "fulfilled" ? coreCpiRes.value : null;
    const corePce =
      corePceRes.status === "fulfilled" ? corePceRes.value : null;
    const fedFunds =
      fedFundsRes.status === "fulfilled" ? fedFundsRes.value : null;
    const breakeven =
      breakevenRes.status === "fulfilled" ? breakevenRes.value : null;

    if (!cpi && !coreCpi && !corePce) {
      throw new Error("All FRED inflation series failed or returned empty");
    }

    const corePceYoY = corePce?.yoyPercent ?? cachedData?.corePceYoY ?? null;
    const fedFundsRate = fedFunds?.value ?? cachedData?.fedFundsRate ?? null;
    const realPolicyRate =
      fedFundsRate !== null && corePceYoY !== null ?
        round2(fedFundsRate - corePceYoY) :
        null;
    const tipsBreakeven10Y =
      breakeven?.value ?? cachedData?.tipsBreakeven10Y ?? null;

    const fresh: OfficialInflationData = {
      cpiYoY: cpi?.yoyPercent ?? cachedData?.cpiYoY ?? null,
      cpiMoM: cpi?.momPercent ?? cachedData?.cpiMoM ?? null,
      cpiYoYDelta: cpi?.yoyDelta ?? cachedData?.cpiYoYDelta ?? null,
      coreCpiYoY: coreCpi?.yoyPercent ?? cachedData?.coreCpiYoY ?? null,
      coreCpiMoM: coreCpi?.momPercent ?? cachedData?.coreCpiMoM ?? null,
      coreCpiYoYDelta:
        coreCpi?.yoyDelta ?? cachedData?.coreCpiYoYDelta ?? null,
      corePceYoY,
      corePceMoM: corePce?.momPercent ?? cachedData?.corePceMoM ?? null,
      corePceYoYDelta:
        corePce?.yoyDelta ?? cachedData?.corePceYoYDelta ?? null,
      fedFundsRate,
      fedFundsReleaseDate:
        fedFunds?.releaseDate ?? cachedData?.fedFundsReleaseDate ?? null,
      realPolicyRate,
      tipsBreakeven10Y,
      tipsBreakevenReleaseDate:
        breakeven?.releaseDate ??
        cachedData?.tipsBreakevenReleaseDate ??
        null,
      cpiReleaseDate: cpi?.releaseDate ?? cachedData?.cpiReleaseDate ?? null,
      coreCpiReleaseDate:
        coreCpi?.releaseDate ?? cachedData?.coreCpiReleaseDate ?? null,
      corePceReleaseDate:
        corePce?.releaseDate ?? cachedData?.corePceReleaseDate ?? null,
      latestReleaseDate: pickLatestDate([
        cpi?.releaseDate ?? cachedData?.cpiReleaseDate ?? null,
        coreCpi?.releaseDate ?? cachedData?.coreCpiReleaseDate ?? null,
        corePce?.releaseDate ?? cachedData?.corePceReleaseDate ?? null,
      ]),
      source: "FRED (BLS / BEA)",
      fetchedAt: now,
      expiresAt: now + OFFICIAL_INFLATION_TTL_MS,
      isFallback: false,
    };

    await docRef.set(fresh).catch((writeErr) => {
      logger.warn("Failed caching official inflation to Firestore", writeErr);
    });
    return fresh;
  } catch (err) {
    const rawMsg = err instanceof Error ? err.message : String(err);
    const safeMsg = rawMsg.replace(/api_key=[^&\s]+/gi, "api_key=REDACTED");
    logger.warn("FRED official inflation fetch failed; using fallback", {
      error: safeMsg,
    });
    if (cachedData) {
      return {
        ...cachedData,
        isFallback: true,
      };
    }
    return null;
  }
}
