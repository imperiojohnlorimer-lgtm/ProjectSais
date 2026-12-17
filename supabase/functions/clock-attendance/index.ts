// Attendance clock-in/out, decided on the server.
//
// The device only sends the code it scanned. Everything that matters —
// whether that code is the session's, whether the window is open, whether
// this is a clock-in or a clock-out, and how many hours were worked — is
// settled here, against this server's clock.
//
// Firestore keeps `attendance` writable by staff only, so the record is
// written with a Firebase service account rather than the student's own
// token. That is the whole point: a student calling Firestore directly
// cannot create or edit their own attendance.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import {
  createRemoteJWKSet,
  importPKCS8,
  jwtVerify,
  SignJWT,
} from "npm:jose@5.10.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const firebaseProjectId = "sais-6168b";

// Set with: supabase secrets set FIREBASE_CLIENT_EMAIL=... FIREBASE_PRIVATE_KEY=...
const serviceAccountEmail = Deno.env.get("FIREBASE_CLIENT_EMAIL")!;
const serviceAccountKey = (Deno.env.get("FIREBASE_PRIVATE_KEY") ?? "")
  .replace(/\\n/g, "\n");

const firebaseKeys = createRemoteJWKSet(
  new URL(
    "https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com",
  ),
);

const documentsRoot =
  `https://firestore.googleapis.com/v1/projects/${firebaseProjectId}/databases/(default)/documents`;

// Attendance runs on Philippine wall-clock time, taken from this server.
// The phone's clock is never consulted: winding it forward was otherwise
// enough to clock in outside the allowed window.
const TZ_OFFSET_MINUTES = 8 * 60;

// #region hours rules
// hours.test.ts runs this region on its own, so it must not use anything
// from the rest of this file. (It stays in this file so the function
// deploys as a single index.ts, as the dashboard editor needs.)
//
// When a student assistant may work is set per office by its supervisor
// (or the Head): `officeHours/{officeId}`, every day of the week, and on
// top of that a student assistant's own hours, `officeHours/{officeId}__{uid}`
// (any days; a day left out follows the office). No document means the
// default hours below, every day. Each day has at most two blocks. These
// mirror lib/models/office_hours.dart: keep them in step.

/** One stretch of work, in minutes past midnight (Philippine time). */
export type HoursBlock = { start: number; end: number };

/** 7:30 AM–12:00 PM and 12:30 PM–5:00 PM, the hours before offices set
 * their own. */
export const DEFAULT_BLOCKS: HoursBlock[] = [
  { start: 450, end: 720 },
  { start: 750, end: 1020 },
];

/** How early before a block a clock-in is taken (pay starts at the
 * block's start). */
export const EARLY_MINUTES = 15;

/** How long after a block ends a clock-out still closes its record (pay
 * stops at the block's end). */
export const CLOCK_OUT_GRACE = 15;

/** Nothing runs past midnight. */
export const LAST_MINUTE = 23 * 60 + 59;

export type HoursSource = "own" | "office" | "default";

/** Minutes past midnight for a `2:36 PM`-style time, or null. */
export function parseTimeMinutes(value: string): number | null {
  const match = /^(\d{1,2}):(\d{2})\s*(AM|PM)$/i.exec((value ?? "").trim());
  if (!match) return null;
  let hour = parseInt(match[1], 10) % 12;
  if (match[3].toUpperCase() === "PM") hour += 12;
  return hour * 60 + parseInt(match[2], 10);
}

/** `9:00 AM` for minutes past midnight. */
export function clockLabel(minutes: number): string {
  const hour = Math.floor(minutes / 60);
  const minute = minutes % 60;
  const shown = hour % 12 === 0 ? 12 : hour % 12;
  return `${shown}:${String(minute).padStart(2, "0")} ${
    hour < 12 ? "AM" : "PM"
  }`;
}

/** `7:30 AM–12:00 PM`. */
export function blockLabel(block: HoursBlock): string {
  return `${clockLabel(block.start)}–${clockLabel(block.end)}`;
}

/** When clock-in opens for [block]. */
export function blockOpensAt(block: HoursBlock): number {
  return Math.max(0, block.start - EARLY_MINUTES);
}

/** The last minute a clock-out still closes a record of [block]. */
export function blockGraceEnd(block: HoursBlock): number {
  return Math.min(block.end + CLOCK_OUT_GRACE, LAST_MINUTE);
}

/** Whether one day's [blocks] follow the rules the app and the Firestore
 * rules hold them to: at most two, each 30 minutes to 12 hours within the
 * day, in order, 30 minutes or more apart. */
export function validBlocks(blocks: HoursBlock[]): boolean {
  if (blocks.length > 2) return false;
  for (const b of blocks) {
    if (!Number.isInteger(b.start) || !Number.isInteger(b.end)) return false;
    if (b.start < 0 || b.end > LAST_MINUTE || b.start >= b.end) return false;
    if (b.end - b.start < 30 || b.end - b.start > 720) return false;
  }
  return blocks.length < 2 || blocks[1].start - blocks[0].end >= 30;
}

// deno-lint-ignore no-explicit-any
type HoursRestValue = any;

/**
 * The days an `officeHours` document's REST fields set, Monday = 1: each a
 * flat list `[start1, end1, start2, end2]`. A day that can't be read or
 * breaks the rules is left out (it then follows the office, or the
 * default), and so is a document with no `days` at all.
 */
export function parseHoursDays(
  fields: Record<string, HoursRestValue> | undefined,
): Map<number, HoursBlock[]> {
  const days = new Map<number, HoursBlock[]>();
  const raw = fields?.days?.mapValue?.fields;
  if (!raw || typeof raw !== "object") return days;
  for (const [key, value] of Object.entries(raw)) {
    const day = Number(key);
    if (!Number.isInteger(day) || day < 1 || day > 7) continue;
    // Not a list at all: the day is left out and follows the office (or
    // the default), as the app reads it. An empty list is a day off.
    const list = (value as HoursRestValue)?.arrayValue;
    if (!list || typeof list !== "object") continue;
    const values = list.values ?? [];
    if (!Array.isArray(values)) continue;
    const numbers = values.map((v: HoursRestValue) => {
      const n = Number(v?.integerValue ?? v?.doubleValue);
      return Number.isInteger(n) ? n : null;
    });
    if (numbers.some((n: number | null) => n === null) || numbers.length % 2) {
      continue;
    }
    const blocks: HoursBlock[] = [];
    for (let i = 0; i < numbers.length; i += 2) {
      blocks.push({ start: numbers[i]!, end: numbers[i + 1]! });
    }
    if (!validBlocks(blocks)) continue;
    days.set(day, blocks);
  }
  return days;
}

