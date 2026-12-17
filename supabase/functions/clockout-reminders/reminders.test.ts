// Run with: node --test reminders.test.ts   (Node 23.6 or later)
//
// Tests the "reminder rules" region of index.ts. index.ts itself can't be
// imported here — it needs Deno's npm:/jsr: imports and starts the server —
// so the region is cut out, its types stripped, and loaded as a module.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { stripTypeScriptTypes } from "node:module";

const source = readFileSync(new URL("./index.ts", import.meta.url), "utf8");
const start = source.indexOf("// #region reminder rules");
const end = source.indexOf("// #endregion reminder rules");
assert.ok(start >= 0 && end > start, "index.ts lost its reminder rules region");
const { slotKeyAt, slotsToCheck, reminderMessage, reminderTtlSeconds } =
  await import(
    "data:text/javascript," +
      encodeURIComponent(stripTypeScriptTypes(source.slice(start, end)))
  );

/** The UTC instant of a Philippine wall-clock time. */
const manila = (
  y: number,
  mo: number,
  d: number,
  h: number,
  mi: number,
  s = 0,
) => Date.UTC(y, mo - 1, d, h - 8, mi, s);

test("the slot is the Philippine day and the 5-minute mark", () => {
  assert.equal(slotKeyAt(manila(2026, 12, 17, 21, 30)), "20261217-2130");
  assert.equal(slotKeyAt(manila(2026, 12, 17, 21, 34, 59)), "20261217-2130");
  assert.equal(slotKeyAt(manila(2026, 12, 17, 7, 5)), "20261217-0705");
  // 7:30 AM in Manila is still the day before in UTC.
  assert.equal(slotKeyAt(manila(2026, 12, 18, 7, 30)), "20261218-0730");
});

test("a run checks its slot and the one before, across midnight too", () => {
  assert.deepEqual(slotsToCheck(manila(2026, 12, 17, 11, 31)), [
    "20261217-1130",
    "20261217-1125",
  ]);
  assert.deepEqual(slotsToCheck(manila(2026, 12, 18, 0, 1)), [
    "20261218-0000",
    "20261217-2355",
  ]);
});

test("words the reminder as the app does", () => {
  assert.equal(
    reminderMessage(12 * 60),
    "Your hours end at 12:00 PM. Scan the attendance QR code to clock out " +
      "by then, or this stretch won't count toward your hours.",
  );
  assert.match(reminderMessage(22 * 60), /^Your hours end at 10:00 PM\./);
});

test("a push lives until the clock-out grace runs out", () => {
  // Hours end at 10:00 PM: a clock-out counts until 10:15 PM.
  assert.equal(reminderTtlSeconds(manila(2026, 12, 17, 21, 30), 22 * 60), 45 * 60);
  // Never past 11:59 PM, never under a minute.
  assert.equal(
    reminderTtlSeconds(manila(2026, 12, 17, 23, 20), 23 * 60 + 50),
    39 * 60,
  );
  assert.equal(reminderTtlSeconds(manila(2026, 12, 17, 23, 59), 23 * 60), 60);
});
