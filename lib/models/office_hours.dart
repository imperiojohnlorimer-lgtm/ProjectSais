/// Office hours: when an office's Student Assistants work, set by its
/// Supervisor (or the Head) instead of the fixed 7:30 AM–12:00 PM and
/// 12:30 PM–5:00 PM of before.
///
/// An office keeps one `officeHours/{officeId}` document with all seven
/// days; a Student Assistant may have their own hours on top
/// (`officeHours/{officeId}__{uid}`), any of the days, a missing day
/// following the office. No document at all means the default hours, every
/// day. Each day has at most two stretches ("blocks") of work.
///
/// These rules mirror the "hours rules" of the clock-attendance function,
/// which decides every scan: keep them in step.
library;

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

import 'recurring_schedule.dart';

/// How early before a block starts a Student Assistant may clock in. Pay
/// still starts at the block's start.
const earlyClockInMinutes = 15;

/// How long after a block ends a Student Assistant may still clock out.
/// Pay stops at the block's end.
const clockOutGraceMinutes = 15;

/// The last minute of a day: nothing runs past midnight.
const lastMinuteOfDay = 23 * 60 + 59;

const minBlockMinutes = 30;
const maxBlockMinutes = 12 * 60;

/// The least time between a day's two blocks: the first one's clock-out
/// grace and the second one's early clock-in must not overlap. Work without
/// a break is one block.
const minGapMinutes = 30;
const maxBlocksPerDay = 2;

/// One stretch of work, in minutes past midnight (Philippine time).
class HoursBlock {
  final int start;
  final int end;

  const HoursBlock(this.start, this.end);

  /// When clock-in opens: [earlyClockInMinutes] before the start.
  int get opensAt =>
      start - earlyClockInMinutes < 0 ? 0 : start - earlyClockInMinutes;

  /// The last minute a clock-out still closes a record of this block.
  int get graceEnd => end + clockOutGraceMinutes > lastMinuteOfDay
      ? lastMinuteOfDay
      : end + clockOutGraceMinutes;

  int get minutes => end - start;

  /// `7:30 AM–12:00 PM`.
  String get label => '${minutesLabel(start)}–${minutesLabel(end)}';

  /// Whether a code made for this block is accepted at [minute]: from
  /// [opensAt] to [graceEnd].
  bool isOpenAt(int minute) => opensAt <= minute && minute <= graceEnd;

  @override
  bool operator ==(Object other) =>
      other is HoursBlock && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => 'HoursBlock($label)';
}

/// The hours that apply where nothing was set: 7:30 AM–12:00 PM and
/// 12:30 PM–5:00 PM, every day.
const defaultHoursBlocks = [HoursBlock(450, 720), HoursBlock(750, 1020)];

/// `9:00 AM` for minutes after midnight.
String minutesLabel(int minutes) {
  final hour = minutes ~/ 60;
  final minute = minutes % 60;
  final shown = hour % 12 == 0 ? 12 : hour % 12;
  return '$shown:${minute.toString().padLeft(2, '0')} '
      '${hour < 12 ? 'AM' : 'PM'}';
}

const weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// "7:30 AM–12:00 PM, 12:30 PM–5:00 PM", or "Day off" for none.
String hoursSummary(List<HoursBlock> blocks) =>
    blocks.isEmpty ? 'Day off' : blocks.map((b) => b.label).join(', ');

/// What is wrong with one day's [blocks], or null when they can be saved:
/// at most two, each 30 minutes to 12 hours within the day, in order, at
/// least [minGapMinutes] apart. The Firestore rules check the same.
String? blocksProblem(List<HoursBlock> blocks) {
  if (blocks.length > maxBlocksPerDay) return 'At most two stretches a day.';
  for (final b in blocks) {
    if (b.start < 0 || b.end > lastMinuteOfDay || b.start >= b.end) {
      return 'Each stretch must end after it starts, on the same day.';
    }
    if (b.minutes < minBlockMinutes) {
      return 'Each stretch must be at least 30 minutes long.';
    }
    if (b.minutes > maxBlockMinutes) {
      return 'A stretch can be at most 12 hours long.';
    }
  }
  if (blocks.length == 2) {
    if (blocks[1].start < blocks[0].end) {
      return 'The second stretch must start after the first one ends.';
    }
    if (blocks[1].start - blocks[0].end < minGapMinutes) {
      return 'Leave at least 30 minutes between the two stretches (or make '
          'them one).';
    }
  }
  return null;
}

/// One office's hours, or one Student Assistant's own hours in an office
/// (`officeHours/{id}`).
class OfficeHours {
  final String officeId;

  /// The Student Assistant these are the own hours of; empty for the
  /// office's hours.
  final String assistantId;

  /// Monday = 1 … Sunday = 7. A day left out follows the office (own hours
  /// only; an office's document has every day). An empty list is a day off.
  final Map<int, List<HoursBlock>> days;
  final String updatedById;
  final String updatedByName;
  final String updatedByRole;
  final DateTime? updatedAt;

  const OfficeHours({
    required this.officeId,
    this.assistantId = '',
    required this.days,
    this.updatedById = '',
    this.updatedByName = '',
    this.updatedByRole = '',
    this.updatedAt,
  });

