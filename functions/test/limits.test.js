"use strict";
const test = require("node:test");
const assert = require("node:assert");
const { checkAndRecordSend, LimitError } = require("../limits");

// Minimal in-memory stand-in for Firestore (only what limits.js uses).
function fakeDb() {
  const store = new Map();
  const ref = (id) => ({ id });
  return {
    store,
    collection: () => ({ doc: (id) => ref(id) }),
    runTransaction: async (fn) => {
      const writes = [];
      const tx = {
        get: async (r) => ({ exists: store.has(r.id), data: () => store.get(r.id) }),
        set: (r, v) => writes.push([r.id, v]),
      };
      await fn(tx);
      writes.forEach(([id, v]) => store.set(id, v));
    },
  };
}

const cfg = { cooldownSec: 30, maxPerHour: 3, maxPerDay: 8, ipMaxPerHour: 5, globalMaxPerDay: 100 };
const PH = "+919876543210";
const T0 = Date.UTC(2026, 11, 21, 10, 0, 0);

test("first send passes, immediate resend hits the cooldown", async () => {
  const db = fakeDb();
  await checkAndRecordSend(db, { phone: PH, ip: "1.1.1.1", now: T0, cfg });
  await assert.rejects(
    checkAndRecordSend(db, { phone: PH, ip: "1.1.1.1", now: T0 + 5000, cfg }),
    (e) => e instanceof LimitError && e.code === "resource-exhausted" && /wait/.test(e.message)
  );
});

test("hourly cap per number", async () => {
  const db = fakeDb();
  for (let i = 0; i < 3; i++) await checkAndRecordSend(db, { phone: PH, ip: "1.1.1.1", now: T0 + i * 40000, cfg });
  await assert.rejects(checkAndRecordSend(db, { phone: PH, ip: "1.1.1.1", now: T0 + 200000, cfg }), LimitError);
  // allowed again after the hour rolls over
  await checkAndRecordSend(db, { phone: PH, ip: "1.1.1.1", now: T0 + 61 * 60000, cfg });
});

test("one IP cycling through many numbers is capped", async () => {
  const db = fakeDb();
  for (let i = 0; i < 5; i++) await checkAndRecordSend(db, { phone: `+91987654321${i}`, ip: "9.9.9.9", now: T0, cfg });
  await assert.rejects(checkAndRecordSend(db, { phone: "+919000000000", ip: "9.9.9.9", now: T0, cfg }), LimitError);
});

test("global daily ceiling stops everything", async () => {
  const db = fakeDb();
  const small = { ...cfg, globalMaxPerDay: 2 };
  await checkAndRecordSend(db, { phone: "+919111111111", ip: "a", now: T0, cfg: small });
  await checkAndRecordSend(db, { phone: "+919222222222", ip: "b", now: T0, cfg: small });
  await assert.rejects(
    checkAndRecordSend(db, { phone: "+919333333333", ip: "c", now: T0, cfg: small }),
    (e) => e.code === "unavailable"
  );
});
