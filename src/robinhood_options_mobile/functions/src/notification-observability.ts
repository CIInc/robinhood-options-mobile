/**
 * Notification Delivery Observability & Content Experiments
 *
 * Records bounded, privacy-safe aggregate delivery metrics by channel, source,
 * and outcome without logging or persisting symbols, prices, quantities,
 * balances, credentials, FCM tokens, or raw user payloads.
 *
 * Explicitly distinguishes provider acceptance (FCM) and external queue writes
 * (mail_queue, sms_queue, webhook_queue, in-app Firestore records) from
 * confirmed device display.
 */

import * as crypto from "crypto";
import * as logger from "firebase-functions/logger";
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import {
  getFirestore,
  Firestore,
  FieldValue,
  Timestamp,
} from "firebase-admin/firestore";
import { initializeApp, getApps } from "firebase-admin/app";

if (getApps().length === 0) {
  initializeApp();
}

export const NOTIFICATION_METRICS_COLLECTION = "notification_delivery_metrics";
export const NOTIFICATION_EXPERIMENT_METRICS_COLLECTION =
  "notification_experiment_metrics";
export const NOTIFICATION_METRICS_RETENTION_DAYS = 30;
export const NOTIFICATION_PRUNING_SCHEDULE = "every 24 hours";
export const NOTIFICATION_DELIVERY_BOUNDARY =
  "provider_accepted_or_queued_only";

export const NOTIFICATION_CHANNELS = [
  "push",
  "in_app",
  "email",
  "sms",
  "webhook",
] as const;

export type NotificationChannel = (typeof NOTIFICATION_CHANNELS)[number];

export const NOTIFICATION_SOURCES = [
  "trade_signal",
  "custom_alert",
  "options_flow",
  "agentic_trade",
] as const;

export type NotificationSource = (typeof NOTIFICATION_SOURCES)[number];

export const NOTIFICATION_OUTCOMES = [
  "attempted",
  "provider_accepted",
  "queued",
  "suppressed_quiet_hours",
  "suppressed_cooldown",
  "suppressed_capped",
  "suppressed_disabled",
  "suppressed_no_tokens",
  "suppressed_critical_gate",
  "failed",
] as const;

export type NotificationOutcome = (typeof NOTIFICATION_OUTCOMES)[number];

export const NOTIFICATION_FAILURE_CATEGORIES = [
  "invalid_token",
  "unregistered_token",
  "quota_exceeded",
  "provider_unavailable",
  "queue_write_error",
  "permission_error",
  "unknown_error",
] as const;

export type NotificationFailureCategory =
  (typeof NOTIFICATION_FAILURE_CATEGORIES)[number];

export type ExperimentVariant = "control" | "concise";

export interface NotificationExperimentDefinition {
  id: string;
  controlVariant: ExperimentVariant;
  treatmentVariant: ExperimentVariant;
  trafficPercent: number;
}

export const NOTIFICATION_EXPERIMENTS: Record<
  string,
  NotificationExperimentDefinition
> = {
  trade_signal_copy_v1: {
    id: "trade_signal_copy_v1",
    controlVariant: "control",
    treatmentVariant: "concise",
    trafficPercent: 50,
  },
};

export interface NotificationExperimentSettings {
  contentExperimentsEnabled?: boolean;
  experimentOptOut?: boolean;
}

export interface ExperimentAssignment {
  experimentId: string;
  variant: ExperimentVariant;
  assigned: boolean;
  reason: "assigned" | "opted_out" | "kill_switch" | "unknown_experiment";
}

export interface DeliveryOutcomeRecord {
  channel: NotificationChannel;
  source: NotificationSource;
  outcome: NotificationOutcome;
  count?: number;
  failureCategory?: NotificationFailureCategory;
  now?: Date;
}

export interface ExperimentOutcomeRecord {
  experimentId: string;
  variant: ExperimentVariant;
  outcome: "attempted" | "provider_accepted" | "queued" | "suppressed" |
    "failed";
  count?: number;
  now?: Date;
}

export interface ChannelHealthSummary {
  channel: NotificationChannel;
  attempted: number;
  providerAccepted: number;
  queued: number;
  suppressed: number;
  failed: number;
  providerAcceptRate: number | null;
  status: "healthy" | "degraded" | "critical" | "no_traffic";
}

export interface ExperimentHealthSummary {
  experimentId: string;
  variants: Record<string, Record<string, number>>;
}

