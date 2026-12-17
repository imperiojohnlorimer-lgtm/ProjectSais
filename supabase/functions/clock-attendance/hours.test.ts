// Run with: node --test hours.test.ts   (Node 23.6 or later)
//
// Tests the "hours rules" region of index.ts: office hours set by the
// supervisor, blocks, clock-in and clock-out windows, pay inside the block,
// lateness and the reminder slot. index.ts itself can't be imported here —
// it needs Deno's npm:/jsr: imports and starts the server — so the region
// is cut out, its types stripped, and loaded as a module.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { stripTypeScriptTypes } from "node:module";

const source = readFileSync(new URL("./index.ts", import.meta.url), "utf8");
const start = source.indexOf("// #region hours rules");
const end = source.indexOf("// #endregion hours rules");
assert.ok(start >= 0 && end > start, "index.ts lost its hours rules region");
const {
  DEFAULT_BLOCKS,
  parseTimeMinutes,
  clockLabel,
  blockLabel,
  blockGraceEnd,
  validBlocks,
  parseHoursDays,
  resolveBlocks,
  blockForClockIn,
  legacyBlock,
  recordBlock,
  sortOpenRecords,
  paidMinutes,
  lateMinutes,
  reminderMinute,
  slotKey,
  qrKeyBlock,
  qrLiveness,
} = await import(
  "data:text/javascript," +
    encodeURIComponent(stripTypeScriptTypes(source.slice(start, end)))
);

const at = (hour: number, minute = 0) => hour * 60 + minute;
const b = (start: number, end: number) => ({ start, end });
const night = b(at(18), at(22));

// Firestore REST fields of an officeHours document.
const doc = (days: Record<string, number[]>) => ({
  days: {
    mapValue: {
      fields: Object.fromEntries(
        Object.entries(days).map(([day, list]) => [
          day,
          {
            arrayValue: {
              values: list.map((n) => ({ integerValue: String(n) })),
            },
          },
        ]),
      ),
    },
  },
});

test("parses times and labels", () => {
  assert.equal(parseTimeMinutes("8:00 AM"), 480);
  assert.equal(parseTimeMinutes("12:00 PM"), 720);
  assert.equal(parseTimeMinutes("12:15 AM"), 15);
  assert.equal(parseTimeMinutes("junk"), null);
  assert.equal(clockLabel(at(17, 45)), "5:45 PM");
  assert.equal(blockLabel(DEFAULT_BLOCKS[0]), "7:30 AM–12:00 PM");
});

test("the clock-out grace stops at 11:59 PM", () => {
  assert.equal(blockGraceEnd(night), at(22, 15));
  assert.equal(blockGraceEnd(b(at(20), at(23, 50))), at(23, 59));
});

test("blocks follow the rules: two at most, 30 min to 12 h, 30 min apart", () => {
  assert.equal(validBlocks([]), true);
  assert.equal(validBlocks(DEFAULT_BLOCKS), true);
  assert.equal(validBlocks([b(at(8), at(8, 20))]), false);
  assert.equal(validBlocks([b(at(6), at(18, 1))]), false);
  assert.equal(validBlocks([b(at(8), at(12)), b(at(12, 20), at(14))]), false);
  assert.equal(validBlocks([b(at(13), at(14)), b(at(8), at(9))]), false);
  assert.equal(validBlocks([b(at(8), at(9)), b(at(10), at(11)), b(at(12), at(13))]), false);
  assert.equal(validBlocks([b(at(20), 1440)]), false);
});

test("reads an officeHours document, skipping a day that breaks the rules", () => {
  const days = parseHoursDays(
    doc({ "1": [at(18), at(22)], "2": [], "3": [at(9), at(8)], "9": [1, 2] }),
  );
  assert.deepEqual(days.get(1), [night]);
  assert.deepEqual(days.get(2), []);
  assert.equal(days.has(3), false);
  assert.equal(days.has(9), false);
  assert.equal(parseHoursDays(undefined).size, 0);
});

test("a day that isn't a list follows the office, as in the app", () => {
  const days = parseHoursDays({
    days: {
      mapValue: {
        fields: {
          "1": { stringValue: "off" },
          "2": { nullValue: null },
          "3": { arrayValue: {} },
        },
      },
    },
  });
  assert.equal(days.has(1), false);
  assert.equal(days.has(2), false);
  // An empty list is a day off.
  assert.deepEqual(days.get(3), []);
});

test("own hours beat the office's, which beat the default", () => {
  const office = parseHoursDays(doc({ "1": [at(18), at(22)], "2": [] }));
  const own = parseHoursDays(doc({ "1": [at(19), at(21)] }));
  assert.deepEqual(resolveBlocks(own, office, 1), {
    blocks: [b(at(19), at(21))],
    source: "own",
  });
  // A day the own hours leave out follows the office.
  assert.deepEqual(resolveBlocks(own, office, 2), { blocks: [], source: "office" });
  assert.deepEqual(resolveBlocks(null, office, 3), {
    blocks: DEFAULT_BLOCKS,
    source: "default",
  });
  assert.deepEqual(resolveBlocks(null, null, 7).source, "default");
});

