import {
  alignClosesByTimestamp,
  classifyPairsSignal,
  computePairsCointegration,
  rankDiscoveredPairs,
} from "../src/alpha-factor-discovery";

describe("Pairs Cointegration & StatArb Engine", () => {
  it("detects a cointegrated mean-reverting pair with accurate hedge ratio",
    () => {
      const n = 80;
      const pricesB: number[] = [];
      const pricesA: number[] = [];
      let b = 100;
      // Deterministic pseudo-random walk + mean-reverting AR(1) spread
      for (let i = 0; i < n; i++) {
        b += Math.sin(i * 0.45) * 2.5 + Math.cos(i * 0.17) * 1.2;
        const spread = Math.sin(i * 1.3) * 0.8;
        pricesB.push(b);
        pricesA.push(10 + 1.5 * b + spread);
      }

      const res = computePairsCointegration(pricesA, pricesB, {
        symbolA: "nvda",
        symbolB: "amd",
        windowSize: 60,
      });

      expect(res).not.toBeNull();
      expect(res!.symbolA).toBe("NVDA");
      expect(res!.symbolB).toBe("AMD");
      expect(res!.sampleSize).toBe(60);
      expect(res!.hedgeRatio).toBeCloseTo(1.5, 1);
      expect(res!.adfTStat).toBeLessThan(-3.34);
      expect(res!.isCointegrated).toBe(true);
      expect(res!.adfPValueApprox).toBeLessThanOrEqual(0.05);
      expect(res!.correlation).toBeGreaterThan(0.9);
      expect(res!.halfLifeDays).not.toBeNull();
      expect(res!.halfLifeDays!).toBeGreaterThan(0);
    });

  it("rejects non-cointegrated diverging series", () => {
    const pricesA: number[] = [];
    const pricesB: number[] = [];
    for (let i = 0; i < 60; i++) {
      pricesB.push(100 + i * 0.5);
      // Monotonically diverging spread with quadratic drift
      pricesA.push(100 + i * 0.5 + i * i * 0.25);
    }

    const res = computePairsCointegration(pricesA, pricesB, {
      symbolA: "SPY",
      symbolB: "IWM",
      windowSize: 60,
    });

    expect(res).not.toBeNull();
    expect(res!.isCointegrated).toBe(false);
    expect(res!.adfPValueApprox).toBeGreaterThan(0.05);
  });

  it("returns null for insufficient or degenerate inputs", () => {
    expect(computePairsCointegration([1, 2, 3], [1, 2, 3])).toBeNull();
    const constant = new Array(60).fill(50);
    expect(computePairsCointegration(constant, constant)).toBeNull();
  });

  it("classifies Z-score entry, unwind, stop-loss, and neutral signals", () => {
    expect(classifyPairsSignal(-2.2)).toBe("LONG_SPREAD");
    expect(classifyPairsSignal(2.3)).toBe("SHORT_SPREAD");
    expect(classifyPairsSignal(0.1)).toBe("UNWIND_MEAN_REVERSION");
    expect(classifyPairsSignal(-0.2)).toBe("UNWIND_MEAN_REVERSION");
    expect(classifyPairsSignal(3.6)).toBe("STOP_LOSS_DIVERGENCE");
    expect(classifyPairsSignal(-3.8)).toBe("STOP_LOSS_DIVERGENCE");
    expect(classifyPairsSignal(1.1)).toBe("NEUTRAL");
    expect(classifyPairsSignal(NaN)).toBe("NEUTRAL");
  });

  it("aligns mismatched timestamps to UTC day buckets", () => {
    const base = 1700000000;
    const day = 86400;
    const { alignedA, alignedB } = alignClosesByTimestamp(
      [base, base + day, base + 2 * day, base + 3 * day],
      [10, 20, 30, 40],
      [base, base + 2 * day, base + 3 * day, base + 4 * day],
      [100, 300, 400, 500]
    );
    expect(alignedA).toEqual([10, 30, 40]);
    expect(alignedB).toEqual([100, 300, 400]);
  });

  it("ranks cointegrated pairs first by strongest ADF t-stat", () => {
    const base = {
      symbolA: "A",
      symbolB: "B",
      sampleSize: 60,
      hedgeRatio: 1,
      intercept: 0,
      spreadMean: 0,
      spreadStdDev: 1,
      currentSpread: 0,
      zScore: 0,
      adfPValueApprox: 0.05,
      halfLifeDays: 2,
      correlation: 0.9,
      signal: "NEUTRAL" as const,
      zScoreSeries: [],
    };
    const ranked = rankDiscoveredPairs([
      { ...base, symbolA: "WEAK", isCointegrated: false, adfTStat: -1.5 },
      { ...base, symbolA: "MID", isCointegrated: true, adfTStat: -3.5 },
      { ...base, symbolA: "TOP", isCointegrated: true, adfTStat: -4.8 },
    ]);
    expect(ranked.map((r) => r.symbolA)).toEqual(["TOP", "MID", "WEAK"]);
  });
});