export interface NotificationDeliveryHealthResponse {
  windowDays: number;
  generatedAt: string;
  deliveryBoundary: typeof NOTIFICATION_DELIVERY_BOUNDARY;
  confirmedDeviceDisplaySupported: false;
  retention: {
    policyDays: number;
    pruningSchedule: string;
    ttlField: "expiresAt";
  };
  totals: {
    attempted: number;
    providerAccepted: number;
    queued: number;
    suppressed: number;
    failed: number;
    suppressedBreakdown: Record<string, number>;
  };
  channels: ChannelHealthSummary[];
  failureCategories: Record<string, number>;
  experiments: ExperimentHealthSummary[];
  killSwitchActive: boolean;
}

const SUPPRESSED_OUTCOMES: ReadonlySet<NotificationOutcome> = new Set([
  "suppressed_quiet_hours",
  "suppressed_cooldown",
  "suppressed_capped",
  "suppressed_disabled",
  "suppressed_no_tokens",
  "suppressed_critical_gate",
]);

const SENSITIVE_FIELD_NAMES = new Set([
  "symbol",
  "ticker",
  "price",
  "currentprice",
  "quantity",
  "balance",
  "equity",
  "buyingpower",
  "profitloss",
  "pnl",
  "token",
  "fcmtoken",
  "accesstoken",
  "refreshtoken",
  "credential",
  "credentials",
  "apikey",
  "email",
  "emailaddress",
  "phone",
  "phonenumber",
  "webhookurl",
  "title",
  "body",
  "payload",
  "message",
]);

/**
 * Format a Date as a UTC YYYY-MM-DD bucket identifier.
 *
 * @param {Date} date Input date
 * @return {string} UTC date bucket string
 */
export function formatDateBucket(date: Date = new Date()): string {
  const year = date.getUTCFullYear();
  const month = String(date.getUTCMonth() + 1).padStart(2, "0");
  const day = String(date.getUTCDate()).padStart(2, "0");
  return `${year}-${month}-${day}`;
}

/**
 * Compute expiration timestamp for a rolling daily bucket.
 *
 * @param {Date} now Reference date
 * @param {number} retentionDays Retention TTL in days
 * @return {Timestamp} Firestore Timestamp for expiration
 */
export function computeBucketExpiry(
  now: Date = new Date(),
  retentionDays: number = NOTIFICATION_METRICS_RETENTION_DAYS
): Timestamp {
  const ms = retentionDays * 24 * 60 * 60 * 1000;
  return Timestamp.fromMillis(now.getTime() + ms);
}

/**
 * Classify a provider or queue error into a bounded, privacy-safe category.
 * Never returns raw error text, tokens, or payloads.
 *
 * @param {unknown} error Caught error object
 * @return {NotificationFailureCategory} Normalized failure category
 */
export function classifyDeliveryFailure(
  error: unknown
): NotificationFailureCategory {
  if (!error || typeof error !== "object") {
    return "unknown_error";
  }

  const errObj = error as { code?: unknown; message?: unknown };
  const code = typeof errObj.code === "string" ? errObj.code.toLowerCase() : "";
  const msg = typeof errObj.message === "string" ?
    errObj.message.toLowerCase() :
    "";

  if (
    code.includes("registration-token-not-registered") ||
    code.includes("not-registered") ||
    msg.includes("not registered")
  ) {
    return "unregistered_token";
  }
  if (
    code.includes("invalid-argument") ||
    code.includes("invalid-registration-token") ||
    msg.includes("invalid registration")
  ) {
    return "invalid_token";
  }
  if (
    code.includes("quota") ||
    code.includes("resource-exhausted") ||
    code.includes("message-rate-exceeded")
  ) {
    return "quota_exceeded";
  }
  if (
    code.includes("unavailable") ||
    code.includes("internal") ||
    code.includes("deadline-exceeded") ||
    code.includes("server-unavailable")
  ) {
    return "provider_unavailable";
  }
  if (
    code.includes("permission-denied") ||
    code.includes("third-party-auth-error") ||
    code.includes("unauthenticated")
  ) {
    return "permission_error";
  }
  if (msg.includes("queue")) {
    return "queue_write_error";
  }

  return "unknown_error";
}

/**
 * Check whether an object contains sensitive field names that must never be
 * persisted in observability or experiment collections.
 *
 * @param {Record<string, unknown>} record Candidate record
 * @param {string|undefined} parentKey Optional parent object key
 * @return {boolean} True if any sensitive key is detected
 */