/** The hours on [weekday]: the student assistant's own when they set
 * that day, else the office's, else the default. */
export function resolveBlocks(
  own: Map<number, HoursBlock[]> | null,
  office: Map<number, HoursBlock[]> | null,
  weekday: number,
): { blocks: HoursBlock[]; source: HoursSource } {
  const mine = own?.get(weekday);
  if (mine) return { blocks: mine, source: "own" };
  const theirs = office?.get(weekday);
  if (theirs) return { blocks: theirs, source: "office" };
  return { blocks: DEFAULT_BLOCKS, source: "default" };
}

/** The block a clock-in at [minute] falls in: opened (up to
 * EARLY_MINUTES early) and not yet ended. Of two, the later start. */
export function blockForClockIn(
  blocks: HoursBlock[],
  minute: number,
): HoursBlock | null {
  let found: HoursBlock | null = null;
  for (const b of blocks) {
    if (blockOpensAt(b) <= minute && minute < b.end) {
      if (found === null || b.start > found.start) found = b;
    }
  }
  return found;
}

/** A record from before office hours: its block from its time-in, as the
 * old sessions went (up to 12:00 PM the morning, else the afternoon). */
export function legacyBlock(timeInMinute: number): HoursBlock {
  return timeInMinute <= 720 ? DEFAULT_BLOCKS[0] : DEFAULT_BLOCKS[1];
}

/** The block a record was clocked in for: the one saved on it, else the
 * legacy one from its time-in. Null when neither can be read. */
export function recordBlock(
  blockStart: number | null,
  blockEnd: number | null,
  timeIn: string,
): HoursBlock | null {
  if (
    blockStart !== null && blockEnd !== null &&
    Number.isInteger(blockStart) && Number.isInteger(blockEnd) &&
    blockStart < blockEnd
  ) {
    return { start: blockStart, end: blockEnd };
  }
  const minutes = parseTimeMinutes(timeIn);
  return minutes === null ? null : legacyBlock(minutes);
}

export type OpenRecord = {
  timeIn: string;
  isInvalid: boolean;
  block: HoursBlock | null;
};

/**
 * Sorts today's still-clocked-in records into the one a scan at [minute]
 * clocks out of, and the stale ones.
 *
 * A record may be closed until its block's clock-out grace runs out. One
 * left open past that is a missed time-out: closing it now would credit
 * the hours in between. Those come back as [stale], to be flagged for the
 * supervisor, and the scan clocks in fresh. So does a record already
 * flagged invalid, or one whose time-in can't be read. A record still
 * within its block is neither (of two such, the later one is current).
 */
export function sortOpenRecords<T extends OpenRecord>(
  open: T[],
  minute: number,
): { current: T | undefined; stale: T[] } {
  let current: T | undefined;
  let currentIn = -1;
  const stale: T[] = [];
  for (const record of open) {
    const timeIn = parseTimeMinutes(record.timeIn);
    if (record.isInvalid || timeIn === null || record.block === null) {
      stale.push(record);
      continue;
    }
    if (minute > blockGraceEnd(record.block)) {
      stale.push(record);
      continue;
    }
    if (timeIn > currentIn) {
      current = record;
      currentIn = timeIn;
    }
  }
  return { current, stale };
}

/** The minutes of [inMinute]..[outMinute] inside [block]: pay starts at
 * its start and stops at its end. */
export function paidMinutes(
  block: HoursBlock,
  inMinute: number,
  outMinute: number,
): number {
  const from = Math.max(inMinute, block.start);
  const to = Math.min(outMinute, block.end);
  return Math.max(0, to - from);
}

/**
 * How late a clock-in at [minute] is for [block]: minutes past its start,
 * the start pushed back past any class (on the student's schedule, as
 * `{start, end}`) going on then. [start] is the start it went by, for the
 * message. Zero minutes when on time or early.
 */
export function lateMinutes(
  block: HoursBlock,
  minute: number,
  classes: { start: number; end: number }[],
): { minutes: number; start: number } {
  let start = block.start;
  let moved = true;
  while (moved) {
    moved = false;
    for (const c of classes) {
      if (c.start <= start && start < c.end) {
        start = c.end;
        moved = true;
      }
    }
  }
  return { minutes: Math.max(0, minute - start), start };
}

/** The minute of the clock-out reminder for a record of [block] clocked in
 * at [timeInMinute]: 30 minutes before the end, rounded down to the
 * 5-minute run of the reminder job. Null when the clock-in came at or
 * after that point. */
export function reminderMinute(
  block: HoursBlock,
  timeInMinute: number,
): number | null {
  const at = block.end - 30;
  if (timeInMinute >= at) return null;
  return at - (at % 5);
}

/** `yyyyMMdd-HHmm`, the reminder job's slot for [minute] on [dayKey]. */
export function slotKey(dayKey: string, minute: number): string {
  return `${dayKey}-${String(Math.floor(minute / 60)).padStart(2, "0")}` +
    String(minute % 60).padStart(2, "0");
}

/** The day (`yyyyMMdd`) and block a QR code was saved for, from its
 * session key: `yyyyMMdd-HHmm-HHmm`, or the older `yyyyMMdd-AM` /
 * `yyyyMMdd-PM` for the default blocks. Null when it can't be read. */
export function qrKeyBlock(
  key: string | null,
): { day: string; block: HoursBlock } | null {
  const match = /^(\d{8})-(?:(AM|PM)|(\d{2})(\d{2})-(\d{2})(\d{2}))$/.exec(
    key ?? "",
  );
  if (!match) return null;
  if (match[2]) {
    return {
      day: match[1],
      block: match[2] === "AM" ? DEFAULT_BLOCKS[0] : DEFAULT_BLOCKS[1],
    };
  }
  if (Number(match[4]) >= 60 || Number(match[6]) >= 60) return null;
  const start = Number(match[3]) * 60 + Number(match[4]);
  const end = Number(match[5]) * 60 + Number(match[6]);
  if (!(start < end) || end > LAST_MINUTE) return null;
  return { day: match[1], block: { start, end } };
}

export type QrLiveness = "live" | "early" | "over";

/** Whether a code made for [block] takes a clock-in at [minute]: from
 * EARLY_MINUTES before its start until its clock-out grace runs out. */