test("clock-in opens 15 minutes early and closes at the block's end", () => {
  assert.equal(blockForClockIn([night], at(17, 44)), null);
  assert.deepEqual(blockForClockIn([night], at(17, 45)), night);
  assert.deepEqual(blockForClockIn([night], at(21, 59)), night);
  assert.equal(blockForClockIn([night], at(22)), null);
  // Between two blocks, the later one once it has opened.
  assert.deepEqual(blockForClockIn(DEFAULT_BLOCKS, at(12, 20)), DEFAULT_BLOCKS[1]);
  assert.equal(blockForClockIn(DEFAULT_BLOCKS, at(12, 10)), null);
  assert.equal(blockForClockIn([], at(9)), null);
});

test("a record keeps its own block; an older one goes by its time-in", () => {
  assert.deepEqual(recordBlock(at(18), at(22), "6:05 PM"), night);
  assert.deepEqual(recordBlock(null, null, "8:00 AM"), DEFAULT_BLOCKS[0]);
  assert.deepEqual(recordBlock(null, null, "12:00 PM"), DEFAULT_BLOCKS[0]);
  assert.deepEqual(recordBlock(null, null, "1:00 PM"), DEFAULT_BLOCKS[1]);
  assert.equal(recordBlock(null, null, "??"), null);
  assert.deepEqual(legacyBlock(at(6)), DEFAULT_BLOCKS[0]);
});

const rec = (timeIn: string, block: unknown, isInvalid = false) => ({
  timeIn,
  block,
  isInvalid,
});

test("a record can be closed until its grace runs out, then it is stale", () => {
  const evening = rec("6:00 PM", night);
  assert.equal(sortOpenRecords([evening], at(22, 15)).current, evening);
  const late = sortOpenRecords([evening], at(22, 16));
  assert.equal(late.current, undefined);
  assert.deepEqual(late.stale, [evening]);
});

test("an afternoon scan never closes a morning record", () => {
  const morning = rec("8:00 AM", DEFAULT_BLOCKS[0]);
  const r = sortOpenRecords([morning], at(13));
  assert.equal(r.current, undefined);
  assert.deepEqual(r.stale, [morning]);
});

test("an invalid or unreadable record is never closed", () => {
  const flagged = rec("1:00 PM", DEFAULT_BLOCKS[1], true);
  const unreadable = rec("??", null);
  const r = sortOpenRecords([flagged, unreadable], at(14));
  assert.equal(r.current, undefined);
  assert.deepEqual(r.stale, [flagged, unreadable]);
});

test("pay runs only inside the block", () => {
  // Clocked in early, out within the grace: paid start to end.
  assert.equal(paidMinutes(night, at(17, 50), at(22, 10)), 240);
  assert.equal(paidMinutes(night, at(18, 30), at(20)), 90);
  assert.equal(paidMinutes(night, at(17, 50), at(17, 55)), 0);
});

test("late from the block's start, unless a class was going on", () => {
  assert.deepEqual(lateMinutes(night, at(18, 12), []), {
    minutes: 12,
    start: at(18),
  });
  assert.equal(lateMinutes(night, at(17, 50), []).minutes, 0);
  // A class until 6:30 PM: the hours really start then, and the message
  // names that start.
  assert.deepEqual(lateMinutes(night, at(18, 35), [b(at(17), at(18, 30))]), {
    minutes: 5,
    start: at(18, 30),
  });
  assert.equal(
    lateMinutes(night, at(18, 20), [b(at(17), at(18, 30))]).minutes,
    0,
  );
  // Back-to-back classes push it further.
  assert.deepEqual(
    lateMinutes(night, at(19, 40), [b(at(17), at(18, 30)), b(at(18, 30), at(19, 30))]),
    { minutes: 10, start: at(19, 30) },
  );
});

test("the reminder is 30 minutes before the end, on the job's 5-minute slot", () => {
  assert.equal(reminderMinute(night, at(18)), at(21, 30));
  assert.equal(reminderMinute(b(at(18), at(21, 47)), at(18)), at(21, 15));
  // Clocked in at or after the reminder time: none.
  assert.equal(reminderMinute(night, at(21, 30)), null);
  assert.equal(slotKey("20261217", at(21, 30)), "20261217-2130");
  assert.equal(slotKey("20261217", at(7, 5)), "20261217-0705");
});

test("QR keys name the day and the block; old AM/PM keys the default blocks", () => {
  assert.deepEqual(qrKeyBlock("20261217-1800-2200"), {
    day: "20261217",
    block: night,
  });
  assert.deepEqual(qrKeyBlock("20261217-AM"), {
    day: "20261217",
    block: DEFAULT_BLOCKS[0],
  });
  assert.deepEqual(qrKeyBlock("20261217-PM")?.block, DEFAULT_BLOCKS[1]);
  assert.equal(qrKeyBlock("20261217-2200-1800"), null);
  // Minutes past 59 aren't a time.
  assert.equal(qrKeyBlock("20261217-0760-1200"), null);
  assert.equal(qrKeyBlock("20261217-0730-1199"), null);
  assert.equal(qrKeyBlock("junk"), null);
  assert.equal(qrKeyBlock(null), null);
});

test("a code takes clock-ins from 15 minutes early until the grace ends", () => {
  assert.equal(qrLiveness(night, at(17, 44)), "early");
  assert.equal(qrLiveness(night, at(17, 45)), "live");
  assert.equal(qrLiveness(night, at(22, 15)), "live");
  assert.equal(qrLiveness(night, at(22, 16)), "over");
});