export function containsSensitivePayloadFields(
  record: Record<string, unknown>,
  parentKey?: string
): boolean {
  for (const key of Object.keys(record)) {
    const normalized = key.toLowerCase().replace(/[_-]/g, "");
    const isChannelBucketKey =
      parentKey === "byChannel" &&
      (NOTIFICATION_CHANNELS as readonly string[]).includes(key);
    if (!isChannelBucketKey && SENSITIVE_FIELD_NAMES.has(normalized)) {
      return true;
    }
    const value = record[key];
    if (
      value &&
      typeof value === "object" &&
      !Array.isArray(value) &&
      !(typeof Timestamp === "function" && value instanceof Timestamp) &&
      containsSensitivePayloadFields(value as Record<string, unknown>, key)
    ) {
      return true;
    }
  }
  return false;
}

/**
 * Check if the global content-experiment kill switch is enabled.
 *
 * @param {boolean|undefined} override Optional explicit override for testing
 * @return {boolean} True when experiments are disabled globally
 */
export function isExperimentKillSwitchActive(override?: boolean): boolean {
  if (override !== undefined) {
    return override;
  }
  return process.env.NOTIFICATION_EXPERIMENTS_KILL_SWITCH === "true";
}

/**
 * Deterministically assign a user to a notification content experiment variant.
 * Strictly isolated to notification copy/formatting metadata; never alters
 * signal generation, RiskGuard checks, or order execution.
 *
 * @param {string} userId User ID for deterministic bucketing
 * @param {string} experimentId Experiment identifier
 * @param {object} options User preferences and kill switch override
 * @return {ExperimentAssignment} Variant assignment result
 */
export function assignContentExperiment(
  userId: string,
  experimentId = "trade_signal_copy_v1",
  options?: {
    settings?: NotificationExperimentSettings;
    killSwitchActive?: boolean;
  }
): ExperimentAssignment {
  const def = NOTIFICATION_EXPERIMENTS[experimentId];
  if (!def) {
    return {
      experimentId,
      variant: "control",
      assigned: false,
      reason: "unknown_experiment",
    };
  }

  if (isExperimentKillSwitchActive(options?.killSwitchActive)) {
    return {
      experimentId: def.id,
      variant: def.controlVariant,
      assigned: false,
      reason: "kill_switch",
    };
  }

  if (
    options?.settings?.experimentOptOut === true ||
    options?.settings?.contentExperimentsEnabled === false
  ) {
    return {
      experimentId: def.id,
      variant: def.controlVariant,
      assigned: false,
      reason: "opted_out",
    };
  }

  const hash = crypto
    .createHash("sha256")
    .update(`${def.id}:${userId}`)
    .digest();
  const bucket = hash.readUInt32BE(0) % 100;
  const variant = bucket < def.trafficPercent ?
    def.treatmentVariant :
    def.controlVariant;

  return {
    experimentId: def.id,
    variant,
    assigned: true,
    reason: "assigned",
  };
}

/**
 * Build a privacy-safe aggregate metric patch for a delivery outcome.
 *
 * @param {DeliveryOutcomeRecord} record Outcome event
 * @return {Record<string, unknown>} Firestore merge payload
 */
export function buildDeliveryMetricUpdate(
  record: DeliveryOutcomeRecord
): Record<string, unknown> {
  const count = record.count ?? 1;
  if (!Number.isFinite(count) || count <= 0) {
    return {};
  }
  const safeCount = Math.floor(count);
  if (safeCount <= 0) {
    return {};
  }

  const now = record.now ?? new Date();
  const dateBucket = formatDateBucket(now);
  const inc = FieldValue.increment(safeCount);
  const isSuppressed = SUPPRESSED_OUTCOMES.has(record.outcome);

  const totalsUpdate: Record<string, unknown> = {
    [record.outcome]: inc,
  };
  if (isSuppressed) {
    totalsUpdate.suppressed = inc;
  }

  const channelUpdate: Record<string, unknown> = {
    [record.outcome]: inc,
  };
  if (isSuppressed) {
    channelUpdate.suppressed = inc;
  }

  const sourceUpdate: Record<string, unknown> = {
    [record.outcome]: inc,
  };
  if (isSuppressed) {
    sourceUpdate.suppressed = inc;
  }

  const update: Record<string, unknown> = {
    dateBucket,
    retentionDays: NOTIFICATION_METRICS_RETENTION_DAYS,
    expiresAt: computeBucketExpiry(now),
    updatedAt: FieldValue.serverTimestamp(),
    deliveryBoundary: NOTIFICATION_DELIVERY_BOUNDARY,
    confirmedDeviceDisplaySupported: false,
    totals: totalsUpdate,
    byChannel: {
      [record.channel]: channelUpdate,
    },
    bySource: {
      [record.source]: sourceUpdate,
    },
  };

  if (record.outcome === "failed") {
    const category = record.failureCategory ?? "unknown_error";
    update.failureCategories = {
      [category]: inc,
    };
  }

  return update;
}

