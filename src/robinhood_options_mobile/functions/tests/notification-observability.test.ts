import { describe, it, expect, jest } from "@jest/globals";
import { HttpsError } from "firebase-functions/v2/https";

const mockDocs = new Map<string, Record<string, unknown>>();
const mockSetCalls: Array<{
  collection: string;
  docId: string;
  data: Record<string, unknown>;
}> = [];

jest.mock("firebase-admin/firestore", () => ({
  getFirestore: () => ({
    collection: (colName: string) => ({
      doc: (docId: string) => ({
        get: async () => {
          const data = mockDocs.get(`${colName}/${docId}`);
          return {
            exists: Boolean(data),
            data: () => data,
          };
        },
        set: async (data: Record<string, unknown>) => {
          mockSetCalls.push({ collection: colName, docId, data });
        },
      }),
    }),
  }),
  FieldValue: {
    increment: (n: number) => ({ __increment: n }),
    serverTimestamp: () => "SERVER_TIMESTAMP",
  },
  Timestamp: {
    fromMillis: (ms: number) => ({ __millis: ms }),
  },
}));

import {
  NOTIFICATION_DELIVERY_BOUNDARY,
  NOTIFICATION_METRICS_COLLECTION,
  NOTIFICATION_METRICS_RETENTION_DAYS,
  assignContentExperiment,
  buildDeliveryMetricUpdate,
  classifyDeliveryFailure,
  computeChannelStatus,
  containsSensitivePayloadFields,
  formatDateBucket,
  getNotificationDeliveryHealth,
  recordNotificationDeliveryOutcome,
  recordNotificationExperimentOutcome,
} from "../src/notification-observability";

describe("notification-observability helpers", () => {
  it("formats UTC date buckets deterministically", () => {
    const dt = new Date("2026-12-22T23:59:59Z");
    expect(formatDateBucket(dt)).toBe("2026-12-22");
  });

  it("classifies delivery errors into bounded categories safely", () => {
    expect(
      classifyDeliveryFailure({
        code: "messaging/registration-token-not-registered",
        message: "Token secret_fcm_token_xyz is not registered",
      })
    ).toBe("unregistered_token");
    expect(
      classifyDeliveryFailure({
        code: "messaging/invalid-registration-token",
      })
    ).toBe("invalid_token");
    expect(
      classifyDeliveryFailure({ code: "resource-exhausted" })
    ).toBe("quota_exceeded");
    expect(
      classifyDeliveryFailure({ code: "messaging/server-unavailable" })
    ).toBe("provider_unavailable");
    expect(
      classifyDeliveryFailure({ code: "permission-denied" })
    ).toBe("permission_error");
    expect(
      classifyDeliveryFailure(new Error("mail queue write failed"))
    ).toBe("queue_write_error");
    expect(classifyDeliveryFailure("unexpected")).toBe("unknown_error");
  });

  it("builds privacy-safe metric patches without sensitive fields", () => {
    const patch = buildDeliveryMetricUpdate({
      channel: "push",
      source: "trade_signal",
      outcome: "provider_accepted",
      count: 2,
      now: new Date("2026-12-22T12:00:00Z"),
    });

    expect(patch.dateBucket).toBe("2026-12-22");
    expect(patch.retentionDays).toBe(NOTIFICATION_METRICS_RETENTION_DAYS);
    expect(patch.deliveryBoundary).toBe(NOTIFICATION_DELIVERY_BOUNDARY);
    expect(patch.confirmedDeviceDisplaySupported).toBe(false);
    expect(containsSensitivePayloadFields(patch)).toBe(false);
  });

  it("detects sensitive fields defensively", () => {
    expect(containsSensitivePayloadFields({ symbol: "AAPL" })).toBe(true);
    expect(
      containsSensitivePayloadFields({ nested: { fcmToken: "abc" } })
    ).toBe(true);
    expect(
      containsSensitivePayloadFields({ nested: { emailAddress: "a@b.com" } })
    ).toBe(true);
    expect(
      containsSensitivePayloadFields({ nested: { price: 150.25 } })
    ).toBe(true);
    expect(
      containsSensitivePayloadFields({ channel: "push", attempted: 3 })
    ).toBe(false);
  });

  it("assigns content experiments deterministically with opt-out/kill", () => {
    const a1 = assignContentExperiment("user-alpha", "trade_signal_copy_v1", {
      killSwitchActive: false,
    });
    const a2 = assignContentExperiment("user-alpha", "trade_signal_copy_v1", {
      killSwitchActive: false,
    });
    expect(a1).toEqual(a2);
    expect(a1.assigned).toBe(true);
    expect(["control", "concise"]).toContain(a1.variant);

    // Opt-out always returns control
    const optedOut = assignContentExperiment(
      "user-alpha",
      "trade_signal_copy_v1",
      {
        settings: { experimentOptOut: true },
        killSwitchActive: false,
      }
    );
    expect(optedOut).toEqual({
      experimentId: "trade_signal_copy_v1",
      variant: "control",
      assigned: false,
      reason: "opted_out",
    });

    // Disabled flag always returns control
    const disabled = assignContentExperiment(
      "user-alpha",
      "trade_signal_copy_v1",
      {
        settings: { contentExperimentsEnabled: false },
        killSwitchActive: false,
      }
    );
    expect(disabled.reason).toBe("opted_out");
    expect(disabled.variant).toBe("control");

    // Global kill switch always returns control
    const killed = assignContentExperiment(
      "user-alpha",
      "trade_signal_copy_v1",
      {
        killSwitchActive: true,
      }
    );
    expect(killed).toEqual({
      experimentId: "trade_signal_copy_v1",
      variant: "control",
      assigned: false,
      reason: "kill_switch",
    });
  });

  it("computes channel health statuses accurately", () => {
    expect(computeChannelStatus(0, 0, 0, 0)).toBe("no_traffic");
    expect(computeChannelStatus(100, 98, 0, 2)).toBe("healthy");
    expect(computeChannelStatus(100, 90, 0, 10)).toBe("degraded");
    expect(computeChannelStatus(100, 70, 0, 30)).toBe("critical");
  });

  it("records delivery and experiment outcomes via Firestore", async () => {
    mockSetCalls.length = 0;
    const fakeDb = {
      collection: (colName: string) => ({
        doc: (docId: string) => ({
          set: async (data: Record<string, unknown>) => {
            mockSetCalls.push({ collection: colName, docId, data });
          },
        }),
      }),
    } as unknown as FirebaseFirestore.Firestore;

    await recordNotificationDeliveryOutcome(fakeDb, {
      channel: "email",
      source: "custom_alert",
      outcome: "queued",
      now: new Date("2026-12-22T01:00:00Z"),
    });
    await recordNotificationExperimentOutcome(fakeDb, {
      experimentId: "trade_signal_copy_v1",
      variant: "concise",
      outcome: "provider_accepted",
      now: new Date("2026-12-22T01:00:00Z"),
    });

    expect(mockSetCalls.length).toBe(2);
    expect(mockSetCalls[0].collection).toBe(NOTIFICATION_METRICS_COLLECTION);
    expect(mockSetCalls[0].docId).toBe("2026-12-22");
    expect(containsSensitivePayloadFields(mockSetCalls[0].data)).toBe(false);
    expect(mockSetCalls[1].docId).toBe("trade_signal_copy_v1_2026-12-22");
    expect(containsSensitivePayloadFields(mockSetCalls[1].data)).toBe(false);
  });
});

