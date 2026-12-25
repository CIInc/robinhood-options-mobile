import { beforeEach, describe, expect, jest, test } from "@jest/globals";
import { HttpsError } from "firebase-functions/v2/https";

let mockSecretValue = "ghp_mocksecretvalue1234567890";
let mockSecretThrows = false;
const mockRateLimitDocs = new Map<string, Record<string, unknown>>();
const mockAuditDocs: Array<Record<string, unknown>> = [];

const mockFetch = jest.fn<typeof fetch>();

jest.mock("node-fetch", () => ({
  __esModule: true,
  default: (...args: Parameters<typeof fetch>) => mockFetch(...args),
}));

jest.mock("firebase-functions/params", () => ({
  defineSecret: () => ({
    value: () => {
      if (mockSecretThrows) {
        throw new Error("Secret unavailable");
      }
      return mockSecretValue;
    },
  }),
}));

jest.mock("firebase-admin/firestore", () => ({
  FieldValue: {
    serverTimestamp: () => "SERVER_TIMESTAMP",
  },
  getFirestore: () => ({
    collection: (name: string) => {
      if (name === "feedback_rate_limits") {
        return {
          doc: (id: string) => ({ __path: `${name}/${id}`, id }),
        };
      }
      if (name === "feedback_submissions") {
        return {
          add: async (data: Record<string, unknown>) => {
            mockAuditDocs.push(data);
            return { id: `audit_${mockAuditDocs.length}` };
          },
        };
      }
      throw new Error(`Unexpected collection: ${name}`);
    },
    runTransaction: async (
      fn: (tx: {
        get: (ref: { id: string }) => Promise<{
          exists: boolean;
          data: () => Record<string, unknown> | undefined;
        }>;
        set: (ref: { id: string }, data: Record<string, unknown>) => void;
      }) => Promise<void>
    ) => {
      const tx = {
        get: async (ref: { id: string }) => {
          const data = mockRateLimitDocs.get(ref.id);
          return {
            exists: data !== undefined,
            data: () => data,
          };
        },
        set: (ref: { id: string }, data: Record<string, unknown>) => {
          mockRateLimitDocs.set(ref.id, data);
        },
      };
      await fn(tx);
    },
  }),
}));

import {
  buildGitHubIssueBody,
  MAX_BODY_LENGTH,
  MAX_TITLE_LENGTH,
  RATE_LIMIT_MAX_REQUESTS,
  RATE_LIMIT_WINDOW_MS,
  redactSensitiveText,
  submitGitHubIssue,
  validateFeedbackInput,
} from "../src/github-feedback";

const runCallable = (req: unknown) =>
  (submitGitHubIssue as unknown as {
    run: (r: unknown) => Promise<{
      issueNumber: number | null;
      issueUrl: string;
      title: string;
      type: string;
    }>;
  }).run(req);

describe("github-feedback validation & sanitization", () => {
  test("redacts obvious token/key patterns", () => {
    const raw =
      "token=ghp_1234567890abcdefghij key=AIzaSyA1234567890abcdefghij " +
      "Bearer abcdefghijklmnopqrstuvwxyz";
    const redacted = redactSensitiveText(raw);
    expect(redacted).not.toContain("ghp_1234567890abcdefghij");
    expect(redacted).not.toContain("AIzaSyA1234567890abcdefghij");
    expect(redacted).not.toContain("abcdefghijklmnopqrstuvwxyz");
    expect(redacted).toContain("[REDACTED_TOKEN]");
    expect(redacted).toContain("[REDACTED_KEY]");
    expect(redacted).toContain("Bearer [REDACTED]");
  });

  test("rejects disallowed metadata keys", () => {
    expect(() =>
      validateFeedbackInput({
        type: "bug",
        title: "Crash on chart",
        description: "The chart crashes when I drag horizontally.",
        includeMetadata: true,
        metadata: {
          appVersion: "0.71.11",
          email: "user@example.com",
        },
      })
    ).toThrow(HttpsError);
  });

  test("strips metadata when includeMetadata is false", () => {
    const validated = validateFeedbackInput({
      type: "enhancement",
      title: "Add keyboard shortcuts",
      description: "Please add shortcuts for switching tabs quickly.",
      includeMetadata: false,
      metadata: {
        appVersion: "0.71.11",
      },
    });
    expect(validated.includeMetadata).toBe(false);
    expect(validated.metadata).toEqual({});
  });

  test("rejects invalid type, title, or description length", () => {
    expect(() =>
      validateFeedbackInput({
        type: "question",
        title: "Valid title",
        description: "This is a valid description body.",
      })
    ).toThrow(HttpsError);

    expect(() =>
      validateFeedbackInput({
        type: "bug",
        title: "a".repeat(MAX_TITLE_LENGTH + 1),
        description: "This is a valid description body.",
      })
    ).toThrow(HttpsError);

    expect(() =>
      validateFeedbackInput({
        type: "bug",
        title: "Valid title",
        description: "x".repeat(MAX_BODY_LENGTH + 1),
      })
    ).toThrow(HttpsError);
  });

  test("builds markdown body with opt-in environment table", () => {
    const body = buildGitHubIssueBody({
      type: "bug",
      title: "Overflow on narrow screen",
      description: "Header overflows at 320px width.",
      includeMetadata: true,
      metadata: {
        appVersion: "0.71.11",
        platform: "iOS",
      },
    });
    expect(body).toContain("### Bug Report");
    expect(body).toContain("### Environment (Opt-In Diagnostic Metadata)");
    expect(body).toContain("| App Version | 0.71.11 |");
    expect(body).toContain("| Platform | iOS |");
    expect(body).toContain("Zero credentials, emails, or account/balance data");
  });
});