/**
 * Record a bounded, privacy-safe aggregate delivery outcome in Firestore.
 * Errors are logged without tokens or user payloads and never throw to avoid
 * interrupting notification dispatch.
 *
 * @param {Firestore} db Firestore instance
 * @param {DeliveryOutcomeRecord} record Outcome event
 * @return {Promise<void>} Resolves when write completes or is skipped
 */
export async function recordNotificationDeliveryOutcome(
  db: Firestore,
  record: DeliveryOutcomeRecord
): Promise<void> {
  const count = record.count ?? 1;
  if (!Number.isFinite(count) || Math.floor(count) <= 0) {
    return;
  }
  const now = record.now ?? new Date();
  const dateBucket = formatDateBucket(now);
  const update = buildDeliveryMetricUpdate({ ...record, now });
  if (Object.keys(update).length === 0) {
    return;
  }

  try {
    await db
      .collection(NOTIFICATION_METRICS_COLLECTION)
      .doc(dateBucket)
      .set(update, { merge: true });
  } catch (error) {
    logger.warn("Failed to record notification delivery metric", {
      channel: record.channel,
      source: record.source,
      outcome: record.outcome,
      failureCategory: classifyDeliveryFailure(error),
    });
  }
}

/**
 * Record a bounded, privacy-safe aggregate experiment outcome in Firestore.
 *
 * @param {Firestore} db Firestore instance
 * @param {ExperimentOutcomeRecord} record Experiment outcome event
 * @return {Promise<void>} Resolves when write completes or is skipped
 */
export async function recordNotificationExperimentOutcome(
  db: Firestore,
  record: ExperimentOutcomeRecord
): Promise<void> {
  const count = record.count ?? 1;
  if (!Number.isFinite(count) || Math.floor(count) <= 0) {
    return;
  }
  if (!/^[a-z0-9_]{3,64}$/.test(record.experimentId)) {
    return;
  }
  const now = record.now ?? new Date();
  const dateBucket = formatDateBucket(now);
  const docId = `${record.experimentId}_${dateBucket}`;
  const inc = FieldValue.increment(Math.floor(count));

  try {
    await db
      .collection(NOTIFICATION_EXPERIMENT_METRICS_COLLECTION)
      .doc(docId)
      .set(
        {
          experimentId: record.experimentId,
          dateBucket,
          retentionDays: NOTIFICATION_METRICS_RETENTION_DAYS,
          expiresAt: computeBucketExpiry(now),
          updatedAt: FieldValue.serverTimestamp(),
          variants: {
            [record.variant]: {
              [record.outcome]: inc,
            },
          },
        },
        { merge: true }
      );
  } catch (error) {
    logger.warn("Failed to record notification experiment metric", {
      experimentId: record.experimentId,
      variant: record.variant,
      outcome: record.outcome,
      failureCategory: classifyDeliveryFailure(error),
    });
  }
}

/**
 * Compute channel health status from aggregate delivery counts.
 *
 * @param {number} attempted Total delivery attempts
 * @param {number} providerAccepted Provider-accepted count
 * @param {number} queued External/in-app queue writes
 * @param {number} failed Failure count
 * @return {"healthy"|"degraded"|"critical"|"no_traffic"} Health status
 */
export function computeChannelStatus(
  attempted: number,
  providerAccepted: number,
  queued: number,
  failed: number
): "healthy" | "degraded" | "critical" | "no_traffic" {
  const totalEvaluated = providerAccepted + queued + failed;
  if (attempted === 0 && totalEvaluated === 0) {
    return "no_traffic";
  }
  const denom = Math.max(attempted, totalEvaluated);
  const failureRate = failed / denom;
  if (failureRate >= 0.25) {
    return "critical";
  }
  if (failureRate >= 0.05) {
    return "degraded";
  }
  return "healthy";
}

/**
 * Safely convert an unknown metric field value to a finite number.
 *
 * @param {unknown} value Candidate metric value
 * @return {number} Numeric count or 0
 */
function asCount(value: unknown): number {
  return typeof value === "number" && Number.isFinite(value) ? value : 0;
}