export function qrLiveness(block: HoursBlock, minute: number): QrLiveness {
  if (minute < blockOpensAt(block)) return "early";
  if (minute > blockGraceEnd(block)) return "over";
  return "live";
}
// #endregion hours rules

// #region qr rules
// qr.test.ts runs this region on its own, so it must not use anything from
// the rest of this file.

/**
 * Where a saved code stands now: `live` (takes a clock-in), `early` (its
 * hours haven't opened; [opens] says when), `over` (its hours and their
 * clock-out grace have ended; [hours] names them), or `old` (saved for
 * another day, or unreadable).
 */
export type CodeWindow =
  | { state: "live" }
  | { state: "early"; opens: string }
  | { state: "over"; hours: string }
  | { state: "old" };

/** One of the student's offices and the code saved for it, if any. */
export type OfficeCode = {
  officeId: string;
  officeName: string;
  token: string | null;
  window: CodeWindow;
};

export type QrVerdict =
  | { ok: true; officeId: string }
  | { ok: false; status: number; error: string };

/**
 * Whether [scanned] lets this student clock in or out now.
 *
 * Each office has its own code, so only a code saved for one of the
 * student's own offices ([mine]) counts. A clock-in needs the code's hours
 * to be open now; a clock-out ([clockOut]: the student has a record still
 * open within its block) takes any of today's codes for their office, so a
 * code replaced for later hours doesn't strand anyone, but only the code of
 * the office the open record was clocked in at ([clockedInAt], its
 * `officeId`; any of theirs for an older record without one). [otherOffice] names
 * the office the code belongs to when it is someone else's (looked up only
 * when it matched exactly one office), so the message can say where to
 * scan instead.
 */
export function qrVerdict(
  scanned: string,
  mine: OfficeCode[],
  otherOffice: string | null,
  clockOut: boolean,
  clockedInAt = "",
): QrVerdict {
  if (mine.length === 0) {
    return {
      ok: false,
      status: 409,
      error: "You aren't placed in an office yet, so there's no attendance " +
        "QR for you. Ask the Head to place you.",
    };
  }
  const match = mine.find((office) => office.token === scanned);
  if (match) {
    const window = match.window;
    if (window.state === "old") {
      return {
        ok: false,
        status: 409,
        error: "That QR code was for an earlier day. Ask your supervisor " +
          "for the current one.",
      };
    }
    if (clockOut && clockedInAt !== "" && match.officeId !== clockedInAt) {
      const there = mine
        .find((office) => office.officeId === clockedInAt)
        ?.officeName.trim();
      return {
        ok: false,
        status: 409,
        error: "You clocked in at " +
          (there ? there : "another office") +
          ": scan that office's QR code to clock out.",
      };
    }
    if (clockOut || window.state === "live") {
      return { ok: true, officeId: match.officeId };
    }
    if (window.state === "early") {
      return {
        ok: false,
        status: 409,
        error: `That QR code opens at ${window.opens}.`,
      };
    }
    return {
      ok: false,
      status: 409,
      error: `That QR code was for ${window.hours}, which has ended. Ask ` +
        "your supervisor for the current one.",
    };
  }
  const names = mine
    .map((office) => office.officeName.trim())
    .filter((name) => name !== "");
  if (otherOffice && otherOffice.trim() !== "") {
    return {
      ok: false,
      status: 403,
      error: `That QR code is for ${otherOffice.trim()}. ` +
        (names.length > 0
          ? `Scan the one posted in ${names.join(" or ")}.`
          : "Scan the one posted in your own office."),
    };
  }
  return {
    ok: false,
    status: 403,
    error: "That is not a current attendance QR. Each office now has its " +
      "own code: ask your supervisor for the current one.",
  };
}
// #endregion qr rules

// #region record rules
// records.test.ts runs this region on its own, so it must not use anything
// from the rest of this file.

/**
 * The id for a student's next attendance record of a day: `prefix` is
 * `<student>_<yyyyMMdd>`, [names] the full names of the records already on
 * file for that student and date. Every clock-in takes the next number, so
 * two scans of the same clock-in (a double tap) ask for the same id and the
 * second is refused by Firestore instead of making a duplicate record.
 * Numbered from the highest one on file, not a count, so deleting a record
 * never hands out an id that is still in use.
 */
export function nextAttendanceId(prefix: string, names: string[]): string {
  let next = 0;
  for (const name of names) {
    const id = name.split("/").pop() ?? "";
    if (!id.startsWith(`${prefix}_`)) continue;
    const number = Number(id.slice(prefix.length + 1));
    if (Number.isInteger(number) && number >= next) next = number + 1;
  }
  return `${prefix}_${next}`;
}

/**
 * Whether one of today's sessions was closed in this very minute: a scan
 * right after a clock-out is a second tap on the same code, not someone
 * clocking back in.
 */
export function justClockedOut(timeOuts: string[], now: string): boolean {
  return timeOuts.some((timeOut) => timeOut === now);
}
/**
 * Whether the open record was clocked in during this very minute: a scan
 * right after a clock-in is a second tap on the same code, which would
 * otherwise clock the student straight back out with no hours.
 */
export function justClockedIn(timeIn: string, now: string): boolean {
  return timeIn !== "" && timeIn === now;
}
// #endregion record rules

// #region class rules
// classes.test.ts runs this region on its own, so it must not use anything
// from the rest of this file.
//
// A student assistant can't clock in during a class on their approved
// class schedule, and a session's paid hours stop when a class starts.
// Only the approved versions count (`recurringSchedules/{uid}
// .classSchedules`, which only the Head may write), never the weekly rules
// a student can edit. These mirror the helpers in
// lib/models/class_schedule.dart: keep them in step.

/** One class meeting: Monday = 1, minutes after midnight. */
export type ClassMeeting = {
  label: string;
  weekday: number;
  start: number;
  end: number;
};

export type ClassVersion = {
  academicYear: string | null;
  effectiveFrom: string; // yyyy-MM-dd
  subjects: ClassMeeting[];
};

// deno-lint-ignore no-explicit-any
type RestValue = any;

function restNumber(value: RestValue): number | null {
  if (!value || typeof value !== "object") return null;
  const raw = value.integerValue ?? value.doubleValue;
  const n = typeof raw === "string" ? Number(raw) : raw;
  return typeof n === "number" && Number.isFinite(n) ? n : null;
}

function restString(value: RestValue): string | null {
  return value && typeof value.stringValue === "string"
    ? value.stringValue
    : null;
}

function restArray(value: RestValue): RestValue[] {
  const values = value?.arrayValue?.values;
  return Array.isArray(values) ? values : [];
}

