import { onCall, HttpsError } from "firebase-functions/v2/https";
import * as logger from "firebase-functions/logger";
import { getAuth } from "firebase-admin/auth";
import { FieldValue, getFirestore, Timestamp } from "firebase-admin/firestore";

const auth = getAuth();
const VALID_ROLES = new Set(["admin", "user", "beta"]);
const VALID_SUBSCRIPTION_STATUSES = new Set([
  "active",
  "trial",
  "none",
  "expired",
]);

export const changeUserRole = onCall(async (request) => {
  logger.info(request, { structuredData: true });
  if (!request.auth || !request.auth.uid) {
    throw new HttpsError(
      "unauthenticated",
      "Authentication is required to change user roles."
    );
  }
  if (request.auth.token?.role !== "admin") {
    throw new HttpsError(
      "permission-denied",
      "Only admin users can change user roles."
    );
  }
  const uid = request.data?.uid;
  const role = request.data?.role;
  if (!uid || typeof uid !== "string" || !role || typeof role !== "string") {
    throw new HttpsError(
      "invalid-argument",
      "Parameters 'uid' and 'role' are required and must be strings."
    );
  }
  if (!VALID_ROLES.has(role)) {
    throw new HttpsError(
      "invalid-argument",
      `Invalid role '${role}'. Allowed roles: admin, user, beta.`
    );
  }
  await auth.setCustomUserClaims(uid, {
    role: role,
  });
  const user = await auth.getUser(uid);
  const displayName = user.displayName ?? "";
  const email = user.email ?? "";
  const resp = `${uid} ${displayName} <${email}> role: ${role}`;
  logger.info(resp, { structuredData: true });
  return resp;
});

/**
 * Validates and computes the Firestore update payload for an admin
 * subscription grant.
 * @param {unknown} data Raw callable request data.
 * @param {string} adminUid Authenticated admin UID.
 * @param {number} nowMs Current UTC timestamp in ms.
 * @return {object} Validated target uid and update payload.
 */
export function buildSubscriptionGrantPayload(
  data: Record<string, unknown> | undefined,
  adminUid: string,
  nowMs: number = Date.now()
): {
  uid: string;
  subscriptionStatus: string;
  expiryDateMs: number | null;
  updateData: Record<string, unknown>;
} {
  const uid = data?.uid;
  const subscriptionStatus = data?.subscriptionStatus;
  if (
    !uid ||
    typeof uid !== "string" ||
    uid.trim().length === 0 ||
    !subscriptionStatus ||
    typeof subscriptionStatus !== "string"
  ) {
    throw new HttpsError(
      "invalid-argument",
      "Parameters 'uid' and 'subscriptionStatus' are required strings."
    );
  }
  const normalizedStatus = subscriptionStatus.trim().toLowerCase();
  if (!VALID_SUBSCRIPTION_STATUSES.has(normalizedStatus)) {
    throw new HttpsError(
      "invalid-argument",
      `Invalid subscriptionStatus '${subscriptionStatus}'.`
    );
  }

  let expiryDateMs: number | null = null;
  if (normalizedStatus === "active" || normalizedStatus === "trial") {
    const rawDays = data?.durationDays;
    let days = 365;
    if (rawDays !== undefined && rawDays !== null) {
      if (
        typeof rawDays !== "number" ||
        !Number.isFinite(rawDays) ||
        rawDays <= 0
      ) {
        throw new HttpsError(
          "invalid-argument",
          "Parameter 'durationDays' must be a positive finite number."
        );
      }
      days = Math.min(3650, Math.max(1, Math.floor(rawDays)));
    }
    expiryDateMs = nowMs + days * 86400000;
  }

  const updateData: Record<string, unknown> = {
    subscriptionStatus: normalizedStatus,
    subscriptionExpiryDate: expiryDateMs !== null ?
      Timestamp.fromMillis(expiryDateMs) : null,
    subscriptionGrantedBy: adminUid,
    subscriptionGrantedAt: FieldValue.serverTimestamp(),
  };

  return {
    uid: uid.trim(),
    subscriptionStatus: normalizedStatus,
    expiryDateMs,
    updateData,
  };
}

export const grantUserSubscription = onCall(async (request) => {
  if (!request.auth || !request.auth.uid) {
    throw new HttpsError(
      "unauthenticated",
      "Authentication is required to manage user subscriptions."
    );
  }
  if (request.auth.token?.role !== "admin") {
    throw new HttpsError(
      "permission-denied",
      "Only admin users can grant user subscriptions."
    );
  }

  const {
    uid,
    subscriptionStatus,
    expiryDateMs,
    updateData,
  } = buildSubscriptionGrantPayload(
    request.data as Record<string, unknown> | undefined,
    request.auth.uid
  );

  const db = getFirestore();
  await db.collection("user").doc(uid).set(updateData, { merge: true });
  logger.info(`Admin ${request.auth.uid} set subscriptionStatus=` +
    `${subscriptionStatus} for ${uid}`);

  return {
    uid,
    subscriptionStatus,
    subscriptionExpiryDateMs: expiryDateMs,
  };
});
