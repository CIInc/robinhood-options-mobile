import { describe, it, expect, jest } from "@jest/globals";

jest.mock("firebase-admin/firestore", () => ({
  getFirestore: () => ({}),
}));

import {
  computeGammaExposure,
  computePinMagnetAndCharm,
} from "../src/gamma-exposure";

describe("0DTE Gamma Exposure, Pin Magnet & Charm Decay", () => {
  it("computes pin magnet strike and 1h/3h charm decay", () => {
    const expToday = new Date(Date.now() + 3 * 60 * 60 * 1000);
    const chain = {
      options: [
        {
          expirationDate: expToday,
          calls: [
            {
              strike: 595,
              impliedVolatility: 0.22,
              openInterest: 2000,
              expiration: expToday,
            },
            {
              strike: 600,
              impliedVolatility: 0.2,
              openInterest: 8500,
              expiration: expToday,
            },
          ],
          puts: [
            {
              strike: 590,
              impliedVolatility: 0.24,
              openInterest: 3000,
              expiration: expToday,
            },
            {
              strike: 600,
              impliedVolatility: 0.21,
              openInterest: 500,
              expiration: expToday,
            },
          ],
        },
      ],
    };

    const data = computeGammaExposure("SPY", 596, chain, 0.05);
    expect(data.pinMagnetStrike).toBe(600);
    expect(data.pinMagnetStrength).toBeGreaterThan(0);
    expect(typeof data.charmDecay1h).toBe("number");
    expect(data.charmDecay3h).toBeCloseTo((data.charmDecay1h || 0) * 3, -1);
    expect(data.estimatedRehedgeShares).toBe(-(data.charmDecay1h || 0));

    const direct = computePinMagnetAndCharm(
      chain,
      data.gexByStrike,
      596,
      0.05
    );
    expect(direct.pinMagnetStrike).toBe(600);
  });
});