  bool get isOwn => assistantId.isNotEmpty;

  String get id => idFor(officeId, assistantId);

  /// The document id: the office's id, or `{officeId}__{uid}` for own hours.
  static String idFor(String officeId, [String assistantId = '']) =>
      assistantId.isEmpty ? officeId : '${officeId}__$assistantId';

  /// The default hours as an office document, every day.
  static OfficeHours defaultsFor(String officeId) => OfficeHours(
    officeId: officeId,
    days: {for (var d = 1; d <= 7; d++) d: defaultHoursBlocks},
  );

  /// [weekday]'s blocks, or null when this document doesn't set that day.
  List<HoursBlock>? blocksOn(int weekday) => days[weekday];

  factory OfficeHours.fromJson(Map<String, dynamic> json) {
    final days = <int, List<HoursBlock>>{};
    final raw = json['days'];
    if (raw is Map) {
      for (final entry in raw.entries) {
        final day = int.tryParse(entry.key.toString());
        if (day == null || day < 1 || day > 7) continue;
        final list = entry.value;
        if (list is! List) continue;
        final numbers = [for (final n in list) n is num ? n.toInt() : null];
        if (numbers.contains(null) || numbers.length.isOdd) continue;
        final blocks = [
          for (var i = 0; i + 1 < numbers.length; i += 2)
            HoursBlock(numbers[i]!, numbers[i + 1]!),
        ];
        // A day that breaks the rules is left out: it then follows the
        // office (or the default), as the server reads it.
        if (blocksProblem(blocks) != null) continue;
        days[day] = blocks;
      }
    }
    final at = json['updatedAt'];
    final DateTime? updatedAt = at is Timestamp
        ? at.toDate()
        : at is DateTime
        ? at
        : at is String
        ? DateTime.tryParse(at)
        : null;
    return OfficeHours(
      officeId: json['officeId']?.toString() ?? '',
      assistantId: json['assistantId']?.toString() ?? '',
      days: days,
      updatedById: json['updatedById']?.toString() ?? '',
      updatedByName: json['updatedByName']?.toString() ?? '',
      updatedByRole: json['updatedByRole']?.toString() ?? '',
      updatedAt: updatedAt,
    );
  }

  /// The fields saved, minus `updatedAt` (a server timestamp) and the
  /// signer: days as flat lists `[start1, end1, start2, end2]`.
  Map<String, dynamic> daysJson() => {
    for (final entry in days.entries)
      '${entry.key}': [
        for (final b in entry.value) ...[b.start, b.end],
      ],
  };
}

/// Whose hours decided a day: the Student Assistant's own, the office's,
/// or the default.
class ResolvedHours {
  final List<HoursBlock> blocks;

  /// 'own', 'office' or 'default'.
  final String source;

  const ResolvedHours(this.blocks, this.source);
}

/// The hours that apply on [weekday]: the own hours' day when it is set,
/// else the office's, else the default.
ResolvedHours resolveHours({
  OfficeHours? own,
  OfficeHours? office,
  required int weekday,
}) {
  final mine = own?.blocksOn(weekday);
  if (mine != null) return ResolvedHours(mine, 'own');
  final theirs = office?.blocksOn(weekday);
  if (theirs != null) return ResolvedHours(theirs, 'office');
  return const ResolvedHours(defaultHoursBlocks, 'default');
}

/// The block a clock-in at [minute] belongs to: one that has opened
/// (up to [earlyClockInMinutes] early) and not yet ended. Of two, the
/// later-starting one.
HoursBlock? blockForClockIn(List<HoursBlock> blocks, int minute) {
  HoursBlock? found;
  for (final b in blocks) {
    if (b.opensAt <= minute && minute < b.end) {
      if (found == null || b.start > found.start) found = b;
    }
  }
  return found;
}

/// The block of a record saved before office hours existed, from its
/// time-in: up to 12:00 PM the default morning, else the afternoon (as the
/// old missed time-out sweep decided).
HoursBlock legacyBlockFor(int timeInMinute) =>
    timeInMinute <= 720 ? defaultHoursBlocks[0] : defaultHoursBlocks[1];

/// The minutes of [inMinute]..[outMinute] that fall inside [block]: pay
/// starts at the block's start and stops at its end.
int paidMinutesIn(HoursBlock block, int inMinute, int outMinute) {
  final from = inMinute > block.start ? inMinute : block.start;
  final to = outMinute < block.end ? outMinute : block.end;
  return to > from ? to - from : 0;
}

String _hhmm(int minutes) =>
    '${(minutes ~/ 60).toString().padLeft(2, '0')}'
    '${(minutes % 60).toString().padLeft(2, '0')}';

String _yyyymmdd(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}'
    '${day.month.toString().padLeft(2, '0')}'
    '${day.day.toString().padLeft(2, '0')}';

/// The session key a QR code is saved under: `yyyyMMdd-HHmm-HHmm` (the
/// day and the block it was made for).
String qrSessionKey(DateTime day, HoursBlock block) =>
    '${_yyyymmdd(day)}-${_hhmm(block.start)}-${_hhmm(block.end)}';