/**
 * Authenticated admin diagnostic callable returning bounded aggregate
 * notification delivery health metrics, failure categories, retention
 * metadata, and optional content-experiment variant summaries.
 */
export const getNotificationDeliveryHealth = onCall(async (request) => {
  if (!request.auth || !request.auth.uid) {
    throw new HttpsError(
      "unauthenticated",
      "Authentication is required to view notification delivery health."
    );
  }
  if (request.auth.token?.role !== "admin") {
    throw new HttpsError(
      "permission-denied",
      "Admin role is required for cross-user delivery diagnostics."
    );
  }

  const rawData = (request.data ?? {}) as Record<string, unknown>;
  let windowDays = 7;
  if (rawData.days !== undefined) {
    if (
      typeof rawData.days !== "number" ||
      !Number.isInteger(rawData.days) ||
      rawData.days < 1 ||
      rawData.days > NOTIFICATION_METRICS_RETENTION_DAYS
    ) {
      throw new HttpsError(
        "invalid-argument",
        "days must be an integer between 1 and " +
          `${NOTIFICATION_METRICS_RETENTION_DAYS}.`
      );
    }
    windowDays = rawData.days;
  }

  let channelFilter: NotificationChannel | undefined;
  if (rawData.channel !== undefined) {
    if (
      typeof rawData.channel !== "string" ||
      !(NOTIFICATION_CHANNELS as readonly string[]).includes(rawData.channel)
    ) {
      throw new HttpsError(
        "invalid-argument",
        `channel must be one of: ${NOTIFICATION_CHANNELS.join(", ")}.`
      );
    }
    channelFilter = rawData.channel as NotificationChannel;
  }

  let experimentFilter: string | undefined;
  if (rawData.experimentId !== undefined) {
    if (
      typeof rawData.experimentId !== "string" ||
      !/^[a-z0-9_]{3,64}$/.test(rawData.experimentId)
    ) {
      throw new HttpsError(
        "invalid-argument",
        "experimentId must match ^[a-z0-9_]{3,64}$."
      );
    }
    experimentFilter = rawData.experimentId;
  }

  const db = getFirestore();
  const now = new Date();
  const dateBuckets: string[] = [];
  for (let i = 0; i < windowDays; i++) {
    const d = new Date(now.getTime() - i * 24 * 60 * 60 * 1000);
    dateBuckets.push(formatDateBucket(d));
  }

  const metricDocs = await Promise.all(
    dateBuckets.map((bucket) =>
      db.collection(NOTIFICATION_METRICS_COLLECTION).doc(bucket).get()
    )
  );

  const channelsToInclude = channelFilter ?
    [channelFilter] :
    [...NOTIFICATION_CHANNELS];

  const channelAccum: Record<
    string,
    {
      attempted: number;
      providerAccepted: number;
      queued: number;
      suppressed: number;
      failed: number;
    }
  > = {};
  for (const ch of channelsToInclude) {
    channelAccum[ch] = {
      attempted: 0,
      providerAccepted: 0,
      queued: 0,
      suppressed: 0,
      failed: 0,
    };
  }

  const suppressedBreakdown: Record<string, number> = {};
  const failureCategories: Record<string, number> = {};
  let totalAttempted = 0;
  let totalProviderAccepted = 0;
  let totalQueued = 0;
  let totalSuppressed = 0;
  let totalFailed = 0;

  for (const snap of metricDocs) {
    if (!snap.exists) continue;
    const data = snap.data() as Record<string, unknown>;
    const byChannel = (data.byChannel ?? {}) as Record<
      string,
      Record<string, unknown>
    >;

    for (const ch of channelsToInclude) {
      const stats = byChannel[ch];
      if (!stats) continue;
      const att = asCount(stats.attempted);
      const acc = asCount(stats.provider_accepted);
      const que = asCount(stats.queued);
      const sup = asCount(stats.suppressed);
      const fai = asCount(stats.failed);

      channelAccum[ch].attempted += att;
      channelAccum[ch].providerAccepted += acc;
      channelAccum[ch].queued += que;
      channelAccum[ch].suppressed += sup;
      channelAccum[ch].failed += fai;

      totalAttempted += att;
      totalProviderAccepted += acc;
      totalQueued += que;
      totalSuppressed += sup;
      totalFailed += fai;

      for (const outcomeKey of SUPPRESSED_OUTCOMES) {
        const val = asCount(stats[outcomeKey]);
        if (val > 0) {
          suppressedBreakdown[outcomeKey] =
            (suppressedBreakdown[outcomeKey] ?? 0) + val;
        }
      }
    }

    const failures = (data.failureCategories ?? {}) as Record<string, unknown>;
    for (const [cat, rawVal] of Object.entries(failures)) {
      const val = asCount(rawVal);
      if (val > 0) {
        failureCategories[cat] = (failureCategories[cat] ?? 0) + val;
      }
    }
  }

  const channels: ChannelHealthSummary[] = channelsToInclude.map((ch) => {
    const s = channelAccum[ch];
    const providerAcceptRate = s.attempted > 0 ?
      Number(((s.providerAccepted + s.queued) / s.attempted).toFixed(4)) :
      null;
    return {
      channel: ch,
      attempted: s.attempted,
      providerAccepted: s.providerAccepted,
      queued: s.queued,
      suppressed: s.suppressed,
      failed: s.failed,
      providerAcceptRate,
      status: computeChannelStatus(
        s.attempted,
        s.providerAccepted,
        s.queued,
        s.failed
      ),
    };
  });

  const experiments: ExperimentHealthSummary[] = [];
  const expIds = experimentFilter ?
    [experimentFilter] :
    Object.keys(NOTIFICATION_EXPERIMENTS);
  for (const expId of expIds) {
    const expDocs = await Promise.all(
      dateBuckets.map((bucket) =>
        db
          .collection(NOTIFICATION_EXPERIMENT_METRICS_COLLECTION)
          .doc(`${expId}_${bucket}`)
          .get()
      )
    );
    const variants: Record<string, Record<string, number>> = {};
    for (const snap of expDocs) {
      if (!snap.exists) continue;
      const data = snap.data() as Record<string, unknown>;
      const docVariants = (data.variants ?? {}) as Record<
        string,
        Record<string, unknown>
      >;
      for (const [variant, metrics] of Object.entries(docVariants)) {
        variants[variant] = variants[variant] ?? {};
        for (const [k, rawVal] of Object.entries(metrics)) {
          const val = asCount(rawVal);
          if (val > 0) {
            variants[variant][k] = (variants[variant][k] ?? 0) + val;
          }
        }
      }
    }
    if (Object.keys(variants).length > 0) {
      experiments.push({ experimentId: expId, variants });
    }
  }

  const response: NotificationDeliveryHealthResponse = {
    windowDays,
    generatedAt: now.toISOString(),
    deliveryBoundary: NOTIFICATION_DELIVERY_BOUNDARY,
    confirmedDeviceDisplaySupported: false,
    retention: {
      policyDays: NOTIFICATION_METRICS_RETENTION_DAYS,
      pruningSchedule: NOTIFICATION_PRUNING_SCHEDULE,
      ttlField: "expiresAt",
    },
    totals: {
      attempted: totalAttempted,
      providerAccepted: totalProviderAccepted,
      queued: totalQueued,
      suppressed: totalSuppressed,
      failed: totalFailed,
      suppressedBreakdown,
    },
    channels,
    failureCategories,
    experiments,
    killSwitchActive: isExperimentKillSwitchActive(),
  };

  return response;
});