describe("submitGitHubIssue callable", () => {
  beforeEach(() => {
    mockSecretValue = "ghp_mocksecretvalue1234567890";
    mockSecretThrows = false;
    mockRateLimitDocs.clear();
    mockAuditDocs.length = 0;
    mockFetch.mockReset();
  });

  test("rejects unauthenticated callers", async () => {
    await expect(
      runCallable({
        auth: null,
        data: {
          type: "bug",
          title: "Test issue",
          description: "Detailed steps to reproduce the issue.",
        },
      })
    ).rejects.toMatchObject({ code: "unauthenticated" });
  });

  test("fails cleanly without consuming rate limit when secret missing",
    async () => {
      mockSecretValue = "";
      await expect(
        runCallable({
          auth: { uid: "user-1" },
          data: {
            type: "bug",
            title: "Test issue",
            description: "Detailed steps to reproduce the issue.",
          },
        })
      ).rejects.toMatchObject({ code: "failed-precondition" });
      expect(mockRateLimitDocs.size).toBe(0);
    });

  test("creates issue with bug/enhancement label and writes audit doc",
    async () => {
      mockFetch.mockResolvedValue({
        ok: true,
        status: 201,
        json: async () => ({
          number: 421,
          html_url:
            "https://github.com/CIInc/robinhood-options-mobile/issues/421",
        }),
      } as unknown as Response);

      const res = await runCallable({
        auth: { uid: "user-1" },
        data: {
          type: "enhancement",
          title: "Add CSV export for journal",
          description: "Allow exporting trade notes as CSV.",
          includeMetadata: true,
          metadata: {
            appVersion: "0.71.11",
            buildNumber: "252",
            platform: "iOS",
            themeMode: "dark",
          },
        },
      });

      expect(res).toEqual({
        issueNumber: 421,
        issueUrl:
          "https://github.com/CIInc/robinhood-options-mobile/issues/421",
        title: "Add CSV export for journal",
        type: "enhancement",
      });
      expect(mockFetch).toHaveBeenCalledTimes(1);
      const [url, init] = mockFetch.mock.calls[0];
      expect(url).toBe(
        "https://api.github.com/repos/CIInc/robinhood-options-mobile/issues"
      );
      const payload = JSON.parse(String(init?.body));
      expect(payload.labels).toEqual(["enhancement"]);
      expect(payload.body).toContain("| App Version | 0.71.11 |");
      expect(mockAuditDocs).toHaveLength(1);
      expect(mockAuditDocs[0]).toMatchObject({
        uid: "user-1",
        issueNumber: 421,
        type: "enhancement",
        includeMetadata: true,
      });
    });

  test("enforces per-user rate limit within window", async () => {
    mockRateLimitDocs.set("user-rl", {
      windowStartMs: Date.now(),
      count: RATE_LIMIT_MAX_REQUESTS,
    });

    await expect(
      runCallable({
        auth: { uid: "user-rl" },
        data: {
          type: "bug",
          title: "Too many reports",
          description: "This submission should be rate limited.",
        },
      })
    ).rejects.toMatchObject({ code: "resource-exhausted" });
    expect(mockFetch).not.toHaveBeenCalled();
  });

  test("resets rate limit after window expires", async () => {
    mockRateLimitDocs.set("user-rl", {
      windowStartMs: Date.now() - RATE_LIMIT_WINDOW_MS - 1000,
      count: RATE_LIMIT_MAX_REQUESTS,
    });
    mockFetch.mockResolvedValue({
      ok: true,
      status: 201,
      json: async () => ({
        number: 500,
        html_url:
          "https://github.com/CIInc/robinhood-options-mobile/issues/500",
      }),
    } as unknown as Response);

    const res = await runCallable({
      auth: { uid: "user-rl" },
      data: {
        type: "bug",
        title: "Window expired",
        description: "This submission should succeed cleanly.",
      },
    });
    expect(res.issueNumber).toBe(500);
    expect(mockRateLimitDocs.get("user-rl")?.count).toBe(1);
  });

  test("maps GitHub 403 to failed-precondition", async () => {
    mockFetch.mockResolvedValue({
      ok: false,
      status: 403,
      json: async () => ({}),
    } as unknown as Response);

    await expect(
      runCallable({
        auth: { uid: "user-1" },
        data: {
          type: "bug",
          title: "Permission error test",
          description: "Simulates invalid or expired GitHub token.",
        },
      })
    ).rejects.toMatchObject({ code: "failed-precondition" });
  });
});
