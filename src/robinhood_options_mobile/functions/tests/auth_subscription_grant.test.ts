import * as admin from "firebase-admin";
if (admin.apps.length === 0) {
  admin.initializeApp({ projectId: "demo-test" });
}
import { buildSubscriptionGrantPayload } from "../src/auth";

describe("Admin grantUserSubscription payload validation", () => {
  test("builds active subscription payload with clamped duration", () => {
    const nowMs = Date.UTC(2026, 11, 15, 0, 0, 0);
    const res = buildSubscriptionGrantPayload(
      {
        uid: "user-123",
        subscriptionStatus: "active",
        durationDays: 365,
      },
      "admin-1",
      nowMs
    );
    expect(res.uid).toBe("user-123");
    expect(res.subscriptionStatus).toBe("active");
    expect(res.expiryDateMs).toBe(nowMs + 365 * 86400000);
  });

  test("clears expiry for none status and rejects invalid status", () => {
    const res = buildSubscriptionGrantPayload(
      {
        uid: "user-123",
        subscriptionStatus: "none",
      },
      "admin-1"
    );
    expect(res.expiryDateMs).toBeNull();

    expect(() =>
      buildSubscriptionGrantPayload(
        { uid: "user-123", subscriptionStatus: "vip" },
        "admin-1"
      )
    ).toThrow();
  });
});
