import { describe, expect, test, jest } from "@jest/globals";
import { HttpsError } from "firebase-functions/v2/https";

const mockSendEachForMulticast = jest.fn(async (message: unknown) => {
  expect(message).toBeDefined();
  return {
    successCount: 1,
    failureCount: 0,
    responses: [{ success: true }],
  };
});

jest.mock("firebase-admin/firestore", () => ({
  getFirestore: () => ({
    collection: () => ({
      doc: () => ({
        get: jest.fn(async () => ({
          exists: true,
          data: () => ({
            agenticTradingConfig: {
              notifyOnBuy: true,
              notifyOnMissedExit: true,
            },
            devices: [
              { fcmToken: "fcm_token_123" },
              { fcmToken: "fcm_token_123" },
            ],
          }),
        })),
        set: jest.fn(async () => undefined),
        collection: () => ({
          add: jest.fn(async () => ({ id: "notif_123" })),
        }),
      }),
    }),
  }),
  FieldValue: {
    serverTimestamp: () => "TIMESTAMP",
    increment: (n: number) => ({ __increment: n }),
  },
  Timestamp: {
    fromMillis: (ms: number) => ({ __millis: ms }),
  },
}));

jest.mock("firebase-admin/messaging", () => ({
  getMessaging: () => ({
    sendEachForMulticast: mockSendEachForMulticast,
  }),
}));

// Import function under test after mocks
import { sendAgenticTradeNotification } from
  "../src/agentic-trading-notifications";

describe("sendAgenticTradeNotification Security Checks", () => {
  test("rejects unauthenticated request", async () => {
    const unauthenticatedRequest = {
      auth: null,
      data: { userId: "user1", type: "buy" },
    };

    const callFn = () =>
      (sendAgenticTradeNotification as any).run(unauthenticatedRequest);

    await expect(callFn()).rejects.toThrow(HttpsError);
    await expect(callFn()).rejects.toMatchObject({
      code: "unauthenticated",
    });
  });

  test("rejects request with missing required fields", async () => {
    const invalidRequest = {
      auth: { uid: "user1", token: {} },
      data: { userId: "user1" }, // missing type
    };

    const callFn = () =>
      (sendAgenticTradeNotification as any).run(invalidRequest);

    await expect(callFn()).rejects.toMatchObject({
      code: "invalid-argument",
    });
  });

  test("rejects non-admin cross-user notification attempt", async () => {
    const crossUserRequest = {
      auth: { uid: "user1", token: {} },
      data: {
        userId: "user2",
        type: "buy",
        symbol: "AAPL",
        price: 150,
        quantity: 10,
      },
    };

    const callFn = () =>
      (sendAgenticTradeNotification as any).run(crossUserRequest);

    await expect(callFn()).rejects.toMatchObject({
      code: "permission-denied",
    });
  });

  test("allows user to trigger notification for own account", async () => {
    mockSendEachForMulticast.mockClear();
    const validRequest = {
      auth: { uid: "user1", token: {} },
      data: {
        userId: "user1",
        type: "buy",
        symbol: "AAPL",
        price: 150,
        quantity: 10,
      },
    };

    const response = await (sendAgenticTradeNotification as any).run(
      validRequest
    );

    expect(response).toEqual({
      success: true,
      successCount: 1,
      failureCount: 0,
    });
    const message = mockSendEachForMulticast.mock.calls[0][0] as {
      tokens: string[];
    };
    expect(message.tokens).toEqual(["fcm_token_123"]);
  });

  test("sends a missed market-close exit notification", async () => {
    const response = await (sendAgenticTradeNotification as any).run({
      auth: { uid: "user1", token: {} },
      data: {
        userId: "user1",
        type: "missed_exit",
        symbol: "AAPL",
        isPaperTrade: true,
      },
    });

    expect(response).toEqual({
      success: true,
      successCount: 1,
      failureCount: 0,
    });
  });

  test("sends auto-sell notification with SELL history metadata", async () => {
    mockSendEachForMulticast.mockClear();

    await (sendAgenticTradeNotification as any).run({
      auth: { uid: "user1", token: {} },
      data: {
        userId: "user1",
        type: "sell",
        action: "SELL",
        symbol: "AAPL",
        quantity: 10,
        price: 155,
        profitLoss: 50,
      },
    });

    const message = mockSendEachForMulticast.mock.calls[0][0] as {
      notification: { title: string };
      data: Record<string, string>;
    };
    expect(message.notification.title).toContain("Auto-Sell: AAPL");
    expect(message.data.eventType).toBe("sell");
    expect(message.data.action).toBe("SELL");
  });

  test("sends batched auto-sell summary when exit alerts are enabled",
    async () => {
      mockSendEachForMulticast.mockClear();

      await (sendAgenticTradeNotification as any).run({
        auth: { uid: "user1", token: {} },
        data: {
          userId: "user1",
          type: "sell_summary",
          dailyStats: {
            totalTrades: 4,
            wins: 3,
            losses: 1,
            totalPnL: 125,
          },
        },
      });

      const message = mockSendEachForMulticast.mock.calls[0][0] as {
        notification: { title: string; body: string };
        data: Record<string, string>;
      };
      expect(message.notification.title).toContain("Auto-Sell Summary");
      expect(message.notification.body).toContain("4 exits");
      expect(message.data.eventType).toBe("sell_summary");
    });

  test("allows admin to trigger notification for another user", async () => {
    const adminRequest = {
      auth: { uid: "admin1", token: { role: "admin" } },
      data: {
        userId: "user2",
        type: "buy",
        symbol: "AAPL",
        price: 150,
        quantity: 10,
      },
    };

    const response = await (sendAgenticTradeNotification as any).run(
      adminRequest
    );

    expect(response).toEqual({
      success: true,
      successCount: 1,
      failureCount: 0,
    });
  });

  test("sends pending_approval notification with AGENTIC_APPROVAL metadata",
    async () => {
      const response = await (sendAgenticTradeNotification as any).run({
        auth: { uid: "user1", token: {} },
        data: {
          userId: "user1",
          type: "pending_approval",
          symbol: "NVDA",
          action: "BUY",
          quantity: 4,
          price: 140.5,
          proposalId: "prop_123",
          confidence: 84,
          stopLossPrice: 133.48,
          takeProfitPrice: 154.55,
          isPaperTrade: true,
        },
      });

      expect(response).toEqual({
        success: true,
        successCount: 1,
        failureCount: 0,
      });
    });
});
