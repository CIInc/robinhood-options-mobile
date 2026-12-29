import { HttpsError } from "firebase-functions/v2/https";

const mockSet = jest.fn().mockResolvedValue({});
const mockDoc = jest.fn().mockReturnValue({ set: mockSet });

// Mock firebase-admin modules before importing functions
jest.mock("firebase-admin/app", () => ({
  getApp: jest.fn(),
  initializeApp: jest.fn(),
}));

jest.mock("firebase-admin/firestore", () => ({
  getFirestore: jest.fn().mockReturnValue({ doc: mockDoc }),
}));

jest.mock("firebase-admin/messaging", () => ({
  getMessaging: jest.fn().mockReturnValue({
    send: jest.fn().mockResolvedValue("msg-id"),
  }),
}));

const mockBars = Array.from({ length: 35 }, (_, i) => 100 + i);
jest.mock("../src/market-data", () => ({
  getMarketData: jest.fn().mockResolvedValue({
    opens: mockBars,
    highs: mockBars.map((v) => v + 2),
    lows: mockBars.map((v) => v - 2),
    closes: mockBars.map((v) => v + 1),
    volumes: mockBars.map(() => 1000),
    currentPrice: 106,
  }),
}));

import {
  getFuturesSignals,
  resolveFuturesConsensusSignal,
} from "../src/agentic-futures-trading";
import { calculateDynamicPositionSize } from "../src/riskguard-agent";

describe("futures dynamic position sizing", () => {
  it("scales position size by contractMultiplier for futures", () => {
    const stockQty = calculateDynamicPositionSize(100000, 0.01, 2, 2, 1);
    const esQty = calculateDynamicPositionSize(100000, 0.01, 2, 2, 50);
    const nqQty = calculateDynamicPositionSize(100000, 0.01, 2, 2, 20);
    expect(stockQty).toBe(250);
    expect(esQty).toBe(5);
    expect(nqQty).toBe(12);
  });
});

describe("resolveFuturesConsensusSignal", () => {
  it("promotes HOLD strength 67 to BUY when minSignalStrength is 50", () => {
    const result = resolveFuturesConsensusSignal(
      "HOLD",
      67,
      50,
      "Mixed Signals (Strength 67). Buy: 4, Sell: 1."
    );
    expect(result.signal).toBe("BUY");
    expect(result.reason).toContain("Consensus BUY");
  });

  it("keeps exact 50/50 ties as HOLD", () => {
    const result = resolveFuturesConsensusSignal(
      "HOLD",
      50,
      50,
      "Mixed Signals (Strength 50). Buy: 0, Sell: 0."
    );
    expect(result.signal).toBe("HOLD");
  });

  it("respects symmetric SELL threshold and blocks weak BUY signals", () => {
    expect(
      resolveFuturesConsensusSignal("HOLD", 35, 60, "Mixed").signal
    ).toBe("SELL");
    expect(
      resolveFuturesConsensusSignal("HOLD", 45, 60, "Mixed").signal
    ).toBe("HOLD");
    expect(
      resolveFuturesConsensusSignal("BUY", 70, 75, "Strong BUY").signal
    ).toBe("HOLD");
  });
});

