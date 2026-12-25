import { onCall, HttpsError } from "firebase-functions/v2/https";
import { defineSecret } from "firebase-functions/params";
import { getFirestore, FieldValue } from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";
import fetch from "node-fetch";

const githubTokenSecret = defineSecret("GITHUB_TOKEN");

const GITHUB_OWNER = "CIInc";
const GITHUB_REPO = "robinhood-options-mobile";
const GITHUB_API_URL =
  `https://api.github.com/repos/${GITHUB_OWNER}/${GITHUB_REPO}/issues`;

export const MIN_TITLE_LENGTH = 4;
export const MAX_TITLE_LENGTH = 140;
export const MIN_BODY_LENGTH = 10;
export const MAX_BODY_LENGTH = 4000;
export const MAX_METADATA_VALUE_LENGTH = 120;
export const RATE_LIMIT_MAX_REQUESTS = 5;
export const RATE_LIMIT_WINDOW_MS = 60 * 60 * 1000;

export type FeedbackType = "bug" | "enhancement";

const ALLOWED_TYPES = new Set<string>(["bug", "enhancement"]);

export const ALLOWED_METADATA_KEYS = new Set<string>([
  "appVersion",
  "buildNumber",
  "platform",
  "osVersion",
  "deviceModel",
  "themeMode",
  "locale",
]);

const METADATA_LABELS: Record<string, string> = {
  appVersion: "App Version",
  buildNumber: "Build Number",
  platform: "Platform",
  osVersion: "OS Version",
  deviceModel: "Device Model",
  themeMode: "Theme",
  locale: "Locale",
};

export interface ValidatedFeedbackInput {
  type: FeedbackType;
  title: string;
  description: string;
  includeMetadata: boolean;
  metadata: Record<string, string>;
}

/**
 * Redacts obvious credential or API token patterns as defense in depth.
 * @param {string} value Raw text supplied by the caller.
 * @return {string} Redacted text.
 */
export function redactSensitiveText(value: string): string {
  return value
    .replace(/\bgh[pousr]_[A-Za-z0-9_]{16,}\b/g, "[REDACTED_TOKEN]")
    .replace(/\bgithub_pat_[A-Za-z0-9_]{16,}\b/g, "[REDACTED_TOKEN]")
    .replace(/\bAIza[A-Za-z0-9_-]{20,}\b/g, "[REDACTED_KEY]")
    .replace(/\bsk-[A-Za-z0-9_-]{20,}\b/g, "[REDACTED_KEY]")
    .replace(/\bBearer\s+[A-Za-z0-9._-]{16,}\b/gi, "Bearer [REDACTED]");
}

/**
 * Sanitizes a single-line string by stripping control characters and trimming.
 * @param {string} input Raw input string.
 * @return {string} Clean single-line string.
 */
export function sanitizeSingleLine(input: string): string {
  return redactSensitiveText(input)
    .replace(/[\r\n\t]+/g, " ")
    // eslint-disable-next-line no-control-regex
    .replace(/[\u0000-\u001F\u007F]/g, "")
    .replace(/\s{2,}/g, " ")
    .trim();
}

/**
 * Sanitizes a multi-line string while preserving standard line breaks.
 * @param {string} input Raw multi-line string.
 * @return {string} Clean multi-line string.
 */
export function sanitizeMultiLine(input: string): string {
  return redactSensitiveText(input)
    .replace(/\r\n/g, "\n")
    .replace(/\r/g, "\n")
    // eslint-disable-next-line no-control-regex
    .replace(/[\u0000-\u0008\u000B\u000C\u000E-\u001F\u007F]/g, "")
    .trim();
}

/**
 * Checks whether a value is a plain non-null, non-array object.
 * @param {unknown} value Candidate value.
 * @return {boolean} True if value is a plain object.
 */
function isPlainObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

/**
 * Validates and sanitizes client-submitted GitHub feedback payload.
 * @param {unknown} data Untrusted callable payload.
 * @return {ValidatedFeedbackInput} Sanitized feedback object.
 */
