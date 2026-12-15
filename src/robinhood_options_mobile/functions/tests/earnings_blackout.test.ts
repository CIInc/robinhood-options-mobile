import * as admin from "firebase-admin";
if (admin.apps.length === 0) {
  admin.initializeApp({ projectId: "demo-test" });
}
import { evaluateEarningsBlackout } from "../src/agentic-trading";
import { evaluatePreEarningsIvHarvester } from "../src/options-flow";

describe("Earnings Blackout Gate & Pre-Earnings IV Harvester", () => {
  test("blocks entry within configured blackout days", () => {
    const nowMs = Date.UTC(2026, 9, 20, 14, 0, 0);
    const res = evaluateEarningsBlackout({
      enabled: true,
      blackoutDays: 3,
      nextEarningsDate: "2026-10-22",
      timing: "pm",
      nowMs,
    });
    expect(res.isBlocked).toBe(true);
    expect(res.rejectionReason).toBe("Earnings announcement in 2 days");
    expect(res.sessionLabel).toBe("After Close");
  });

  test("allows entry outside blackout window", () => {
    const nowMs = Date.UTC(2026, 9, 10, 14, 0, 0);
    const res = evaluateEarningsBlackout({
      enabled: true,
      blackoutDays: 3,
      nextEarningsDate: "2026-10-22",
      timing: "am",
      nowMs,
    });
    expect(res.isBlocked).toBe(false);
    expect(res.sessionLabel).toBe("Before Open");
  });

  test("harvester enters 10-14d prior and exits 24h before report", () => {
    const entry = evaluatePreEarningsIvHarvester({
      symbol: "AAPL",
      nextEarningsDate: "2026-10-30",
      timing: "pm",
      hasOpenPosition: false,
      nowMs: Date.UTC(2026, 9, 18, 15, 0, 0),
    });
    expect(entry.action).toBe("enter_calendar_spread");
    expect(entry.daysUntil).toBe(12);

    const exit = evaluatePreEarningsIvHarvester({
      symbol: "AAPL",
      nextEarningsDate: "2026-10-30",
      timing: "pm",
      hasOpenPosition: true,
      nowMs: Date.UTC(2026, 9, 30, 10, 0, 0),
    });
    expect(exit.action).toBe("exit_before_announcement");
  });
});