describe("getFuturesSignals callable security", () => {
  beforeEach(() => {
    jest.clearAllMocks();
  });

  it("rejects when request.auth is missing", async () => {
    const unauthenticatedRequest = {
      data: { symbol: "ES=F", contractId: "ESM24" },
      auth: undefined,
    };

    await expect(
      (getFuturesSignals as any).run(unauthenticatedRequest)
    ).rejects.toThrow(
      new HttpsError(
        "unauthenticated",
        "Authentication is required to get futures signals."
      )
    );
  });

  it("rejects when request.auth.uid is missing", async () => {
    const invalidAuthRequest = {
      data: { symbol: "ES=F", contractId: "ESM24" },
      auth: { uid: "" } as any,
    };

    await expect(
      (getFuturesSignals as any).run(invalidAuthRequest)
    ).rejects.toThrow(
      new HttpsError(
        "unauthenticated",
        "Authentication is required to get futures signals."
      )
    );
  });

  it("rejects path traversal attempt in contractId", async () => {
    const traversalRequest = {
      data: {
        symbol: "ES=F",
        contractId: "../users/victim",
      },
      auth: { uid: "user123" } as any,
    };

    await expect(
      (getFuturesSignals as any).run(traversalRequest)
    ).rejects.toThrow(
      new HttpsError(
        "invalid-argument",
        "Invalid or disallowed symbol, contractId, or interval."
      )
    );
  });

  it("rejects reserved system document id futures_watchlist", async () => {
    const reservedDocRequest = {
      data: {
        symbol: "ES=F",
        contractId: "futures_watchlist",
      },
      auth: { uid: "user123" } as any,
    };

    await expect(
      (getFuturesSignals as any).run(reservedDocRequest)
    ).rejects.toThrow(
      new HttpsError(
        "invalid-argument",
        "Invalid or disallowed symbol, contractId, or interval."
      )
    );
  });

  it("rejects unsupported interval string", async () => {
    const invalidIntervalRequest = {
      data: {
        symbol: "ES=F",
        contractId: "ESM24",
        interval: "invalid_interval",
      },
      auth: { uid: "user123" } as any,
    };

    await expect(
      (getFuturesSignals as any).run(invalidIntervalRequest)
    ).rejects.toThrow(
      new HttpsError(
        "invalid-argument",
        "Invalid or disallowed symbol, contractId, or interval."
      )
    );
  });

  it("prevents non-admin callers from updating signals", async () => {
    const nonAdminRequest = {
      data: {
        symbol: "ES=F",
        contractId: "ESM24",
        interval: "1h",
        config: { skipSignalUpdate: false, skipRiskGuard: true },
      },
      auth: { uid: "user123", token: { role: "user" } } as any,
    };

    const result = await (getFuturesSignals as any).run(nonAdminRequest);
    expect(result).toBeDefined();
    expect(result.status).not.toBe("error");
    // Verify Firestore doc.set was NOT called
    expect(mockSet).not.toHaveBeenCalled();
  });

  it("allows admin callers to update signals when not skipped", async () => {
    const adminRequest = {
      data: {
        symbol: "ES=F",
        contractId: "ESM24",
        interval: "1h",
        config: { skipSignalUpdate: false, skipRiskGuard: true },
      },
      auth: { uid: "admin1", token: { role: "admin" } } as any,
    };

    const result = await (getFuturesSignals as any).run(adminRequest);
    expect(result).toBeDefined();
    expect(result.status).not.toBe("error");
    expect(mockDoc).toHaveBeenCalledWith("signals/ESM24_1h");
    expect(mockSet).toHaveBeenCalled();
  });

  it("accepts 36-character UUID contractId values", async () => {
    const uuidRequest = {
      data: {
        symbol: "GC=F",
        contractId: "12345678-1234-1234-1234-1234567890ab",
        interval: "1h",
        config: { skipSignalUpdate: true, skipRiskGuard: true },
      },
      auth: { uid: "user123", token: { role: "user" } } as any,
    };

    const result = await (getFuturesSignals as any).run(uuidRequest);
    expect(result).toBeDefined();
    expect(result.status).not.toBe("error");
  });

  it("enforces requireAllIndicatorsGreen on disagreement", async () => {
    const request = {
      data: {
        symbol: "ES=F",
        contractId: "ESM24",
        interval: "1h",
        config: {
          skipSignalUpdate: true,
          skipRiskGuard: true,
          requireAllIndicatorsGreen: true,
        },
      },
      auth: { uid: "user123", token: { role: "user" } } as any,
    };

    const result = await (getFuturesSignals as any).run(request);
    expect(result).toBeDefined();
    expect(result.status).toBe("rejected");
  });

  it("returns macroRiskOffApplied flag when evaluated", async () => {
    const request = {
      data: {
        symbol: "ES=F",
        contractId: "ESM24",
        interval: "1h",
        config: {
          skipSignalUpdate: true,
          skipRiskGuard: true,
          macroRiskOffPolicy: "reduceSize",
          macroEventBlackoutEnabled: false,
        },
      },
      auth: { uid: "user123", token: { role: "user" } } as any,
    };

    const result = await (getFuturesSignals as any).run(request);
    expect(result).toBeDefined();
    if (result.status === "approved") {
      expect(typeof result.macroRiskOffApplied).toBe("boolean");
      expect(["BULL", "BEAR"]).toContain(result.marketRegime);
    }
  });

  it("rejects when existing open + proposed notional exceeds cap", async () => {
    const request = {
      data: {
        symbol: "ES=F",
        contractId: "ESM24",
        interval: "1h",
        portfolioState: {
          NQH27: { quantity: 1, price: 240000 },
        },
        config: {
          skipSignalUpdate: true,
          skipRiskGuard: true,
          maxNotional: 240050,
          contractMultiplier: 1,
          tradeQuantity: 1,
          macroEventBlackoutEnabled: false,
        },
      },
      auth: { uid: "user123", token: { role: "user" } } as any,
    };

    const result = await (getFuturesSignals as any).run(request);
    expect(result).toBeDefined();
    expect(result.status).toBe("rejected");
    expect(result.reason).toContain("Aggregate max notional exceeded");
  });

  it("normalizes cent-quoted MHG=F prices when checking notional", async () => {
    const request = {
      data: {
        symbol: "MHG=F",
        contractId: "MHGH27",
        interval: "1h",
        config: {
          skipSignalUpdate: true,
          skipRiskGuard: true,
          maxNotional: 250000,
          contractMultiplier: 2500,
          tradeQuantity: 1,
          macroEventBlackoutEnabled: false,
        },
      },
      auth: { uid: "user123", token: { role: "user" } } as any,
    };

    const result = await (getFuturesSignals as any).run(request);
    expect(result).toBeDefined();
    expect(result.proposal.price).toBeCloseTo(1.06, 2);
    expect(result.proposal.notional).toBeCloseTo(2650, 0);
  });

  it("uses marketDataOverride when 30+ Robinhood bars are passed", async () => {
    const closes = Array.from({ length: 40 }, (_, i) => 5000 + i);
    const request = {
      data: {
        symbol: "MES=F",
        contractId: "MESH27",
        interval: "1h",
        marketDataOverride: {
          opens: closes.map((c) => c - 1),
          highs: closes.map((c) => c + 2),
          lows: closes.map((c) => c - 2),
          closes,
          volumes: closes.map(() => 500),
          currentPrice: 5039,
        },
        config: {
          skipSignalUpdate: true,
          skipRiskGuard: true,
          maxNotional: 250000,
          contractMultiplier: 5,
          tradeQuantity: 1,
          macroEventBlackoutEnabled: false,
        },
      },
      auth: { uid: "user123", token: { role: "user" } } as any,
    };

    const result = await (getFuturesSignals as any).run(request);
    expect(result).toBeDefined();
    expect(result.proposal.price).toBe(5039);
  });
});
