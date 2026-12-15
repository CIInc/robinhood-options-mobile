import {
  computeSectorBreadthSnapshot,
  evaluateSectorVelocityGate,
} from "../src/sector-velocity";

/** Generates a linear close series for testing.
 * @param {number} start Starting price.
 * @param {number} step Per-bar increment.
 * @param {number} count Number of bars.
 * @return {number[]} Price series.
 */
function linearSeries(start: number, step: number, count: number): number[] {
  return Array.from({ length: count }, (_, i) => start + i * step);
}

describe("Sector Velocity & Breadth Pre-Entry Gate", () => {
  test("classifies leading and lagging SPDR sectors vs SPY", () => {
    const spy = linearSeries(100, 0.2, 25);
    const snapshot = computeSectorBreadthSnapshot(spy, {
      XLK: linearSeries(100, 1.5, 25),
      XLF: linearSeries(100, 0.2, 25),
      XLE: linearSeries(100, 0.1, 25),
      XLC: linearSeries(100, -0.8, 25),
    });

    expect(snapshot.sectors.length).toBe(4);
    expect(snapshot.sectors.find((s) => s.etf === "XLK")?.alignment).toBe(
      "leading"
    );
    expect(snapshot.sectors.find((s) => s.etf === "XLC")?.alignment).toBe(
      "lagging"
    );
  });

  test("blocks lagging sector BUY when enabled and allows leading", () => {
    const spy = linearSeries(100, 0.2, 25);
    const snapshot = computeSectorBreadthSnapshot(spy, {
      XLK: linearSeries(100, 1.5, 25),
      XLF: linearSeries(100, 0.2, 25),
      XLE: linearSeries(100, 0.1, 25),
      XLC: linearSeries(100, -0.8, 25),
    });

    const blocked = evaluateSectorVelocityGate({
      enabled: true,
      symbol: "META",
      snapshot,
    });
    expect(blocked.isBlocked).toBe(true);
    expect(blocked.alignment).toBe("lagging");
    expect(blocked.sectorEtf).toBe("XLC");

    const allowed = evaluateSectorVelocityGate({
      enabled: true,
      symbol: "NVDA",
      snapshot,
    });
    expect(allowed.isBlocked).toBe(false);
    expect(allowed.alignment).toBe("leading");
  });
});
