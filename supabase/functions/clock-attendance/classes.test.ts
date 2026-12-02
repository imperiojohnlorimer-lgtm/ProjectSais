// Run with: node --test classes.test.ts   (Node 23.6 or later)
//
// Tests the "class rules" region of index.ts: no clock-in during a class
// on the approved class schedule, and hours that stop when a class starts.
// index.ts itself can't be imported here (it needs Deno's npm:/jsr: imports
// and starts the server), so the region is cut out, its types stripped, and
// loaded as a module.
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { stripTypeScriptTypes } from "node:module";

const source = readFileSync(new URL("./index.ts", import.meta.url), "utf8");
const start = source.indexOf("// #region class rules");
const end = source.indexOf("// #endregion class rules");
assert.ok(start >= 0 && end > start, "index.ts lost its class rules region");
const {
  parseClassVersions,
  classesOn,
  classNow,
  classCut,
  classLabel,
  minutesLabel,
} = await import(
  "data:text/javascript," +
    encodeURIComponent(stripTypeScriptTypes(source.slice(start, end)))
);

// Firestore REST values, as the function reads them.
const int = (n: number) => ({ integerValue: String(n) });
const str = (s: string) => ({ stringValue: s });
const subject = (
  label: string,
  weekday: number,
  [sh, sm]: [number, number],
  [eh, em]: [number, number],
  mode = "Face-to-Face",
) => ({
  mapValue: {
    fields: {
      label: str(label),
      weekday: int(weekday),
      startHour: int(sh),
      startMinute: int(sm),
      endHour: int(eh),
      endMinute: int(em),
      mode: str(mode),
      isSubject: { booleanValue: true },
    },
  },
});
const version = (
  effectiveFrom: string,
  subjects: unknown[],
  academicYear: string | null = "2026-2027",
) => ({
  mapValue: {
    fields: {
      effectiveFrom: str(effectiveFrom),
      academicYear: academicYear === null
        ? { nullValue: null }
        : str(academicYear),
      subjects: subjects.length ? { arrayValue: { values: subjects } } : {
        arrayValue: {},
      },
    },
  },
});
const doc = (...versions: unknown[]) => ({
  classSchedules: versions.length
    ? { arrayValue: { values: versions } }
    : { arrayValue: {} },
});

const MON = 1;
const IT401 = subject("IT 401", MON, [7, 30], [9, 0]);
const ONLINE = subject("IT 402", MON, [13, 0], [14, 30], "Online");
const versions = parseClassVersions(
  doc(version("2026-11-19", [IT401, ONLINE])),
);
const monday = classesOn(versions, "2026-11-23", MON, "2026-2027");

test("REST values become class meetings", () => {
  assert.deepEqual(monday, [
    { label: "IT 401", weekday: 1, start: 450, end: 540 },
    { label: "IT 402", weekday: 1, start: 780, end: 870 },
  ]);
});

test("no clock-in from the start of a class until it ends", () => {
  assert.equal(classNow(monday, 7 * 60 + 30)?.label, "IT 401");
  assert.equal(classNow(monday, 8 * 60 + 59)?.label, "IT 401");
  assert.equal(classNow(monday, 9 * 60), null);
  assert.equal(classNow(monday, 7 * 60 + 29), null);
});

test("an online class blocks too", () => {
  assert.equal(classNow(monday, 13 * 60 + 15)?.label, "IT 402");
});

test("other days, no schedule and another year have no classes", () => {
  assert.deepEqual(classesOn(versions, "2026-11-24", 2, "2026-2027"), []);
  assert.deepEqual(classesOn(versions, "2026-11-29", 7, "2026-2027"), []);
  assert.deepEqual(classesOn([], "2026-11-23", MON, "2026-2027"), []);
  assert.deepEqual(classesOn(versions, "2026-11-23", MON, "2027-2028"), []);
  // Before the version took effect.
  assert.deepEqual(classesOn(versions, "2026-11-16", MON, "2026-2027"), []);
});

