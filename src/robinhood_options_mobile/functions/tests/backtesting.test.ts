import { HttpsError } from "firebase-functions/v2/https";
import {
  aggregateEquityCurves,
  applySlippage,
  computeCommission,
  optimizeBacktest,
  resolveIntraBarFillPrice,
  runBacktest,
} from "../src/backtesting";

describe("runBacktest authentication", () => {
  it("rejects unauthenticated requests", async () => {
    const unauthenticatedRequest = {
      auth: null,
      data: {
        symbol: "AAPL",
        startDate: "2025-01-01",
        endDate: "2025-01-10",
      },
    };

    const callFn = () => (runBacktest as any).run(unauthenticatedRequest);

    await expect(callFn()).rejects.toThrow(HttpsError);
    await expect(callFn()).rejects.toMatchObject({
      code: "unauthenticated",
    });
  });

  it("rejects request with missing or empty symbols", async () => {
    const authenticatedRequest = {
      auth: { uid: "user-123" },
      data: {
        symbol: "",
        startDate: "2025-01-01",
        endDate: "2025-01-10",
      },
    };

    const callFn = () => (runBacktest as any).run(authenticatedRequest);

    await expect(callFn()).rejects.toThrow(HttpsError);
    await expect(callFn()).rejects.toMatchObject({
      code: "invalid-argument",
    });
  });

  it("rejects request exceeding max symbols limit", async () => {
    const tooManySymbols = Array.from({ length: 31 }, (_, i) => `SYM${i}`);
    const authenticatedRequest = {
      auth: { uid: "user-123" },
      data: {
        symbolFilter: tooManySymbols,
        startDate: "2025-01-01",
        endDate: "2025-01-10",
      },
    };

    const callFn = () => (runBacktest as any).run(authenticatedRequest);

    await expect(callFn()).rejects.toThrow(HttpsError);
    await expect(callFn()).rejects.toMatchObject({
      code: "invalid-argument",
    });
  });

  it("rejects request with invalid date range", async () => {
    const authenticatedRequest = {
      auth: { uid: "user-123" },
      data: {
        symbol: "AAPL",
        startDate: "2025-01-10",
        endDate: "2025-01-01",
      },
    };

    const callFn = () => (runBacktest as any).run(authenticatedRequest);

    await expect(callFn()).rejects.toThrow(HttpsError);
    await expect(callFn()).rejects.toMatchObject({
      code: "invalid-argument",
    });
  });
});

describe("aggregateEquityCurves", () => {
  it("correctly aggregates equity curves and missing timestamps", () => {
    const symbolCapital = 10000;
    const results = [
      {
        equityCurve: [
          { timestamp: "2025-01-01T10:00:00.000Z", equity: 10000 },
          { timestamp: "2025-01-01T11:00:00.000Z", equity: 10500 },
          { timestamp: "2025-01-01T12:00:00.000Z", equity: 10200 },
        ],
        buyAndHoldEquityCurve: [
          { timestamp: "2025-01-01T10:00:00.000Z", equity: 10000 },
          { timestamp: "2025-01-01T11:00:00.000Z", equity: 10100 },
          { timestamp: "2025-01-01T12:00:00.000Z", equity: 10050 },
        ],
      },
      {
        equityCurve: [
          { timestamp: "2025-01-01T10:00:00.000Z", equity: 10000 },
          { timestamp: "2025-01-01T10:30:00.000Z", equity: 9900 },
          { timestamp: "2025-01-01T12:00:00.000Z", equity: 10300 },
        ],
        buyAndHoldEquityCurve: [
          { timestamp: "2025-01-01T10:00:00.000Z", equity: 10000 },
          { timestamp: "2025-01-01T10:30:00.000Z", equity: 9950 },
          { timestamp: "2025-01-01T12:00:00.000Z", equity: 10200 },
        ],
      },
    ];

    const combined = aggregateEquityCurves(results, symbolCapital);

    expect(combined).toEqual([
      {
        timestamp: "2025-01-01T10:00:00.000Z",
        equity: 20000,
        buyAndHoldEquity: 20000,
      },
      {
        timestamp: "2025-01-01T10:30:00.000Z",
        equity: 19900,
        buyAndHoldEquity: 19950,
      },
      {
        timestamp: "2025-01-01T11:00:00.000Z",
        equity: 20400,
        buyAndHoldEquity: 20050,
      },
      {
        timestamp: "2025-01-01T12:00:00.000Z",
        equity: 20500,
        buyAndHoldEquity: 20250,
      },
    ]);
  });
});

describe("backtesting execution friction helpers", () => {
  it("applies adverse slippage symmetrically on BUY and SELL", () => {
    expect(applySlippage(100, "BUY", 10)).toBeCloseTo(100.1, 6);
    expect(applySlippage(100, "SELL", 10)).toBeCloseTo(99.9, 6);
    expect(applySlippage(100, "BUY", 0)).toBe(100);
    expect(applySlippage(100, "SELL", -5)).toBe(100);
  });

  it("clamps excessive slippage values to 500 bps", () => {
    expect(applySlippage(100, "BUY", 1000)).toBeCloseTo(105, 6);
  });

  it("computes fixed and per-share commissions safely", () => {
    expect(computeCommission(10, 1.0, 0.005)).toBeCloseTo(1.05, 6);
    expect(computeCommission(0, 1.0, 0.01)).toBe(1.0);
    expect(computeCommission(-5, -1, -0.1)).toBe(0);
  });

  it("handles gap-down stops conservatively in intra-bar fills", () => {
    expect(resolveIntraBarFillPrice(95, 92, true)).toBe(92);
    expect(resolveIntraBarFillPrice(95, 98, true)).toBe(95);
    expect(resolveIntraBarFillPrice(110, 115, false)).toBe(110);
  });
});

describe("optimizeBacktest authentication and validation", () => {
  it("rejects unauthenticated requests", async () => {
    const callFn = () => (optimizeBacktest as any).run({
      auth: null,
      data: {
        symbol: "AAPL",
        startDate: "2025-01-01",
        endDate: "2025-06-01",
      },
    });
    await expect(callFn()).rejects.toMatchObject({ code: "unauthenticated" });
  });

  it("rejects sweeps exceeding 100 parameter combinations", async () => {
    const callFn = () => (optimizeBacktest as any).run({
      auth: { uid: "user-123" },
      data: {
        symbol: "AAPL",
        startDate: "2025-01-01",
        endDate: "2025-06-01",
        takeProfitStart: 1,
        takeProfitEnd: 11,
        takeProfitStep: 1,
        stopLossStart: 1,
        stopLossEnd: 11,
        stopLossStep: 1,
        rsiPeriodStart: 14,
        rsiPeriodEnd: 14,
        rsiPeriodStep: 2,
      },
    });
    await expect(callFn()).rejects.toMatchObject({ code: "invalid-argument" });
  });
});
