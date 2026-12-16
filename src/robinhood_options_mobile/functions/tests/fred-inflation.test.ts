import { describe, expect, test, jest } from "@jest/globals";

jest.mock("firebase-admin/firestore", () => ({
  getFirestore: jest.fn(() => ({
    collection: jest.fn(),
  })),
}));

jest.mock("firebase-admin/messaging", () => ({
  getMessaging: jest.fn(() => ({
    sendEachForMulticast: jest.fn(),
  })),
}));

import {
  computeYoYFromObservations,
  fetchFredLatestValue,
  fetchFredSeriesYoY,
  getOfficialInflationData,
  hasInflationReleaseSince,
  OFFICIAL_INFLATION_TTL_MS,
  parseFredCsvObservations,
  parseFredJsonObservations,
} from "../src/fred-inflation";

describe("FRED Official Inflation Ingestion", () => {
  const sampleMonthlyObs = [
    { date: "2026-11-01", value: 321.5 },
    { date: "2026-10-01", value: 320.8 },
    { date: "2026-09-01", value: 320.0 },
    { date: "2026-08-01", value: 319.2 },
    { date: "2026-07-01", value: 318.5 },
    { date: "2026-06-01", value: 317.8 },
    { date: "2026-05-01", value: 317.0 },
    { date: "2026-04-01", value: 316.4 },
    { date: "2026-03-01", value: 315.8 },
    { date: "2026-02-01", value: 315.1 },
    { date: "2026-01-01", value: 314.5 },
    { date: "2025-12-01", value: 313.9 },
    { date: "2025-11-01", value: 312.1359 },
    { date: "2025-10-01", value: 311.0 },
  ];

  test("parseFredJsonObservations filters invalid rows and sorts desc", () => {
    const parsed = parseFredJsonObservations({
      observations: [
        { date: "2025-11-01", value: "312.0" },
        { date: "2026-11-01", value: "." },
        { date: "2026-10-01", value: "320.5" },
        { date: "bad-date", value: "300" },
      ],
    });
    expect(parsed).toEqual([
      { date: "2026-10-01", value: 320.5 },
      { date: "2025-11-01", value: 312.0 },
    ]);
  });

  test("parseFredCsvObservations parses CSV and skips missing values", () => {
    const csv = [
      "observation_date,CPIAUCSL",
      "2025-11-01,312.0",
      "2026-10-01,.",
      "2026-11-01,321.5",
    ].join("\n");
    const parsed = parseFredCsvObservations(csv);
    expect(parsed).toEqual([
      { date: "2026-11-01", value: 321.5 },
      { date: "2025-11-01", value: 312.0 },
    ]);
  });

  test("computeYoYFromObservations calculates YoY %, MoM %, and YoY delta",
    () => {
      const res = computeYoYFromObservations("CPIAUCSL", sampleMonthlyObs);
      expect(res).not.toBeNull();
      expect(res?.seriesId).toBe("CPIAUCSL");
      expect(res?.releaseDate).toBe("2026-11-01");
      expect(res?.yoyPercent).toBeCloseTo(3.0, 2);
      expect(res?.momPercent).toBeCloseTo(0.22, 2);
      expect(res?.yoyDelta).toBeCloseTo(-0.15, 2);
    }
  );

  test("computeYoYFromObservations returns null with < 13 observations", () => {
    const res = computeYoYFromObservations(
      "CPIAUCSL",
      sampleMonthlyObs.slice(0, 12)
    );
    expect(res).toBeNull();
  });

  test("fetchFredSeriesYoY uses JSON API when FRED_API_KEY is provided",
    async () => {
      const mockFetch = jest.fn(async () => ({
        ok: true,
        status: 200,
        json: async () => ({
          observations: sampleMonthlyObs.map((o) => ({
            date: o.date,
            value: String(o.value),
          })),
        }),
      })) as unknown as typeof fetch;

      const res = await fetchFredSeriesYoY("CPIAUCSL", {
        apiKey: "test-key",
        fetchFn: mockFetch,
      });

      expect(mockFetch).toHaveBeenCalledTimes(1);
      const calledUrl = (mockFetch as unknown as jest.Mock).mock
        .calls[0][0] as string;
      expect(calledUrl).toContain(
        "api.stlouisfed.org/fred/series/observations"
      );
      expect(calledUrl).toContain("api_key=test-key");
      expect(res?.yoyPercent).toBeCloseTo(3.0, 2);
    }
  );

  test("fetchFredLatestValue returns latest FEDFUNDS rate", async () => {
    const mockFetch = jest.fn(async () => ({
      ok: true,
      status: 200,
      json: async () => ({
        observations: [{ date: "2026-11-01", value: "4.33" }],
      }),
    })) as unknown as typeof fetch;

    const res = await fetchFredLatestValue("FEDFUNDS", {
      apiKey: "test-key",
      fetchFn: mockFetch,
    });
    expect(res).toEqual({
      seriesId: "FEDFUNDS",
      value: 4.33,
      releaseDate: "2026-11-01",
    });
  });

  test("hasInflationReleaseSince detects CPI/PCE print windows", () => {
    // 2026-12-25 is a Friday (Core PCE Print at 8:30 AM ET = 13:30 UTC)
    const beforePce = Date.UTC(2026, 11, 25, 13, 0, 0);
    const afterPce = Date.UTC(2026, 11, 25, 14, 0, 0);
    expect(hasInflationReleaseSince(beforePce, afterPce)).toBe(true);
    expect(hasInflationReleaseSince(afterPce, afterPce + 3600_000)).toBe(
      false
    );
  });

  test("getOfficialInflationData returns fresh 30-day cached doc", async () => {
    const now = Date.UTC(2026, 11, 15, 15, 0, 0);
    const cached = {
      cpiYoY: 2.7,
      cpiMoM: 0.2,
      cpiYoYDelta: -0.1,
      coreCpiYoY: 3.1,
      coreCpiMoM: 0.25,
      coreCpiYoYDelta: 0.0,
      corePceYoY: 2.8,
      corePceMoM: 0.21,
      corePceYoYDelta: -0.05,
      fedFundsRate: 4.33,
      fedFundsReleaseDate: "2026-11-01",
      realPolicyRate: 1.53,
      cpiReleaseDate: "2026-11-01",
      coreCpiReleaseDate: "2026-11-01",
      corePceReleaseDate: "2026-10-01",
      latestReleaseDate: "2026-11-01",
      source: "FRED (BLS / BEA)",
      fetchedAt: now - 1000,
      expiresAt: now + OFFICIAL_INFLATION_TTL_MS,
      isFallback: false,
    };

    const getMock = jest.fn(async () => ({
      exists: true,
      data: () => cached,
    }));
    const setMock = jest.fn(async () => undefined);
    const fakeDb = {
      collection: jest.fn(() => ({
        doc: jest.fn(() => ({
          get: getMock,
          set: setMock,
        })),
      })),
    } as unknown as FirebaseFirestore.Firestore;

    const mockFetch = jest.fn() as unknown as typeof fetch;
    const result = await getOfficialInflationData(false, {
      db: fakeDb,
      nowMs: () => now,
      fetchFn: mockFetch,
    });

    expect(result).toEqual(cached);
    expect(mockFetch).not.toHaveBeenCalled();
    expect(setMock).not.toHaveBeenCalled();
  });

  test("getOfficialInflationData refreshes & computes realPolicyRate",
    async () => {
      const now = Date.UTC(2026, 11, 15, 15, 0, 0);
      const stale = {
        cpiYoY: 2.5,
        coreCpiYoY: 2.9,
        corePceYoY: 2.6,
        cpiReleaseDate: "2026-09-01",
        coreCpiReleaseDate: "2026-09-01",
        corePceReleaseDate: "2026-08-01",
        latestReleaseDate: "2026-09-01",
        source: "FRED (BLS / BEA)",
        fetchedAt: now - OFFICIAL_INFLATION_TTL_MS - 5000,
        expiresAt: now - 5000,
        isFallback: false,
      };

      const getMock = jest.fn(async () => ({
        exists: true,
        data: () => stale,
      }));
      const setMock = jest.fn(async () => undefined);
      const fakeDb = {
        collection: jest.fn(() => ({
          doc: jest.fn(() => ({
            get: getMock,
            set: setMock,
          })),
        })),
      } as unknown as FirebaseFirestore.Firestore;

      const mockFetch = jest.fn(async (url: string) => {
        if (String(url).includes("FEDFUNDS")) {
          return {
            ok: true,
            status: 200,
            json: async () => ({
              observations: [{ date: "2026-11-01", value: "4.33" }],
            }),
          };
        }
        return {
          ok: true,
          status: 200,
          json: async () => ({
            observations: sampleMonthlyObs.map((o) => ({
              date: o.date,
              value: String(o.value),
            })),
          }),
        };
      }) as unknown as typeof fetch;

      const result = await getOfficialInflationData(false, {
        db: fakeDb,
        nowMs: () => now,
        apiKey: "test-key",
        fetchFn: mockFetch,
      });

      expect(result?.cpiYoY).toBeCloseTo(3.0, 2);
      expect(result?.fedFundsRate).toBeCloseTo(4.33, 2);
      expect(result?.realPolicyRate).toBeCloseTo(1.33, 2);
      expect(result?.isFallback).toBe(false);
      expect(result?.expiresAt).toBe(now + OFFICIAL_INFLATION_TTL_MS);
      expect(setMock).toHaveBeenCalledTimes(1);
    }
  );

  test("getOfficialInflationData falls back to stale cache on rate limit",
    async () => {
      const now = Date.UTC(2026, 11, 15, 15, 0, 0);
      const stale = {
        cpiYoY: 2.5,
        coreCpiYoY: 2.9,
        corePceYoY: 2.6,
        cpiReleaseDate: "2026-09-01",
        coreCpiReleaseDate: "2026-09-01",
        corePceReleaseDate: "2026-08-01",
        latestReleaseDate: "2026-09-01",
        source: "FRED (BLS / BEA)",
        fetchedAt: now - OFFICIAL_INFLATION_TTL_MS - 5000,
        expiresAt: now - 5000,
        isFallback: false,
      };

      const getMock = jest.fn(async () => ({
        exists: true,
        data: () => stale,
      }));
      const fakeDb = {
        collection: jest.fn(() => ({
          doc: jest.fn(() => ({
            get: getMock,
            set: jest.fn(),
          })),
        })),
      } as unknown as FirebaseFirestore.Firestore;

      const mockFetch = jest.fn(async () => ({
        ok: false,
        status: 429,
      })) as unknown as typeof fetch;

      const result = await getOfficialInflationData(false, {
        db: fakeDb,
        nowMs: () => now,
        apiKey: "test-key",
        fetchFn: mockFetch,
      });

      expect(result?.cpiYoY).toBe(2.5);
      expect(result?.isFallback).toBe(true);
    }
  );
});