/**
 * Scheduled retention job pruning expired daily delivery and experiment
 * metric buckets older than NOTIFICATION_METRICS_RETENTION_DAYS.
 */
export const pruneNotificationDeliveryMetrics = onSchedule(
  NOTIFICATION_PRUNING_SCHEDULE,
  async () => {
    const db = getFirestore();
    const cutoffDate = new Date(
      Date.now() - NOTIFICATION_METRICS_RETENTION_DAYS * 24 * 60 * 60 * 1000
    );
    const cutoffBucket = formatDateBucket(cutoffDate);

    const pruneCollection = async (colName: string): Promise<number> => {
      const snap = await db
        .collection(colName)
        .where("dateBucket", "<", cutoffBucket)
        .limit(500)
        .get();
      if (snap.empty) {
        return 0;
      }
      const batch = db.batch();
      snap.docs.forEach((doc) => batch.delete(doc.ref));
      await batch.commit();
      return snap.size;
    };

    const [deliveryDeleted, experimentDeleted] = await Promise.all([
      pruneCollection(NOTIFICATION_METRICS_COLLECTION),
      pruneCollection(NOTIFICATION_EXPERIMENT_METRICS_COLLECTION),
    ]);

    logger.info("Pruned expired notification observability buckets", {
      cutoffBucket,
      deliveryDeleted,
      experimentDeleted,
    });
  }
);
