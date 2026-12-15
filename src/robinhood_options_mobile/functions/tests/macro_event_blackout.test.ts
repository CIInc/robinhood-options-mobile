import * as admin from "firebase-admin";
if (admin.apps.length === 0) {
  admin.initializeApp({ projectId: "demo-test" });
}
import {
  evaluateMacroEventBlackout,
  generateDeterministicMacroCatalysts,
} from "../src/agentic-trading";

describe("Scheduled Macro Catalyst Blackout Guard", () => {
  test("blocks entry inside configured pre/post catalyst window", () => {
    const fomcMs = Date.UTC(2026, 11, 16, 19, 0, 0); // 2:00 PM EST
    const res = evaluateMacroEventBlackout({
      enabled: true,
      preEventMinutes: 60,
      postEventMinutes: 30,
      catalysts: [
        {
          type: "FOMC",
          label: "FOMC Rate Decision",
          scheduledAtMs: fomcMs,
        },
      ],
      nowMs: fomcMs - 30 * 60000,
    });
    expect(res.isBlocked).toBe(true);
    expect(res.rejectionReason).toContain("FOMC Rate Decision");
    expect(res.macroCatalyst?.type).toBe("FOMC");
  });

  test("allows entry outside catalyst window or when disabled", () => {
    const fomcMs = Date.UTC(2026, 11, 16, 19, 0, 0);
    const outside = evaluateMacroEventBlackout({
      enabled: true,
      preEventMinutes: 60,
      postEventMinutes: 30,
      catalysts: [
        {
          type: "FOMC",
          label: "FOMC Rate Decision",
          scheduledAtMs: fomcMs,
        },
      ],
      nowMs: fomcMs + 31 * 60000,
    });
    expect(outside.isBlocked).toBe(false);

    const disabled = evaluateMacroEventBlackout({
      enabled: false,
      preEventMinutes: 60,
      postEventMinutes: 30,
      catalysts: [
        {
          type: "FOMC",
          label: "FOMC Rate Decision",
          scheduledAtMs: fomcMs,
        },
      ],
      nowMs: fomcMs,
    });
    expect(disabled.isBlocked).toBe(false);
  });

  test("generates deterministic Tier-1 US macro catalysts", () => {
    const events = generateDeterministicMacroCatalysts(
      Date.UTC(2026, 11, 14, 15, 0, 0)
    );
    expect(events.length).toBeGreaterThan(0);
    const types = new Set(events.map((e) => e.type));
    expect(types.has("CPI")).toBe(true);
    expect(types.has("NFP")).toBe(true);
    expect(types.has("PCE")).toBe(true);
  });
});
