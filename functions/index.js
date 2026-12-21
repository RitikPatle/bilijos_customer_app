"use strict";

const { initializeApp } = require("firebase-admin/app");
const { getAuth } = require("firebase-admin/auth");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const logger = require("firebase-functions/logger");
const { setGlobalOptions } = require("firebase-functions/v2");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { defineSecret, defineString, defineInt, defineBoolean } = require("firebase-functions/params");

const twoFactor = require("./twofactor");
const { checkAndRecordSend, LimitError } = require("./limits");
const { PHONE_RE, SESSION_RE, OTP_RE } = require("./validate");

initializeApp();
const db = getFirestore();

// Same region as Firestore (asia-south1). maxInstances is a cost/abuse brake.
setGlobalOptions({ region: "asia-south1", maxInstances: 10 });

// ---- Configuration ---------------------------------------------------------
// Secret (never in code or the app):  firebase functions:secrets:set TWOFACTOR_API_KEY
const TWOFACTOR_API_KEY = defineSecret("TWOFACTOR_API_KEY");
// Optional DLT template name registered in the 2factor.in panel (empty = their default).
const TWOFACTOR_TEMPLATE = defineString("TWOFACTOR_TEMPLATE", { default: "" });
// Turn on once App Check is confirmed working for the app (see docs/next_steps.md).
const ENFORCE_APP_CHECK = defineBoolean("ENFORCE_APP_CHECK", { default: false });
// TEMPORARY: send limits are OFF by default. Set OTP_LIMITS_ENABLED=true before public launch.
const OTP_LIMITS_ENABLED = defineBoolean("OTP_LIMITS_ENABLED", { default: false });
const OTP_COOLDOWN_SEC = defineInt("OTP_COOLDOWN_SEC", { default: 30 });
const OTP_MAX_PER_HOUR = defineInt("OTP_MAX_PER_HOUR", { default: 3 });
const OTP_MAX_PER_DAY = defineInt("OTP_MAX_PER_DAY", { default: 8 });
const OTP_IP_MAX_PER_HOUR = defineInt("OTP_IP_MAX_PER_HOUR", { default: 30 });
const OTP_GLOBAL_MAX_PER_DAY = defineInt("OTP_GLOBAL_MAX_PER_DAY", { default: 3000 });

const MAX_VERIFY_ATTEMPTS = 5;
const SESSION_TTL_MS = 10 * 60 * 1000;

// ---- Helpers ---------------------------------------------------------------
function assertAppCheck(request) {
  if (ENFORCE_APP_CHECK.value() && !request.app) {
    throw new HttpsError("failed-precondition", "This request could not be verified.");
  }
}

function normalizePhone(raw) {
  const phone = String(raw || "").replace(/[\s-]/g, "");
  if (!PHONE_RE.test(phone)) throw new HttpsError("invalid-argument", "Enter a valid mobile number.");
  return phone;
}

const last4 = (phone) => phone.slice(-4); // never log full numbers

// ---- sendOtp ---------------------------------------------------------------
exports.sendOtp = onCall({ secrets: [TWOFACTOR_API_KEY] }, async (request) => {
  assertAppCheck(request);
  const phone = normalizePhone(request.data && request.data.phone);
  const ip = request.rawRequest && request.rawRequest.ip;

  // Send limits (cooldown / hourly / daily / per-IP / global) only run when OTP_LIMITS_ENABLED=true.
  const template = TWOFACTOR_TEMPLATE.value();
  if (!OTP_LIMITS_ENABLED.value()) {
    logger.warn("sendOtp: send limits are OFF (OTP_LIMITS_ENABLED=false)");
  } else {
    try {
      await checkAndRecordSend(db, {
        phone, ip,
        cfg: {
          cooldownSec: OTP_COOLDOWN_SEC.value(),
          maxPerHour: OTP_MAX_PER_HOUR.value(),
          maxPerDay: OTP_MAX_PER_DAY.value(),
          ipMaxPerHour: OTP_IP_MAX_PER_HOUR.value(),
          globalMaxPerDay: OTP_GLOBAL_MAX_PER_DAY.value(),
        },
      });
    } catch (e) {
      if (e instanceof LimitError) {
        logger.warn("sendOtp blocked by limit", { phoneLast4: last4(phone), code: e.code });
        throw new HttpsError(e.code, e.message);
      }
      logger.error("sendOtp limit check failed", { message: e.message });
      throw new HttpsError("internal", "Could not send OTP. Please try again.");
    }
  }

  let sessionId;
  try {
    sessionId = await twoFactor.sendOtp({
      apiKey: TWOFACTOR_API_KEY.value(),
      phoneE164: phone,
      template: template || undefined,
    });
  } catch (e) {
    logger.error("2factor send failed", { kind: e.kind, phoneLast4: last4(phone) });
    throw new HttpsError("unavailable", "Could not send OTP right now. Please try again.");
  }

  if (!SESSION_RE.test(sessionId)) {
    logger.error("2factor returned an unexpected session id");
    throw new HttpsError("internal", "Could not send OTP. Please try again.");
  }

  // Bind the session to THIS phone number, so verify can't be replayed for another number.
  await db.collection("otp_sessions").doc(sessionId).set({
    phone,
    attempts: 0,
    used: false,
    createdAt: FieldValue.serverTimestamp(),
    createdMs: Date.now(),
    expireAt: new Date(Date.now() + 30 * 60 * 1000),
  });

  logger.info("OTP sent", { phoneLast4: last4(phone) });
  return { sessionId };
});

