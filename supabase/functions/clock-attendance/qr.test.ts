// Run with: node --test qr.test.ts   (Node 23.6 or later)
//
// Tests the "qr rules" region of index.ts: which scanned codes let a
// student assistant clock in or out, now that every office has its own
// code, made for one stretch of its hours. index.ts itself can't be
// imported here (it needs Deno's npm:/jsr: imports and starts the server),
// so the region is cut out, its types stripped, and loaded as a module.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { stripTypeScriptTypes } from "node:module";

const source = readFileSync(new URL("./index.ts", import.meta.url), "utf8");
const start = source.indexOf("// #region qr rules");
const end = source.indexOf("// #endregion qr rules");
assert.ok(start >= 0 && end > start, "index.ts lost its qr rules region");
const { qrVerdict } = await import(
  "data:text/javascript," +
    encodeURIComponent(stripTypeScriptTypes(source.slice(start, end)))
);

const LIVE = { state: "live" };
const office = (
  officeId: string,
  officeName: string,
  token: string | null,
  window: unknown = LIVE,
) => ({ officeId, officeName, token, window });

test("a student in no office is told to ask the Head", () => {
  const v = qrVerdict("CODE", [], null, false);
  assert.equal(v.ok, false);
  assert.equal(v.status, 409);
  assert.match(v.error, /aren't placed in an office/);
});

test("their own office's live code is accepted", () => {
  const v = qrVerdict("CODE", [office("o1", "Library", "CODE")], null, false);
  assert.deepEqual(v, { ok: true, officeId: "o1" });
});

test("their office's code from another day is refused, even to clock out", () => {
  for (const clockOut of [false, true]) {
    const v = qrVerdict(
      "CODE",
      [office("o1", "Library", "CODE", { state: "old" })],
      null,
      clockOut,
    );
    assert.equal(v.ok, false);
    assert.equal(v.status, 409);
    assert.match(v.error, /earlier day/);
  }
});

test("a code whose hours haven't opened says when they do", () => {
  const v = qrVerdict(
    "CODE",
    [office("o1", "Library", "CODE", { state: "early", opens: "5:45 PM" })],
    null,
    false,
  );
  assert.equal(v.ok, false);
  assert.equal(v.error, "That QR code opens at 5:45 PM.");
});

test("a code whose hours have ended takes no clock-in", () => {
  const v = qrVerdict(
    "CODE",
    [
      office("o1", "Library", "CODE", {
        state: "over",
        hours: "7:30 AM–12:00 PM",
      }),
    ],
    null,
    false,
  );
  assert.equal(v.ok, false);
  assert.match(v.error, /^That QR code was for 7:30 AM–12:00 PM, which has ended\./);
});

test("today's code still clocks out a record open within its hours", () => {
  // The supervisor replaced the morning code with the evening one: a
  // student still clocked in from the morning scans the new one.
  const early = office("o1", "Library", "CODE", {
    state: "early",
    opens: "5:45 PM",
  });
  assert.deepEqual(qrVerdict("CODE", [early], null, true), {
    ok: true,
    officeId: "o1",
  });
  const over = office("o1", "Library", "CODE", { state: "over", hours: "x" });
  assert.equal(qrVerdict("CODE", [over], null, true).ok, true);
});

test("another office's code names both offices", () => {
  const v = qrVerdict(
    "OTHER",
    [office("o1", "Library", "CODE")],
    "Registrar",
    false,
  );
  assert.equal(v.ok, false);
  assert.equal(v.status, 403);
  assert.equal(
    v.error,
    "That QR code is for Registrar. Scan the one posted in Library.",
  );
});

test("an unknown or copied code names no office", () => {
  const v = qrVerdict("OLD", [office("o1", "Library", "CODE")], null, false);
  assert.equal(v.ok, false);
  assert.equal(v.status, 403);
  assert.match(v.error, /not a current attendance QR/);
  assert.doesNotMatch(v.error, /Library|Registrar/);
});

test("an office with no code yet accepts nothing", () => {
  const v = qrVerdict(
    "CODE",
    [office("o1", "Library", null, { state: "old" })],
    null,
    false,
  );
  assert.equal(v.ok, false);
  assert.match(v.error, /not a current attendance QR/);
});

test("a student in two offices may use either office's code", () => {
  const both = [
    office("o1", "Library", "CODE1"),
    office("o2", "Clinic", "CODE2"),
  ];
  assert.deepEqual(qrVerdict("CODE2", both, null, false), {
    ok: true,
    officeId: "o2",
  });
  const v = qrVerdict("X", both, "Registrar", false);
  assert.equal(
    v.error,
    "That QR code is for Registrar. Scan the one posted in Library or Clinic.",
  );
});

test("an office saved without a name still gets a sensible message", () => {
  const v = qrVerdict("X", [office("o1", "", "CODE")], "Registrar", false);
  assert.equal(
    v.error,
    "That QR code is for Registrar. Scan the one posted in your own office.",
  );
});

test("a clock-out takes only the code of the office it clocked in at", () => {
  const both = [
    office("o1", "Library", "CODE1"),
    office("o2", "Clinic", "CODE2"),
  ];
  assert.deepEqual(qrVerdict("CODE1", both, null, true, "o1"), {
    ok: true,
    officeId: "o1",
  });
  const v = qrVerdict("CODE2", both, null, true, "o1");
  assert.equal(v.ok, false);
  assert.equal(v.status, 409);
  assert.equal(
    v.error,
    "You clocked in at Library: scan that office's QR code to clock out.",
  );
  // An older open record saved without an office takes any of theirs.
  assert.equal(qrVerdict("CODE2", both, null, true, "").ok, true);
  // A clock-in is not tied to an office.
  assert.equal(qrVerdict("CODE2", both, null, false, "o1").ok, true);
});
