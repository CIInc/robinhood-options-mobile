import { describe, expect, test, jest } from "@jest/globals";
import { HttpsError } from "firebase-functions/v2/https";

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
  computeIndicatorCollinearityFromSignals,
  computeIndicatorCollinearityMatrix,
  computePearsonCorrelation,
  computeVifFromCorrelationMatrix,
  computeVifWeightedSignalScore,
  getIndicatorCollinearityCall,
  INDICATOR_CLUSTER_META,
} from "../src/indicator-collinearity";
import { evaluateAllIndicators } from "../src/technical-indicators";

describe("Indicator Collinearity & VIF Engine", () => {
  test("defines 19 indicators across 5 orthogonal clusters", () => {
    expect(INDICATOR_CLUSTER_META).toHaveLength(19);
    const clusters = new Set(INDICATOR_CLUSTER_META.map((m) => m.cluster));
    expect(clusters).toEqual(
      new Set(["Trend", "Momentum", "Volatility", "Volume", "Structure"])
    );
  });

  test("computePearsonCorrelation handles identical, inverse & orthogonal",
    () => {
      const a = new Float64Array([1, 1, -1, -1, 1, -1]);
      const b = new Float64Array([1, 1, -1, -1, 1, -1]);
      const c = new Float64Array([-1, -1, 1, 1, -1, 1]);
      const d = new Float64Array([0, 0, 0, 0, 0, 0]);

      expect(computePearsonCorrelation(a, b)).toBe(1);
      expect(computePearsonCorrelation(a, c)).toBe(-1);
      expect(computePearsonCorrelation(a, d)).toBe(0);
    }
  );

  test("computeVifFromCorrelationMatrix returns ~1.0 for identity matrix",
    () => {
      const id = [
        [1, 0, 0],
        [0, 1, 0],
        [0, 0, 1],
      ];
      const vifs = computeVifFromCorrelationMatrix(id);
      expect(vifs).toEqual([1, 1, 1]);
    }
  );

  test("detects >0.80 collinear pairs and raises VIF for redundant series",
    () => {
      const len = 40;
      const base = new Float64Array(len);
      const clone = new Float64Array(len);
      const orth = new Float64Array(len);
      for (let i = 0; i < len; i++) {
        base[i] = i % 3 === 0 ? 1 : -1;
        clone[i] = base[i];
        orth[i] = i % 2 === 0 ? 1 : -1;
      }

      const result = computeIndicatorCollinearityFromSignals(
        {
          momentum: base,
          stochastic: clone,
          adx: orth,
        },
        len
      );

      expect(result.highCollinearityPairs.length).toBeGreaterThanOrEqual(1);
      const pair = result.highCollinearityPairs.find(
        (p) =>
          (p.indicatorA === "momentum" && p.indicatorB === "stochastic") ||
          (p.indicatorA === "stochastic" && p.indicatorB === "momentum")
      );
      expect(pair).toBeDefined();
      expect(pair?.correlation).toBe(1);

      const rsiMetric = result.metrics.find((m) => m.key === "momentum");
      const adxMetric = result.metrics.find((m) => m.key === "adx");
      expect(rsiMetric?.vif).toBeGreaterThan(2);
      expect(adxMetric?.vif).toBeLessThan(rsiMetric?.vif ?? 100);
    }
  );

  test("computeVifWeightedSignalScore downweights collinear indicators", () => {
    const score = computeVifWeightedSignalScore(
      {
        momentum: "BUY",
        stochastic: "BUY",
        williamsR: "BUY",
        adx: "SELL",
      },
      {
        momentum: 0.1,
        stochastic: 0.1,
        williamsR: 0.1,
        adx: 1.0,
      }
    );
    // (0.3 - 1.0) / 1.3 * 100 = -54
    expect(score).toBe(-54);
  });

  test("computeIndicatorCollinearityMatrix runs over synthetic OHLCV bars",
    () => {
      const bars = 70;
      const closes: number[] = [];
      const highs: number[] = [];
      const lows: number[] = [];
      const opens: number[] = [];
      const volumes: number[] = [];
      for (let i = 0; i < bars; i++) {
        const c = 100 + Math.sin(i / 4) * 5 + i * 0.2;
        closes.push(c);
        opens.push(c - 0.3);
        highs.push(c + 1.1);
        lows.push(c - 1.1);
        volumes.push(1_000_000 + (i % 5) * 100_000);
      }

      const res = computeIndicatorCollinearityMatrix(
        { closes, highs, lows, opens, volumes },
        { closes, volumes },
        {},
        25
      );
      expect(res.keys).toHaveLength(19);
      expect(res.matrix).toHaveLength(19);
      expect(res.lookbackBars).toBe(25);
    }
  );

  test("evaluateAllIndicators applies vifWeights to signal strength", () => {
    const closes = Array.from({ length: 45 }, (_, i) => 100 + i * 0.5);
    const volumes = Array.from({ length: 45 }, () => 1_000_000);
    const baseRes = evaluateAllIndicators(
      { closes, volumes },
      { closes, volumes },
      { enabledIndicators: ["momentum", "stochastic", "adx"] }
    );
    const vifRes = evaluateAllIndicators(
      { closes, volumes },
      { closes, volumes },
      {
        enabledIndicators: ["momentum", "stochastic", "adx"],
        vifWeights: { momentum: 0.1, stochastic: 0.1, adx: 1.0 },
      }
    );
    expect(vifRes.signalStrength).toBeDefined();
    expect(baseRes.signalStrength).toBeDefined();
    expect(vifRes.signalStrength).not.toBe(baseRes.signalStrength);
  });

  test("getIndicatorCollinearityCall rejects unauthenticated requests",
    async () => {
      const fn = () =>
        (getIndicatorCollinearityCall as unknown as {
          run: (r: unknown) => Promise<unknown>;
        }).run({
          auth: null,
          data: { symbol: "SPY" },
        });
      await expect(fn()).rejects.toThrow(HttpsError);
      await expect(fn()).rejects.toMatchObject({ code: "unauthenticated" });
    }
  );

  test("getIndicatorCollinearityCall rejects invalid ticker symbols",
    async () => {
      const fn = () =>
        (getIndicatorCollinearityCall as unknown as {
          run: (r: unknown) => Promise<unknown>;
        }).run({
          auth: { uid: "user-1" },
          data: { symbol: "INVALID SYMBOL!!" },
        });
      await expect(fn()).rejects.toThrow(HttpsError);
      await expect(fn()).rejects.toMatchObject({ code: "invalid-argument" });
    }
  );
});
