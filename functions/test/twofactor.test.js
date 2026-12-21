"use strict";
const test = require("node:test");
const assert = require("node:assert");
const { sendOtp, verifyOtp, TwoFactorError } = require("../twofactor");

const fakeFetch = (body, capture) => async (url) => {
  if (capture) capture.url = url;
  return { text: async () => (typeof body === "string" ? body : JSON.stringify(body)) };
};

test("sendOtp builds the AUTOGEN url without '+' and returns the session id", async () => {
  const cap = {};
  const id = await sendOtp({
    apiKey: "KEY", phoneE164: "+919876543210", template: "BILJOS_OTP",
    fetchImpl: fakeFetch({ Status: "Success", Details: "abc-123-session" }, cap),
  });
  assert.strictEqual(id, "abc-123-session");
  assert.strictEqual(cap.url, "https://2factor.in/API/V1/KEY/SMS/919876543210/AUTOGEN/BILJOS_OTP");
});

test("sendOtp without template omits the template segment", async () => {
  const cap = {};
  await sendOtp({ apiKey: "KEY", phoneE164: "+919876543210", fetchImpl: fakeFetch({ Status: "Success", Details: "s" }, cap) });
  assert.strictEqual(cap.url, "https://2factor.in/API/V1/KEY/SMS/919876543210/AUTOGEN");
});

test("sendOtp throws 'rejected' on provider error", async () => {
  await assert.rejects(
    sendOtp({ apiKey: "KEY", phoneE164: "+919876543210", fetchImpl: fakeFetch({ Status: "Error", Details: "Invalid" }) }),
    (e) => e instanceof TwoFactorError && e.kind === "rejected"
  );
});

test("network failure error never leaks the api key", async () => {
  const boom = async (url) => { throw new Error(`failed to fetch ${url}`); };
  await assert.rejects(
    sendOtp({ apiKey: "SECRETKEY", phoneE164: "+919876543210", fetchImpl: boom }),
    (e) => e.kind === "network" && !e.message.includes("SECRETKEY")
  );
});

test("verifyOtp matched / mismatch", async () => {
  const ok = await verifyOtp({ apiKey: "K", sessionId: "s", otp: "123456", fetchImpl: fakeFetch({ Status: "Success", Details: "OTP Matched" }) });
  assert.strictEqual(ok.matched, true);
  const bad = await verifyOtp({ apiKey: "K", sessionId: "s", otp: "000000", fetchImpl: fakeFetch({ Status: "Error", Details: "OTP Mismatch" }) });
  assert.strictEqual(bad.matched, false);
});

test("verifyOtp url", async () => {
  const cap = {};
  await verifyOtp({ apiKey: "K", sessionId: "sess-1", otp: "123456", fetchImpl: fakeFetch({ Status: "Success" }, cap) });
  assert.strictEqual(cap.url, "https://2factor.in/API/V1/K/SMS/VERIFY/sess-1/123456");
});