function restFields(value: RestValue): Record<string, RestValue> {
  const fields = value?.mapValue?.fields;
  return fields && typeof fields === "object" ? fields : {};
}

/**
 * The approved class schedules in a `recurringSchedules` document's REST
 * fields. Anything malformed is skipped rather than refused: a broken
 * subject must not stop the rest from counting.
 */
export function parseClassVersions(
  fields: Record<string, RestValue> | undefined,
): ClassVersion[] {
  const versions: ClassVersion[] = [];
  for (const raw of restArray(fields?.classSchedules)) {
    const v = restFields(raw);
    const effectiveFrom = restString(v.effectiveFrom);
    if (!effectiveFrom || !/^\d{4}-\d{2}-\d{2}$/.test(effectiveFrom)) continue;
    const subjects: ClassMeeting[] = [];
    for (const rawSubject of restArray(v.subjects)) {
      const s = restFields(rawSubject);
      const weekday = restNumber(s.weekday);
      const parts = [s.startHour, s.startMinute, s.endHour, s.endMinute]
        .map(restNumber);
      if (weekday === null || parts.some((p) => p === null)) continue;
      const [sh, sm, eh, em] = parts as number[];
      const start = sh * 60 + sm;
      const end = eh * 60 + em;
      if (
        !Number.isInteger(weekday) || weekday < 1 || weekday > 7 ||
        !(end > start)
      ) {
        continue;
      }
      const label = (restString(s.label) ?? "").trim();
      subjects.push({ label: label || "Class", weekday, start, end });
    }
    versions.push({
      academicYear: restString(v.academicYear),
      effectiveFrom,
      subjects,
    });
  }
  return versions;
}

/**
 * The classes on [day] (yyyy-MM-dd, falling on [weekday], Monday = 1), from
 * the version in effect then: the newest one started by that day, of
 * [academicYear] when given (a version with no year counts for any). Of
 * two starting the same day, the later one in the list. Earliest first.
 */
export function classesOn(
  versions: ClassVersion[],
  day: string,
  weekday: number,
  academicYear: string | null,
): ClassMeeting[] {
  let best: ClassVersion | null = null;
  for (const v of versions) {
    if (v.effectiveFrom > day) continue;
    if (
      academicYear !== null && v.academicYear !== null &&
      v.academicYear !== academicYear
    ) {
      continue;
    }
    if (best === null || v.effectiveFrom >= best.effectiveFrom) best = v;
  }
  if (best === null) return [];
  return best.subjects
    .filter((s) => s.weekday === weekday)
    .sort((a, b) => a.start - b.start);
}

/** The class going on at [minute], or null. A class ending at 9:00 is
 * over at 9:00. */
export function classNow(
  classes: ClassMeeting[],
  minute: number,
): ClassMeeting | null {
  return classes.find((c) => c.start <= minute && minute < c.end) ?? null;
}

/**
 * Where a session from [inMinute] to [outMinute] stops counting: the
 * earliest class it runs into, and the minute pay stops (the class's
 * start, or the time-in itself when that fell in the class). Null when it
 * runs into none.
 */
export function classCut(
  classes: ClassMeeting[],
  inMinute: number,
  outMinute: number,
): { meeting: ClassMeeting; at: number } | null {
  let first: ClassMeeting | null = null;
  for (const c of classes) {
    if (c.start < outMinute && c.end > inMinute) {
      if (first === null || c.start < first.start) first = c;
    }
  }
  return first === null
    ? null
    : { meeting: first, at: Math.max(inMinute, first.start) };
}

/** `9:00 AM` for minutes after midnight. */
export function minutesLabel(minutes: number): string {
  const hour = Math.floor(minutes / 60);
  const minute = minutes % 60;
  const shown = hour % 12 === 0 ? 12 : hour % 12;
  return `${shown}:${String(minute).padStart(2, "0")} ${
    hour < 12 ? "AM" : "PM"
  }`;
}

/** `IT 401, 7:30 AM–9:00 AM`. */
export function classLabel(c: ClassMeeting): string {
  return `${c.label}, ${minutesLabel(c.start)}–${minutesLabel(c.end)}`;
}
// #endregion class rules

// The Admin's "Weekly Hours Cap" setting: at most this many hours are
// credited per Monday–Sunday week. The settings screen promises 20.
const WEEKLY_HOUR_CAP = 20;

const MONTHS = [
  "Jan", "Feb", "Mar", "Apr", "May", "Jun",
  "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
];

type WallClock = {
  year: number;
  month: number; // 0-based
  day: number;
  hour: number;
  minute: number;
};

function json(data: unknown, status = 200) {
  return Response.json(data, { status, headers: corsHeaders });
}

/** Philippine wall-clock fields for a UTC instant. */
function wallClock(instant: Date): WallClock {
  const shifted = new Date(instant.getTime() + TZ_OFFSET_MINUTES * 60000);
  return {
    year: shifted.getUTCFullYear(),
    month: shifted.getUTCMonth(),
    day: shifted.getUTCDate(),
    hour: shifted.getUTCHours(),
    minute: shifted.getUTCMinutes(),
  };
}

/** `yyyyMMdd` for the day of [wc]. */
function dayKeyOf(wc: WallClock): string {
  return String(wc.year).padStart(4, "0") +
    String(wc.month + 1).padStart(2, "0") +
    String(wc.day).padStart(2, "0");
}

/** Monday = 1 … Sunday = 7, from the Philippine date (before 8 AM in
 * Manila it is still the day before in UTC). */
function weekdayOf(wc: WallClock): number {
  return ((new Date(Date.UTC(wc.year, wc.month, wc.day)).getUTCDay() + 6) % 7) +
    1;
}

/** The instant [minutes] past midnight, Philippine time, on the day of
 * [wc]. */
function momentOf(wc: WallClock, minutes: number): Date {
  return new Date(
    Date.UTC(wc.year, wc.month, wc.day) +
      (minutes - TZ_OFFSET_MINUTES) * 60000,
  );
}

/** `Sep 21, 2026` — the shape the app and the DTR reader already use. */
function formattedDate(wc: WallClock) {
  return `${MONTHS[wc.month]} ${wc.day}, ${wc.year}`;
}