export function validateFeedbackInput(data: unknown): ValidatedFeedbackInput {
  if (!isPlainObject(data)) {
    throw new HttpsError("invalid-argument", "Invalid feedback payload.");
  }

  const rawType = data.type;
  if (typeof rawType !== "string" || !ALLOWED_TYPES.has(rawType)) {
    throw new HttpsError(
      "invalid-argument",
      "Feedback type must be 'bug' or 'enhancement'."
    );
  }
  const type = rawType as FeedbackType;

  const rawTitle = data.title;
  if (typeof rawTitle !== "string") {
    throw new HttpsError("invalid-argument", "Title must be a string.");
  }
  const title = sanitizeSingleLine(rawTitle);
  if (title.length < MIN_TITLE_LENGTH || title.length > MAX_TITLE_LENGTH) {
    throw new HttpsError(
      "invalid-argument",
      `Title must be between ${MIN_TITLE_LENGTH} and ` +
      `${MAX_TITLE_LENGTH} characters.`
    );
  }

  const rawDescription = data.description;
  if (typeof rawDescription !== "string") {
    throw new HttpsError(
      "invalid-argument",
      "Description must be a string."
    );
  }
  const description = sanitizeMultiLine(rawDescription);
  if (
    description.length < MIN_BODY_LENGTH ||
    description.length > MAX_BODY_LENGTH
  ) {
    throw new HttpsError(
      "invalid-argument",
      `Description must be between ${MIN_BODY_LENGTH} and ` +
      `${MAX_BODY_LENGTH} characters.`
    );
  }

  const includeMetadata = data.includeMetadata === true;
  if (
    data.includeMetadata !== undefined &&
    typeof data.includeMetadata !== "boolean"
  ) {
    throw new HttpsError(
      "invalid-argument",
      "includeMetadata must be a boolean."
    );
  }

  const metadata: Record<string, string> = {};
  if (data.metadata !== undefined && data.metadata !== null) {
    if (!isPlainObject(data.metadata)) {
      throw new HttpsError(
        "invalid-argument",
        "Metadata must be a key-value object."
      );
    }
    if (includeMetadata) {
      for (const [key, value] of Object.entries(data.metadata)) {
        if (!ALLOWED_METADATA_KEYS.has(key)) {
          throw new HttpsError(
            "invalid-argument",
            `Disallowed metadata field: ${key}.`
          );
        }
        if (typeof value !== "string") {
          throw new HttpsError(
            "invalid-argument",
            `Metadata field '${key}' must be a string.`
          );
        }
        const cleaned = sanitizeSingleLine(value).slice(
          0,
          MAX_METADATA_VALUE_LENGTH
        );
        if (cleaned.length > 0) {
          metadata[key] = cleaned;
        }
      }
    }
  }

  return {
    type,
    title,
    description,
    includeMetadata,
    metadata,
  };
}

/**
 * Escapes backslashes and markdown table pipe characters for safe rendering.
 * @param {string} value Raw cell value.
 * @return {string} Escaped cell value.
 */
function escapeTableCell(value: string): string {
  return value.replace(/\\/g, "\\\\").replace(/\|/g, "\\|");
}

/**
 * Formats the GitHub issue body markdown from validated feedback input.
 * @param {ValidatedFeedbackInput} input Validated feedback payload.
 * @return {string} Markdown body for the GitHub issue.
 */
export function buildGitHubIssueBody(input: ValidatedFeedbackInput): string {
  const heading = input.type === "bug" ? "Bug Report" : "Feature Request";
  const sections: string[] = [
    `### ${heading}`,
    "",
    input.description,
  ];

  const metaEntries = Object.entries(input.metadata);
  if (input.includeMetadata && metaEntries.length > 0) {
    sections.push(
      "",
      "### Environment (Opt-In Diagnostic Metadata)",
      "",
      "| Field | Value |",
      "| --- | --- |"
    );
    for (const [key, value] of metaEntries) {
      const label = METADATA_LABELS[key] ?? key;
      sections.push(`| ${label} | ${escapeTableCell(value)} |`);
    }
  }

  sections.push(
    "",
    "---",
    "_Submitted via RealizeAlpha in-app feedback. " +
    "Zero credentials, emails, or account/balance data attached._"
  );

  return sections.join("\n");
}

/**
 * Enforces per-user sliding-window rate limiting in Firestore.
 * @param {string} uid Authenticated user ID.
 * @param {number} now Current timestamp in milliseconds.
 */