test("a version with no year counts for any year", () => {
  const any = parseClassVersions(doc(version("2026-11-19", [IT401], null)));
  assert.equal(any[0].academicYear, null);
  assert.equal(classesOn(any, "2026-11-23", MON, "2027-2028").length, 1);
  assert.equal(classesOn(any, "2026-11-23", MON, null).length, 1);
});

test("the newest version started by that day is the one in effect", () => {
  const two = parseClassVersions(doc(
    version("2026-11-19", [IT401]),
    version("2026-12-01", [subject("IT 403", MON, [10, 0], [11, 0])]),
  ));
  assert.equal(classesOn(two, "2026-11-30", MON, "2026-2027")[0].label, "IT 401");
  assert.equal(classesOn(two, "2026-12-07", MON, "2026-2027")[0].label, "IT 403");
});

test("of two starting the same day, the later one in the list wins", () => {
  const tie = parseClassVersions(doc(
    version("2026-11-19", [IT401]),
    version("2026-11-19", [subject("IT 403", MON, [10, 0], [11, 0])]),
  ));
  assert.equal(classesOn(tie, "2026-11-23", MON, "2026-2027")[0].label, "IT 403");
});

test("hours stop when a class starts", () => {
  // 8:00 AM to 11:00 AM with a 9:00 class: pay stops at 9:00.
  const classes = [{ label: "IT 401", weekday: 1, start: 540, end: 600 }];
  assert.deepEqual(classCut(classes, 480, 660), {
    meeting: classes[0],
    at: 540,
  });
  // Clocked out right as the class started: nothing to cut.
  assert.equal(classCut(classes, 480, 540), null);
  // Clocked in when it ended: nothing to cut.
  assert.equal(classCut(classes, 600, 660), null);
});

test("a time-in inside a class earns nothing", () => {
  const cut = classCut(monday, 8 * 60, 10 * 60);
  assert.equal(cut.at, 8 * 60);
});

test("of two classes, the earlier one stops the hours", () => {
  const classes = [
    { label: "B", weekday: 1, start: 600, end: 660 },
    { label: "A", weekday: 1, start: 540, end: 570 },
  ];
  assert.equal(classCut(classes, 480, 700).meeting.label, "A");
});

test("malformed subjects and versions are skipped, not refused", () => {
  const broken = parseClassVersions({
    classSchedules: {
      arrayValue: {
        values: [
          { mapValue: { fields: { effectiveFrom: str("19 Nov") } } },
          { stringValue: "nonsense" },
          version("2026-11-19", [
            { mapValue: { fields: { label: str("No times"), weekday: int(1) } } },
            subject("Backwards", MON, [9, 0], [8, 0]),
            subject("Bad day", 9, [8, 0], [9, 0]),
            {
              mapValue: {
                fields: {
                  label: str("Doubles"),
                  weekday: { doubleValue: 1 },
                  startHour: { doubleValue: 10 },
                  startMinute: int(0),
                  endHour: int(11),
                  endMinute: int(0),
                },
              },
            },
          ]),
        ],
      },
    },
  });
  assert.equal(broken.length, 1);
  assert.deepEqual(broken[0].subjects.map((s: { label: string }) => s.label), [
    "Doubles",
  ]);
});

test("empty and missing schedules parse to nothing", () => {
  assert.deepEqual(parseClassVersions(undefined), []);
  assert.deepEqual(parseClassVersions({}), []);
  assert.deepEqual(parseClassVersions(doc()), []);
  const noSubjects = parseClassVersions(doc(version("2026-11-19", [])));
  assert.deepEqual(noSubjects[0].subjects, []);
});

test("labels read like the app's times", () => {
  assert.equal(minutesLabel(450), "7:30 AM");
  assert.equal(minutesLabel(720), "12:00 PM");
  assert.equal(minutesLabel(780), "1:00 PM");
  assert.equal(classLabel(monday[0]), "IT 401, 7:30 AM–9:00 AM");
});