// ---- verifyOtp -------------------------------------------------------------
exports.verifyOtp = onCall({ secrets: [TWOFACTOR_API_KEY] }, async (request) => {
  assertAppCheck(request);
  const sessionId = String((request.data && request.data.sessionId) || "");
  const otp = String((request.data && request.data.otp) || "").trim();
  if (!SESSION_RE.test(sessionId) || !OTP_RE.test(otp)) {
    throw new HttpsError("invalid-argument", "Enter Valid otp");
  }

  const sessionRef = db.collection("otp_sessions").doc(sessionId);

  // Count this attempt first (before asking 2factor), so guessing is capped.
  const phone = await db.runTransaction(async (tx) => {
    const snap = await tx.get(sessionRef);
    if (!snap.exists) throw new HttpsError("failed-precondition", "OTP expired. Please request a new one.");
    const s = snap.data();
    if (s.used) throw new HttpsError("failed-precondition", "OTP already used. Please request a new one.");
    if (Date.now() - (s.createdMs || 0) > SESSION_TTL_MS) {
      throw new HttpsError("failed-precondition", "OTP expired. Please request a new one.");
    }
    if ((s.attempts || 0) >= MAX_VERIFY_ATTEMPTS) {
      throw new HttpsError("resource-exhausted", "Too many wrong attempts. Please request a new OTP.");
    }
    tx.update(sessionRef, { attempts: (s.attempts || 0) + 1 });
    return s.phone;
  });

  let result;
  try {
    result = await twoFactor.verifyOtp({ apiKey: TWOFACTOR_API_KEY.value(), sessionId, otp });
  } catch (e) {
    logger.error("2factor verify failed", { kind: e.kind });
    throw new HttpsError("unavailable", "Could not verify OTP right now. Please try again.");
  }
  if (!result.matched) {
    throw new HttpsError("invalid-argument", "Invalid Code");
  }

  // Claim the session so one correct code can only sign in once.
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(sessionRef);
    if (!snap.exists || snap.data().used) {
      throw new HttpsError("failed-precondition", "OTP already used. Please request a new one.");
    }
    tx.update(sessionRef, { used: true });
  });

  // Sign in as the EXISTING Firebase user for this phone (keeps the same UID, so all
  // Firestore data still lines up). Create one only if the number is genuinely new.
  let user;
  let isNewUser = false;
  try {
    user = await getAuth().getUserByPhoneNumber(phone);
  } catch (e) {
    if (e.code === "auth/user-not-found") {
      user = await getAuth().createUser({ phoneNumber: phone });
      isNewUser = true;
    } else {
      logger.error("user lookup failed", { code: e.code });
      throw new HttpsError("internal", "Could not sign you in. Please try again.");
    }
  }
  if (user.disabled) {
    throw new HttpsError("permission-denied", "This user is disable please contact to administrator");
  }

  const token = await getAuth().createCustomToken(user.uid);
  logger.info("OTP verified", { phoneLast4: last4(phone), isNewUser });
  return { token, isNewUser };
});

// ---- Order / rider alert triggers (merged from the old functions2 folder) ----
const orderAlerts = require("./orderAlerts");
exports.biljosOrderAlert = orderAlerts.biljosOrderAlert;
exports.biljosRiderRequestAlert = orderAlerts.biljosRiderRequestAlert;

// ---- Delivery dispatch + delete-user (merged from the old functions3 folder) ----
const delivery = require("./delivery");
exports.deliveryDispatch = delivery.dispatch;

// The app calls this at https://us-central1-<project>.cloudfunctions.net/deleteUser, so the region
// must stay us-central1. Behaviour is unchanged from the original.
exports.deleteUser = onCall({ region: "us-central1" }, async (request) => {
  const data = request.data || {};
  if (!data.uid) {
    return { result: "Error deleting user", success: false, message: "uid is required" };
  }
  try {
    await getAuth().deleteUser(data.uid);
    console.log("Successfully deleted user", data.uid);
    return { result: "Successfully deleted user", success: true };
  } catch (error) {
    console.log("Error deleting user:", data.uid, error);
    return {
      result: "Error deleting user",
      success: false,
      code: error.code || "",
      message: error.message || String(error),
    };
  }
});