/** The seven dates, Monday to Sunday, of the week [wc] falls in. */
function weekDates(wc: WallClock): string[] {
  const day = Date.UTC(wc.year, wc.month, wc.day);
  const sinceMonday = (new Date(day).getUTCDay() + 6) % 7;
  return Array.from({ length: 7 }, (_, i) => {
    const d = new Date(day + (i - sinceMonday) * 86400000);
    return `${MONTHS[d.getUTCMonth()]} ${d.getUTCDate()}, ${d.getUTCFullYear()}`;
  });
}

/** `3.5` rather than `3.5000000001`, for messages. */
function hoursLabel(hours: number) {
  return String(Math.round(hours * 100) / 100);
}

/** `2:36 PM` — the shape the app already writes. */
function formattedTime(wc: WallClock) {
  const period = wc.hour < 12 ? "AM" : "PM";
  const hour = wc.hour % 12 === 0 ? 12 : wc.hour % 12;
  return `${hour}:${String(wc.minute).padStart(2, "0")} ${period}`;
}

/**
 * Elapsed hours between time-in and time-out. Mirrors
 * AppState._hoursBetween — including returning 0 when the times can't be
 * trusted — so hours computed here match hours computed anywhere else in
 * the app. Never guess a duration: these hours are paid, and a student who
 * clocks out a few seconds after clocking in worked 0 hours, not 4.
 */
function hoursBetween(timeIn: string, timeOut: string): number {
  const start = parseTimeMinutes(timeIn);
  const end = parseTimeMinutes(timeOut);
  if (start === null || end === null) return 0.0;
  const diff = end - start;
  if (diff <= 0) return 0.0;
  return diff / 60.0;
}

// ── Firestore admin access ──────────────────────────────────────────
// Supabase has no Firebase Admin SDK, so the service account is exchanged
// for a Google access token by hand and Firestore is driven over REST.
// The token lives an hour; cache it so a burst of scans doesn't mint one
// per request.
let cachedToken: { value: string; expiresAt: number } | null = null;

async function firestoreToken(): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.expiresAt > now + 60) return cachedToken.value;

  if (!serviceAccountEmail || !serviceAccountKey) {
    throw new Error(
      "FIREBASE_CLIENT_EMAIL / FIREBASE_PRIVATE_KEY are not set on this function.",
    );
  }

  const key = await importPKCS8(serviceAccountKey, "RS256");
  const assertion = await new SignJWT({
    scope: "https://www.googleapis.com/auth/datastore",
  })
    .setProtectedHeader({ alg: "RS256" })
    .setIssuer(serviceAccountEmail)
    .setSubject(serviceAccountEmail)
    .setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt(now)
    .setExpirationTime(now + 3600)
    .sign(key);

  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });

  if (!response.ok) {
    throw new Error(`Google token exchange failed: ${await response.text()}`);
  }

  const data = await response.json();
  cachedToken = {
    value: data.access_token,
    expiresAt: now + (data.expires_in ?? 3600),
  };
  return cachedToken.value;
}

/**
 * Hours already credited to [userId] on [dates]: completed records only,
 * leaving out archived and invalidated ones, as payroll does.
 */
async function hoursOn(
  userId: string,
  dates: string[],
  token: string,
): Promise<number> {
  const ask = (where: unknown) =>
    fetch(`${documentsRoot}:runQuery`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        structuredQuery: { from: [{ collectionId: "attendance" }], where },
      }),
    });
  const ofStudent = {
    fieldFilter: {
      field: { fieldPath: "studentId" },
      op: "EQUAL",
      value: { stringValue: userId },
    },
  };

  // Only the week's seven dates are read, not everything the student has
  // ever recorded. If Firestore won't run that combination, fall back to
  // all of the student's records (the rows are filtered below either way).
  let response = await ask({
    compositeFilter: {
      op: "AND",
      filters: [
        ofStudent,
        {
          fieldFilter: {
            field: { fieldPath: "date" },
            op: "IN",
            value: {
              arrayValue: {
                values: dates.map((date) => ({ stringValue: date })),
              },
            },
          },
        },
      ],
    },
  });
  if (!response.ok) response = await ask(ofStudent);
  if (!response.ok) {
    throw new Error(`Firestore query failed (${response.status}).`);
  }
  const wanted = new Set(dates);
  let total = 0;
  for (const row of await response.json()) {
    const fields = row?.document?.fields;
    if (!fields || !wanted.has(fields.date?.stringValue)) continue;
    if (!fields.timeOut?.stringValue) continue;
    if (fields.isArchived?.booleanValue === true) continue;
    if (fields.isInvalid?.booleanValue === true) continue;
    total += Number(
      fields.totalHours?.doubleValue ?? fields.totalHours?.integerValue ?? 0,
    );
  }
  return total;
}

async function getDocument(path: string, token: string) {
  const response = await fetch(`${documentsRoot}/${path}`, {
    headers: { Authorization: `Bearer ${token}` },
  });
  if (response.status === 404) return null;
  if (!response.ok) {
    throw new Error(`Firestore read failed (${response.status}).`);
  }
  return await response.json();
}

type QueryRow = {
  document?: {
    name: string;
    fields?: Record<
      string,
      { stringValue?: string; booleanValue?: boolean }
    >;
  };
};

/** Runs a structured query; rows without a document (none found) dropped. */
async function query(structuredQuery: unknown, token: string) {
  const response = await fetch(`${documentsRoot}:runQuery`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ structuredQuery }),
  });
  if (!response.ok) {
    throw new Error(`Firestore query failed (${response.status}).`);
  }
  const rows = await response.json();
  return (Array.isArray(rows) ? rows : [])
    .map((row: QueryRow) => row.document)
    .filter((doc): doc is NonNullable<QueryRow["document"]> => Boolean(doc));
}

const docId = (name: string) => name.split("/").pop() ?? "";

/**
 * The active offices that list [userId] among their student assistants.
 * The office document is the authority, as in the Firestore rules'
 * officeHeadsStudent. `isActive` is checked here rather than in the query:
 * a filter on it would drop offices saved without the field.
 */
async function officesOf(userId: string, token: string) {
  const docs = await query({
    from: [{ collectionId: "offices" }],
    where: {
      fieldFilter: {
        field: { fieldPath: "assistantIds" },
        op: "ARRAY_CONTAINS",
        value: { stringValue: userId },
      },
    },
  }, token);
  return docs
    .filter((doc) => doc.fields?.isActive?.booleanValue !== false)
    .map((doc) => ({
      id: docId(doc.name),
      name: doc.fields?.name?.stringValue ?? "",
    }));
}

/**
 * The name of the office whose saved code is [scanned], for the message
 * that tells a student they scanned another office's code. Null when no
 * office or more than one has it (a copied code names nobody), and the
 * name comes from the office itself, not from what was saved with the code.
 */
