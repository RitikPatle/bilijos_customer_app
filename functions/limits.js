"use strict";

const crypto = require("crypto");

// Server-side abuse limits, stored in Firestore (admin SDK only; clients must not read these).
// Collection `otp_limits`, one doc per phone / per caller IP / per UTC day.
// Every doc carries `expireAt`; enable a Firestore TTL policy on that field to auto-clean.

const HOUR = 60 * 60 * 1000;
const DAY = 24 * HOUR;

function hashKey(value) {
  return crypto.createHash("sha256").update(String(value)).digest("hex").slice(0, 32);
}

class LimitError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code; // maps to an HttpsError code in index.js
  }
}

function rolling(doc, windowMs, now, startField, countField) {
  const start = doc[startField] || 0;
  if (!start || now - start >= windowMs) return { start: now, count: 0 };
  return { start, count: doc[countField] || 0 };
}

/**
 * Checks every limit and records this send in one transaction.
 * cfg: { cooldownSec, maxPerHour, maxPerDay, ipMaxPerHour, globalMaxPerDay }
 */
async function checkAndRecordSend(db, { phone, ip, now = Date.now(), cfg }) {
  const col = db.collection("otp_limits");
  const phoneRef = col.doc(`p_${hashKey(phone)}`);
  const ipRef = col.doc(`i_${hashKey(ip || "unknown")}`);
  const globalRef = col.doc(`g_${new Date(now).toISOString().slice(0, 10)}`);
  const expireAt = new Date(now + 2 * DAY);

  await db.runTransaction(async (tx) => {
    const [pSnap, iSnap, gSnap] = await Promise.all([tx.get(phoneRef), tx.get(ipRef), tx.get(globalRef)]);
    const p = pSnap.exists ? pSnap.data() : {};
    const i = iSnap.exists ? iSnap.data() : {};
    const g = gSnap.exists ? gSnap.data() : {};

    if ((g.count || 0) >= cfg.globalMaxPerDay) {
      throw new LimitError("unavailable", "OTP service is busy right now. Please try again later.");
    }

    const sinceLast = now - (p.lastSentMs || 0);
    if (sinceLast < cfg.cooldownSec * 1000) {
      const wait = Math.ceil((cfg.cooldownSec * 1000 - sinceLast) / 1000);
      throw new LimitError("resource-exhausted", `Please wait ${wait} seconds before requesting another OTP.`);
    }

    const ph = rolling(p, HOUR, now, "hourStart", "hourCount");
    const pd = rolling(p, DAY, now, "dayStart", "dayCount");
    if (ph.count >= cfg.maxPerHour || pd.count >= cfg.maxPerDay) {
      throw new LimitError("resource-exhausted", "Too many OTP requests for this number. Please try again later.");
    }

    const ih = rolling(i, HOUR, now, "hourStart", "hourCount");
    if (ih.count >= cfg.ipMaxPerHour) {
      throw new LimitError("resource-exhausted", "Too many OTP requests from this device. Please try again later.");
    }

    tx.set(phoneRef, {
      lastSentMs: now,
      hourStart: ph.start, hourCount: ph.count + 1,
      dayStart: pd.start, dayCount: pd.count + 1,
      expireAt,
    });
    tx.set(ipRef, { hourStart: ih.start, hourCount: ih.count + 1, expireAt });
    tx.set(globalRef, { count: (g.count || 0) + 1, expireAt });
  });
}

module.exports = { checkAndRecordSend, LimitError, hashKey };
