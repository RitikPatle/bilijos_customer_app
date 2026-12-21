"use strict";

// Input rules shared by the functions and their tests.

// India only for now (2factor.in + DLT are India-only). Widen deliberately, not by accident.
const PHONE_RE = /^\+91[6-9]\d{9}$/;
// 2factor.in session ids look like "mf2djpsmqnrwmwob7z-978c24505cf48a13"; the sandbox
// success test id is "Dummy-12345". Used as a Firestore doc id, so no slashes etc.
const SESSION_RE = /^[A-Za-z0-9-]{8,64}$/;
// Production OTPs are 6 digits; the sandbox success code is 12345, so allow 4-8.
const OTP_RE = /^\d{4,8}$/;

module.exports = { PHONE_RE, SESSION_RE, OTP_RE };