async function otherOfficeNameFor(
  scanned: string,
  token: string,
): Promise<string | null> {
  if (scanned.length > 300) return null;
  const docs = await query({
    from: [{ collectionId: "attendanceQr" }],
    where: {
      fieldFilter: {
        field: { fieldPath: "token" },
        op: "EQUAL",
        value: { stringValue: scanned },
      },
    },
    limit: 2,
  }, token);
  if (docs.length !== 1) return null;
  const office = await getDocument(
    `offices/${encodeURIComponent(docId(docs[0].name))}`,
    token,
  );
  return office?.fields?.name?.stringValue ?? null;
}

/**
 * The signed-in student's classes on the day of [wc] (see the class rules).
 * Any failure to read or understand their schedule document counts as no
 * classes: a broken document must never turn every scan into an error.
 * The app's checks fall back the same way.
 */
async function classesToday(
  userId: string,
  wc: WallClock,
  academicYear: string | null,
  token: string,
): Promise<ClassMeeting[]> {
  try {
    const doc = await getDocument(
      `recurringSchedules/${encodeURIComponent(userId)}`,
      token,
    );
    if (!doc) return [];
    const day = `${String(wc.year).padStart(4, "0")}-` +
      `${String(wc.month + 1).padStart(2, "0")}-` +
      `${String(wc.day).padStart(2, "0")}`;
    // From the Philippine date, not the server's: before 8 AM in Manila
    // it is still the day before in UTC.
    const weekday =
      ((new Date(Date.UTC(wc.year, wc.month, wc.day)).getUTCDay() + 6) % 7) +
      1;
    return classesOn(parseClassVersions(doc.fields), day, weekday, academicYear);
  } catch (error) {
    console.error("Could not read the class schedule:", error);
    return [];
  }
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return json({ error: "Only POST is supported." }, 405);
  }

  try {
    const authorization = request.headers.get("Authorization");
    if (!authorization?.startsWith("Bearer ")) {
      return json({ error: "Please sign in first." }, 401);
    }

    let verified;
    try {
      verified = await jwtVerify(
        authorization.substring("Bearer ".length),
        firebaseKeys,
        {
          issuer: `https://securetoken.google.com/${firebaseProjectId}`,
          audience: firebaseProjectId,
        },
      );
    } catch (_) {
      return json({ error: "Please sign in again." }, 401);
    }
    const userId = verified.payload.sub;
    if (!userId || typeof userId !== "string") {
      return json({ error: "Invalid Firebase user ID." }, 401);
    }
    // The app refuses unverified sign-ins, but a token can be minted without
    // the app, so check here too — as the Firestore rules do.
    if (verified.payload.email_verified !== true) {
      return json({ error: "Please verify your email address first." }, 403);
    }

    const body = await request.json().catch(() => ({}));
    const scanned = String(body?.token ?? "").trim();
    if (!scanned) {
      return json({ error: "No QR code was scanned." }, 400);
    }

    const token = await firestoreToken();

    const userDoc = await getDocument(
      `users/${encodeURIComponent(userId)}`,
      token,
    );
    if (!userDoc) {
      return json({ error: "This account has no profile." }, 403);
    }
    if (
      userDoc.fields?.deleted?.booleanValue === true ||
      userDoc.fields?.status?.stringValue === "Archived"
    ) {
      return json({ error: "This account has been deactivated." }, 403);
    }
    const status = userDoc.fields?.status?.stringValue;
    if (status === "Pending" || status === "Declined") {
      return json({ error: "This account is not active." }, 403);
    }
    const role = userDoc.fields?.role?.stringValue;
    if (role !== "Student Assistant") {
      return json(
        { error: "Only student assistants clock in with the attendance QR." },
        403,
      );
    }
    const studentName = userDoc.fields?.name?.stringValue ?? "";

    const wc = wallClock(new Date());
    const minute = wc.hour * 60 + wc.minute;
    const today = formattedDate(wc);
    const now = formattedTime(wc);
    const todayKey = dayKeyOf(wc);

    const queryResponse = await fetch(`${documentsRoot}:runQuery`, {
      method: "POST",
      headers: {
        Authorization: `Bearer ${token}`,
        "Content-Type": "application/json",
      },
      body: JSON.stringify({
        structuredQuery: {
          from: [{ collectionId: "attendance" }],
          where: {
            compositeFilter: {
              op: "AND",
              filters: [
                {
                  fieldFilter: {
                    field: { fieldPath: "studentId" },
                    op: "EQUAL",
                    value: { stringValue: userId },
                  },
                },
                {
                  fieldFilter: {
                    field: { fieldPath: "date" },
                    op: "EQUAL",
                    value: { stringValue: today },
                  },
                },
              ],
            },
          },
        },
      }),
    });

    if (!queryResponse.ok) {
      throw new Error(`Firestore query failed (${queryResponse.status}).`);
    }

    type AttendanceDoc = {
      name: string;
      updateTime?: string;
      fields?: Record<
        string,
        {
          stringValue?: string;
          booleanValue?: boolean;
          integerValue?: string;
          doubleValue?: number;
        }
      >;
    };
    const intField = (
      doc: AttendanceDoc,
      key: string,
    ): number | null => {
      const raw = doc.fields?.[key];
      const n = Number(raw?.integerValue ?? raw?.doubleValue);
      return raw && Number.isInteger(n) ? n : null;
    };
    const rows = await queryResponse.json();
    const openRecords = (Array.isArray(rows) ? rows : [])
      .map((row: { document?: AttendanceDoc }) => row.document)
      .filter((doc): doc is AttendanceDoc => Boolean(doc))
      .filter((doc) =>
        !doc.fields?.timeOut?.stringValue &&
        doc.fields?.isArchived?.booleanValue !== true
      )
      .map((doc) => {
        const timeIn = doc.fields?.timeIn?.stringValue ?? "";
        return {
          doc,
          timeIn,
          isInvalid: doc.fields?.isInvalid?.booleanValue === true,
          // The hours it was clocked in for, saved on it; a record from
          // before office hours goes by its time-in.
          block: recordBlock(
            intField(doc, "blockStart"),
            intField(doc, "blockEnd"),
            timeIn,
          ),
        };
      });

    // A record can be clocked out of until its block's clock-out grace
    // runs out; one left open past that is a missed time-out (see
    // sortOpenRecords).
    const { current, stale } = sortOpenRecords(openRecords, minute);

    // Each office has its own code (attendanceQr/{officeId}), so a student
    // assistant can only clock in with a code saved for an office they are
    // in. Read by office, never looked up by token: a supervisor could copy
    // a posted code into their own office's document, and a lookup by token
    // might then find the copy instead of the real office.
    const mine: OfficeCode[] = [];
    const codeOf = async (officeId: string, officeName: string) => {
      const code = await getDocument(
        `attendanceQr/${encodeURIComponent(officeId)}`,
        token,
      );
      const saved = qrKeyBlock(code?.fields?.sessionKey?.stringValue ?? null);
      let window: CodeWindow;
      if (!saved || saved.day !== todayKey) {
        window = { state: "old" };
      } else {
        const liveness = qrLiveness(saved.block, minute);
        window = liveness === "early"
          ? { state: "early", opens: clockLabel(blockOpensAt(saved.block)) }
          : liveness === "over"
          ? { state: "over", hours: blockLabel(saved.block) }
          : { state: "live" };
      }
      mine.push({
        officeId,
        officeName,
        token: code?.fields?.token?.stringValue ?? null,
        window,
      });
    };
    for (const office of await officesOf(userId, token)) {
      await codeOf(office.id, office.name);
    }
    // Clocked in with an office's code, then moved out of that office (or
    // it was closed): that office's code still clocks them out, so the
    // hours already worked aren't lost to a missed time-out.
    const clockedInAt = current?.doc.fields?.officeId?.stringValue ?? "";
    if (
      clockedInAt !== "" &&
      !mine.some((office) => office.officeId === clockedInAt)
    ) {
      const office = await getDocument(
        `offices/${encodeURIComponent(clockedInAt)}`,
        token,
      );
      await codeOf(clockedInAt, office?.fields?.name?.stringValue ?? "");
    }
    const matchesMine = mine.some((office) => office.token === scanned);
    const otherOffice = mine.length > 0 && !matchesMine
      ? await otherOfficeNameFor(scanned, token)
      : null;
    const verdict = qrVerdict(
      scanned,
      mine,
      otherOffice,
      Boolean(current),
      clockedInAt,
    );
    if (!verdict.ok) {
      return json({ error: verdict.error }, verdict.status);
    }

    let newlyInvalidated = 0;
    for (const record of stale) {
      if (record.isInvalid) continue;
      const flagged = await fetch(
        `${documentsRoot}/attendance/${encodeURIComponent(docId(record.doc.name))}` +
          "?updateMask.fieldPaths=isInvalid&currentDocument.exists=true",
        {
          method: "PATCH",
          headers: {
            Authorization: `Bearer ${token}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            fields: { isInvalid: { booleanValue: true } },
          }),
        },
      );
      if (flagged.status === 404) continue;
      if (!flagged.ok) {
        throw new Error(`Could not flag a missed time-out (${flagged.status}).`);
      }
      newlyInvalidated++;
    }
    const missedTimeOut = newlyInvalidated > 0;
    const open = current?.doc;

    const settings = await getDocument("meta/academic_year_settings", token);
    // Like the app, a cap setting that was never saved counts as on.
    const capOn = settings?.fields?.enforceHourCap?.booleanValue !== false;
    const weekHours = capOn ? await hoursOn(userId, weekDates(wc), token) : 0;
    const academicYear = settings?.fields?.academicYear?.stringValue ?? null;
    const classes = await classesToday(userId, wc, academicYear, token);

    if (open && current) {
      const timeIn = open.fields?.timeIn?.stringValue ?? "";
      if (justClockedIn(timeIn, now)) {
        // A second tap in the minute of the clock-in, not a clock-out.
        return json({ action: "in", time: timeIn });
      }
      const worked = hoursBetween(timeIn, now);
      const inMinute = parseTimeMinutes(timeIn);
      const block = current.block;
      // Pay runs only inside the block: from its start (an early clock-in
      // waits) to its end (the clock-out grace isn't paid).
      const paid = block && inMinute !== null
        ? paidMinutes(block, inMinute, minute) / 60
        : 0;
      const clipped = paid < worked;
      // Pay stops when a class on their schedule starts: they should have
      // clocked out for it.
      const from = block && inMinute !== null
        ? Math.max(inMinute, block.start)
        : null;
      const to = block ? Math.min(minute, block.end) : null;
      const cut = from !== null && to !== null && to > from
        ? classCut(classes, from, to)
        : null;
      const credited = cut && from !== null
        ? Math.min(paid, (cut.at - from) / 60)
        : paid;
      const classCutShort = credited < paid;
      // Credit no more than what's left of the week's cap. The time-in and
      // time-out stay as they happened; the fuller figures are kept
      // alongside.
      const totalHours = capOn
        ? Math.min(credited, Math.max(0, WEEKLY_HOUR_CAP - weekHours))
        : credited;
      const capped = totalHours < credited;

      const update: Record<string, unknown> = {
        timeOut: { stringValue: now },
        totalHours: { doubleValue: totalHours },
      };
      let mask =
        "?updateMask.fieldPaths=timeOut&updateMask.fieldPaths=totalHours";
      if (clipped) {
        update.hoursBeforeBlockClip = { doubleValue: worked };
        mask += "&updateMask.fieldPaths=hoursBeforeBlockClip";
      }
      if (classCutShort) {
        update.hoursBeforeClassCut = { doubleValue: paid };
        mask += "&updateMask.fieldPaths=hoursBeforeClassCut";
      }
      if (capped) {
        update.hoursBeforeWeeklyCap = { doubleValue: credited };
        mask += "&updateMask.fieldPaths=hoursBeforeWeeklyCap";
      }

      const updateGuard = open.updateTime
        ? `&currentDocument.updateTime=${encodeURIComponent(open.updateTime)}`
        : "";
      const patch = await fetch(
        `${documentsRoot}/attendance/${encodeURIComponent(docId(open.name))}` +
          `${mask}&currentDocument.exists=true${updateGuard}`,
        {
          method: "PATCH",
          headers: {
            Authorization: `Bearer ${token}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({ fields: update }),
        },
      );
      if (patch.status === 404 || patch.status === 412) {
        return json({
          error:
            "This attendance record was changed or removed while you scanned. " +
            "Check your attendance and try again.",
        }, 409);
      }
      if (!patch.ok) {
        throw new Error(`Could not save the time-out (${patch.status}).`);
      }
      let message = "";
      if (classCutShort && cut) {
        const why = `your class ${cut.meeting.label} started at ` +
          minutesLabel(cut.meeting.start) +
          (capped ? `, and the ${WEEKLY_HOUR_CAP}-hour weekly limit was reached` : "");
        const next = minute < cut.meeting.end
          ? `You can clock back in when it ends at ${minutesLabel(cut.meeting.end)}.`
          : "Next time, clock out before class and scan again after it.";
        message = `Clocked out. Only ${hoursLabel(totalHours)} of ` +
          `${hoursLabel(worked)} hours counted: ${why}. ${next}`;
      } else if (capped) {
        message = `Clocked out. Only ${hoursLabel(totalHours)} of ` +
          `${hoursLabel(worked)} hours counted: that reaches the ` +
          `${WEEKLY_HOUR_CAP}-hour weekly limit.`;
      } else if (clipped && block) {
        message = `Clocked out. ${hoursLabel(totalHours)} hours counted: ` +
          `your hours were ${blockLabel(block)}.`;
      }
      return json({
        action: "out",
        time: now,
        totalHours,
        ...(message && { message }),
      });
    }

    const allToday = (Array.isArray(rows) ? rows : [])
      .map((row: { document?: AttendanceDoc }) => row.document)
      .filter((doc): doc is AttendanceDoc => Boolean(doc));
    const todaysDocs = allToday.filter((doc) =>
      doc.fields?.isArchived?.booleanValue !== true
    );
    if (
      justClockedOut(
        todaysDocs.map((doc) => doc.fields?.timeOut?.stringValue ?? ""),
        now,
      )
    ) {
      return json({
        error: "You just clocked out. Scan again in a minute if you meant " +
          "to clock back in.",
      }, 409);
    }

    // The hours that apply today: the student's own in this office, else
    // the office's, else the default. A document that can't be read counts
    // as not set.
    const hoursDays = async (id: string) => {
      try {
        const doc = await getDocument(
          `officeHours/${encodeURIComponent(id)}`,
          token,
        );
        return doc ? parseHoursDays(doc.fields) : null;
      } catch (error) {
        console.error("Could not read office hours:", error);
        return null;
      }
    };
    const [ownDays, officeDays] = await Promise.all([
      hoursDays(`${verdict.officeId}__${userId}`),
      hoursDays(verdict.officeId),
    ]);
    const hours = resolveBlocks(ownDays, officeDays, weekdayOf(wc));
    const block = blockForClockIn(hours.blocks, minute);
    if (!block) {
      const later = hours.blocks.find((b) => minute < blockOpensAt(b));
      return json({
        error: hours.blocks.length === 0
          ? "You have no hours today, so you can't clock in."
          : later
          ? `Your hours today are ${hours.blocks.map(blockLabel).join(" and ")}. ` +
            `You can clock in from ${clockLabel(blockOpensAt(later))}.`
          : `Your hours today (${hours.blocks.map(blockLabel).join(" and ")}) ` +
            "are over.",
      }, 409);
    }

    const inClass = classNow(classes, minute);
    if (inClass) {
      return json({
        error: `You have a class now (${classLabel(inClass)}). You can ` +
          `clock in when it ends at ${minutesLabel(inClass.end)}.`,
      }, 409);
    }

    if (capOn && weekHours >= WEEKLY_HOUR_CAP) {
      return json({
        error: `You've already worked ${WEEKLY_HOUR_CAP} hours this week, ` +
          "the weekly limit. You can clock in again on Monday.",
      }, 409);
    }

    // Late only on the day's first clock-in for this block: coming back
    // after an errand or a class isn't.
    const firstOfBlock = !todaysDocs.some((doc) =>
      intField(doc, "blockStart") === block.start &&
      intField(doc, "blockEnd") === block.end
    );
    const lateness = firstOfBlock
      ? lateMinutes(block, minute, classes)
      : { minutes: 0, start: block.start };
    const late = lateness.minutes;
    const remindAt = reminderMinute(block, minute);

    const fields: Record<string, unknown> = {
      studentName: { stringValue: studentName },
      studentId: { stringValue: userId },
      date: { stringValue: today },
      timeIn: { stringValue: now },
      // The attendance stream orders by createdAt, and Firestore drops
      // documents missing the ordered field — so this is not optional.
      createdAt: { timestampValue: new Date().toISOString() },
      // The hours this clock-in is for, as they stood now: a later change
      // to the office's hours applies from the next one.
      blockStart: { integerValue: String(block.start) },
      blockEnd: { integerValue: String(block.end) },
      blockNo: { integerValue: String(hours.blocks.indexOf(block) + 1) },
      hoursSource: { stringValue: hours.source },
      // The Firestore rules keep an old app's missed time-out sweep from
      // voiding the record before this (plus the grace).
      blockEndsAt: { timestampValue: momentOf(wc, block.end).toISOString() },
    };
    if (late > 0) fields.lateMinutes = { integerValue: String(late) };
    if (remindAt !== null) {
      fields.remindSlot = { stringValue: slotKey(todayKey, remindAt) };
    }
    if (academicYear) fields.academicYear = { stringValue: academicYear };
    // Which office's code was scanned, kept for the record.
    fields.officeId = { stringValue: verdict.officeId };

    const recordId = nextAttendanceId(
      `${userId}_${todayKey}`,
      allToday.map((doc) => doc.name),
    );

    const created = await fetch(
      `${documentsRoot}/attendance?documentId=${encodeURIComponent(recordId)}`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${token}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ fields }),
      },
    );
    if (created.status === 409) {
      // The same clock-in arrived twice and the other one was saved first.
      return json({ action: "in", time: now });
    }
    if (!created.ok) {
      throw new Error(`Could not save the clock-in (${created.status}).`);
    }

    const notes: string[] = [];
    if (late > 0) {
      notes.push(
        `Clocked in, ${late} minute${late === 1 ? "" : "s"} late (your ` +
          (lateness.start === block.start
            ? `hours start at ${clockLabel(block.start)}).`
            : `hours start at ${clockLabel(lateness.start)}, after ` +
              "your class)."),
      );
    }
    if (missedTimeOut) {
      notes.push(
        (notes.length ? "" : "Clocked in. ") +
          "You didn't clock out of your earlier hours, so they weren't " +
          "counted — ask your supervisor to record your time-out.",
      );
    }
    return json({
      action: "in",
      time: now,
      ...(notes.length > 0 && { message: notes.join(" ") }),
    });
  } catch (error) {
    console.error("clock-attendance failed:", error);
    return json(
      { error: "The attendance server could not record that scan." },
      500,
    );
  }
});