/// The day (`yyyyMMdd`) and block of a saved session key, or null. The
/// keys from before office hours (`yyyyMMdd-AM` / `-PM`) stand for the
/// default blocks.
({String day, HoursBlock block})? parseQrSessionKey(String? key) {
  final match = RegExp(
    r'^(\d{8})-(?:(AM|PM)|(\d{2})(\d{2})-(\d{2})(\d{2}))$',
  ).firstMatch(key ?? '');
  if (match == null) return null;
  final day = match.group(1)!;
  final half = match.group(2);
  if (half != null) {
    return (
      day: day,
      block: half == 'AM' ? defaultHoursBlocks[0] : defaultHoursBlocks[1],
    );
  }
  final start = int.parse(match.group(3)!) * 60 + int.parse(match.group(4)!);
  final end = int.parse(match.group(5)!) * 60 + int.parse(match.group(6)!);
  if (start >= end || end > lastMinuteOfDay) return null;
  return (day: day, block: HoursBlock(start, end));
}

/// `yyyyMMdd` for [day].
String qrDayKey(DateTime day) => _yyyymmdd(day);

/// The minute of [block]'s clock-out reminder for a record clocked in at
/// [timeIn]: 30 minutes before the end, rounded down to the 5-minute run of
/// the reminder job. Null when the clock-in came at or after that point.
int? reminderMinute(HoursBlock block, int timeIn) {
  final at = block.end - 30;
  if (timeIn >= at) return null;
  return at - at % 5;
}

/// `yyyyMMdd-HHmm`: the reminder job's slot for [minute] on [day].
String reminderSlot(DateTime day, int minute) =>
    '${_yyyymmdd(day)}-${_hhmm(minute)}';

/// The UTC moment [minute] past midnight, Philippine time, on [day] (whose
/// year, month and day are read as a Philippine date).
DateTime philippineMomentUtc(DateTime day, int minute) => DateTime.utc(
  day.year,
  day.month,
  day.day,
).add(Duration(minutes: minute - 8 * 60));

/// One clash the Office hours editor warns about: a Student Assistant's
/// class during the hours being set.
class ClassClash {
  final String assistantName;
  final int weekday;
  final RecurringScheduleRule meeting;

  const ClassClash(this.assistantName, this.weekday, this.meeting);

  /// "Juan has a class Mon 6:00 PM–7:30 PM during these hours."
  String get message =>
      '$assistantName has a class ${weekdayNames[weekday - 1].substring(0, 3)} '
      '${RecurringScheduleRule.formatTime(meeting.startTime)}–'
      '${RecurringScheduleRule.formatTime(meeting.endTime)} during these '
      'hours.';
}

/// The classes of [assistants] (each with the subjects of their class
/// schedule in effect) that overlap [days]' blocks. Only a warning: the
/// class rules still stop clock-in during class and cut the pay.
List<ClassClash> classClashes(
  Map<int, List<HoursBlock>> days,
  List<({String name, List<RecurringScheduleRule> subjects})> assistants,
) {
  final clashes = <ClassClash>[];
  for (final weekday in days.keys.toList()..sort()) {
    final blocks = days[weekday]!;
    for (final assistant in assistants) {
      for (final subject in assistant.subjects) {
        if (subject.weekday != weekday) continue;
        final start = subject.startTime.hour * 60 + subject.startTime.minute;
        final end = subject.endTime.hour * 60 + subject.endTime.minute;
        if (end <= start) continue;
        if (blocks.any((b) => start < b.end && b.start < end)) {
          clashes.add(ClassClash(assistant.name, weekday, subject));
        }
      }
    }
  }
  return clashes;
}

/// Minutes past midnight for a `2:36 PM`-style time (the way attendance
/// records save them), or null.
int? parseClockMinutes(String value) {
  final match = RegExp(
    r'^(\d{1,2}):(\d{2})\s*(AM|PM)$',
    caseSensitive: false,
  ).firstMatch(value.trim());
  if (match == null) return null;
  var hour = int.parse(match.group(1)!) % 12;
  if (match.group(3)!.toUpperCase() == 'PM') hour += 12;
  return hour * 60 + int.parse(match.group(2)!);
}

/// A week of hours in short lines, days with the same hours run together:
/// "Mon–Fri: 7:30 AM–12:00 PM, 12:30 PM–5:00 PM", "Sat–Sun: Day off".
/// [blocksOn] gives a weekday's blocks (Monday = 1); a day it leaves null
/// is "Same as office" (own hours only).
List<String> weekSummary(List<HoursBlock>? Function(int weekday) blocksOn) {
  const short = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  String text(List<HoursBlock>? blocks) =>
      blocks == null ? 'Same as office' : hoursSummary(blocks);
  final lines = <String>[];
  var from = 1;
  while (from <= 7) {
    final value = text(blocksOn(from));
    var to = from;
    while (to < 7 && text(blocksOn(to + 1)) == value) {
      to++;
    }
    final days = from == to
        ? short[from - 1]
        : '${short[from - 1]}–${short[to - 1]}';
    lines.add('$days: $value');
    from = to + 1;
  }
  return lines;
}