describe("getNotificationDeliveryHealth callable", () => {
  it("rejects unauthenticated requests", async () => {
    const callFn = () =>
      (getNotificationDeliveryHealth as any).run({
        auth: null,
        data: {},
      });
    await expect(callFn()).rejects.toThrow(HttpsError);
    await expect(callFn()).rejects.toMatchObject({ code: "unauthenticated" });
  });

  it("rejects non-admin callers", async () => {
    const callFn = () =>
      (getNotificationDeliveryHealth as any).run({
        auth: { uid: "user-1", token: {} },
        data: {},
      });
    await expect(callFn()).rejects.toMatchObject({ code: "permission-denied" });
  });

  it("validates days and channel inputs", async () => {
    await expect(
      (getNotificationDeliveryHealth as any).run({
        auth: { uid: "admin-1", token: { role: "admin" } },
        data: { days: 999 },
      })
    ).rejects.toMatchObject({ code: "invalid-argument" });

    await expect(
      (getNotificationDeliveryHealth as any).run({
        auth: { uid: "admin-1", token: { role: "admin" } },
        data: { channel: "pigeon" },
      })
    ).rejects.toMatchObject({ code: "invalid-argument" });

    await expect(
      (getNotificationDeliveryHealth as any).run({
        auth: { uid: "admin-1", token: { role: "admin" } },
        data: { experimentId: "INVALID-ID!" },
      })
    ).rejects.toMatchObject({ code: "invalid-argument" });
  });

  it("aggregates daily buckets for admin callers", async () => {
    mockDocs.clear();
    const today = formatDateBucket(new Date());
    mockDocs.set(`${NOTIFICATION_METRICS_COLLECTION}/${today}`, {
      byChannel: {
        push: {
          attempted: 10,
          provider_accepted: 9,
          queued: 0,
          suppressed: 2,
          suppressed_quiet_hours: 2,
          failed: 1,
        },
        email: {
          attempted: 3,
          provider_accepted: 0,
          queued: 3,
          suppressed: 1,
          suppressed_critical_gate: 1,
          failed: 0,
        },
      },
      failureCategories: {
        unregistered_token: 1,
      },
    });
    mockDocs.set(
      `notification_experiment_metrics/trade_signal_copy_v1_${today}`,
      {
        variants: {
          control: { provider_accepted: 4 },
          concise: { provider_accepted: 5 },
        },
      }
    );

    const result = await (getNotificationDeliveryHealth as any).run({
      auth: { uid: "admin-1", token: { role: "admin" } },
      data: { days: 1 },
    });

    expect(result.windowDays).toBe(1);
    expect(result.deliveryBoundary).toBe(NOTIFICATION_DELIVERY_BOUNDARY);
    expect(result.confirmedDeviceDisplaySupported).toBe(false);
    expect(result.retention.policyDays).toBe(30);
    expect(result.totals.attempted).toBe(13);
    expect(result.totals.providerAccepted).toBe(9);
    expect(result.totals.queued).toBe(3);
    expect(result.totals.suppressed).toBe(3);
    expect(result.totals.failed).toBe(1);
    expect(result.totals.suppressedBreakdown).toEqual({
      suppressed_quiet_hours: 2,
      suppressed_critical_gate: 1,
    });
    expect(result.failureCategories).toEqual({ unregistered_token: 1 });
    expect(result.experiments.length).toBe(1);
    expect(result.experiments[0].experimentId).toBe("trade_signal_copy_v1");
  });
});
