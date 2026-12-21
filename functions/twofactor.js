"use strict";

// Thin client for the 2factor.in OTP API (AUTOGEN flow), per their API + Sandbox docs.
//   send   : GET https://2factor.in/API/V1/{apiKey}/SMS/{phone}/AUTOGEN[/{template}]
//            -> {"Status":"Success","Details":"<sessionId>"}
//   verify : GET https://2factor.in/API/V1/{apiKey}/SMS/VERIFY/{sessionId}/{otp}
//            -> {"Status":"Success","Details":"OTP Matched"}  or {"Status":"Error","Details":"OTP Mismatch"}
//
// We use VERIFY (session based), not VERIFY3 (phone + otp): the session is created by our
// sendOtp for one specific number, so a code can't be replayed for a different number, and
// VERIFY is the variant the 2factor.in sandbox supports for testing.
// All responses are HTTP 200; always read the "Status" field.
// NOTE: the API key is part of the URL path, so never log or return these URLs.

const BASE_URL = "https://2factor.in/API/V1";

class TwoFactorError extends Error {
  constructor(message, kind) {
    super(message);
    this.name = "TwoFactorError";
    this.kind = kind; // "network" | "rejected"
  }
}

async function getJson(url, fetchImpl, timeoutMs) {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetchImpl(url, { method: "GET", signal: controller.signal });
    const text = await res.text();
    try {
      return JSON.parse(text);
    } catch (_) {
      throw new TwoFactorError("Unreadable response from SMS provider", "network");
    }
  } catch (e) {
    if (e instanceof TwoFactorError) throw e;
    // Deliberately generic: fetch errors can echo the URL, which contains the key.
    throw new TwoFactorError("SMS provider unreachable", "network");
  } finally {
    clearTimeout(timer);
  }
}

// phoneE164 like "+919876543210". 2factor expects the number without "+".
async function sendOtp({ apiKey, phoneE164, template, fetchImpl = fetch, timeoutMs = 10000 }) {
  const number = phoneE164.replace(/^\+/, "");
  let url = `${BASE_URL}/${encodeURIComponent(apiKey)}/SMS/${number}/AUTOGEN`;
  if (template) url += `/${encodeURIComponent(template)}`;

  const body = await getJson(url, fetchImpl, timeoutMs);
  if (body && body.Status === "Success" && typeof body.Details === "string") {
    return body.Details; // session id
  }
  throw new TwoFactorError("SMS provider rejected the request", "rejected");
}

// Returns { matched: boolean, reason: string }.
async function verifyOtp({ apiKey, sessionId, otp, fetchImpl = fetch, timeoutMs = 10000 }) {
  const url =
    `${BASE_URL}/${encodeURIComponent(apiKey)}/SMS/VERIFY/` +
    `${encodeURIComponent(sessionId)}/${encodeURIComponent(otp)}`;

  const body = await getJson(url, fetchImpl, timeoutMs);
  if (body && body.Status === "Success") {
    return { matched: true, reason: String(body.Details || "OTP Matched") };
  }
  return { matched: false, reason: String((body && body.Details) || "OTP Mismatch") };
}

module.exports = { sendOtp, verifyOtp, TwoFactorError };