async function enforceRateLimit(uid: string, now: number): Promise<void> {
  const db = getFirestore();
  const limitRef = db.collection("feedback_rate_limits").doc(uid);

  await db.runTransaction(async (tx) => {
    const snap = await tx.get(limitRef);
    const existing = snap.exists ? snap.data() : undefined;
    const windowStartMs =
      typeof existing?.windowStartMs === "number" ?
        existing.windowStartMs :
        0;
    const count =
      typeof existing?.count === "number" ? existing.count : 0;

    if (!existing || now - windowStartMs >= RATE_LIMIT_WINDOW_MS) {
      tx.set(limitRef, {
        windowStartMs: now,
        count: 1,
        updatedAt: FieldValue.serverTimestamp(),
      });
      return;
    }

    if (count >= RATE_LIMIT_MAX_REQUESTS) {
      throw new HttpsError(
        "resource-exhausted",
        "Too many feedback submissions. Please try again later."
      );
    }

    tx.set(limitRef, {
      windowStartMs,
      count: count + 1,
      updatedAt: FieldValue.serverTimestamp(),
    });
  });
}

/**
 * Callable Cloud Function to submit a Bug Report or Feature Request to GitHub.
 * Requires authentication, validates input, enforces per-user Firestore rate
 * limiting, and uses GITHUB_TOKEN stored in Google Cloud Secret Manager.
 */
export const submitGitHubIssue = onCall(
  {
    secrets: [githubTokenSecret],
    invoker: "public",
  },
  async (request) => {
    if (!request.auth || !request.auth.uid) {
      throw new HttpsError(
        "unauthenticated",
        "You must be signed in to submit feedback."
      );
    }

    const uid = request.auth.uid;
    const validated = validateFeedbackInput(request.data);

    let token = "";
    try {
      token = (githubTokenSecret.value() || "").trim();
    } catch {
      token = "";
    }

    if (!token) {
      logger.warn("GITHUB_TOKEN secret is not configured.");
      throw new HttpsError(
        "failed-precondition",
        "GitHub feedback integration is not configured yet. " +
        "Please open your report directly in GitHub."
      );
    }

    await enforceRateLimit(uid, Date.now());

    const issueBody = buildGitHubIssueBody(validated);
    const response = await fetch(GITHUB_API_URL, {
      method: "POST",
      headers: {
        "Authorization": `Bearer ${token}`,
        "Accept": "application/vnd.github+json",
        "Content-Type": "application/json",
        "User-Agent": "RealizeAlpha-Feedback-Bot",
        "X-GitHub-Api-Version": "2022-11-28",
      },
      body: JSON.stringify({
        title: validated.title,
        body: issueBody,
        labels: [validated.type],
      }),
    });

    if (!response.ok) {
      logger.error("GitHub issue creation failed", {
        status: response.status,
        type: validated.type,
      });
      if (response.status === 401 || response.status === 403) {
        throw new HttpsError(
          "failed-precondition",
          "GitHub integration is temporarily unavailable. " +
          "Please open your report directly in GitHub."
        );
      }
      if (response.status === 429) {
        throw new HttpsError(
          "resource-exhausted",
          "GitHub rate limit reached. Please try again later."
        );
      }
      throw new HttpsError(
        "internal",
        "Unable to submit issue to GitHub right now."
      );
    }

    const created = (await response.json()) as {
      number?: number;
      html_url?: string;
    };

    const issueNumber = typeof created.number === "number" ?
      created.number :
      null;
    const issueUrl = typeof created.html_url === "string" ?
      created.html_url :
      `https://github.com/${GITHUB_OWNER}/${GITHUB_REPO}/issues`;

    try {
      await getFirestore().collection("feedback_submissions").add({
        uid,
        issueNumber,
        issueUrl,
        type: validated.type,
        includeMetadata: validated.includeMetadata,
        createdAt: FieldValue.serverTimestamp(),
      });
    } catch (auditErr) {
      logger.warn("Failed to record feedback audit document", {
        issueNumber,
        error: auditErr instanceof Error ? auditErr.message : String(auditErr),
      });
    }

    return {
      issueNumber,
      issueUrl,
      title: validated.title,
      type: validated.type,
    };
  }
);
