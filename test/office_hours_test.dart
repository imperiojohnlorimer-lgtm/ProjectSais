import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/models/recurring_schedule.dart';
import 'package:projectsais/screens/supervisor/dtr_accomplishment_report_screen.dart';

void main() {
  const morning = HoursBlock(450, 720);
  const afternoon = HoursBlock(750, 1020);

  group('HoursBlock', () {
    test('opens 15 minutes early and keeps a 15-minute grace', () {
      expect(morning.opensAt, 435);
      expect(morning.graceEnd, 735);
      expect(morning.label, '7:30 AM–12:00 PM');
      expect(morning.isOpenAt(434), isFalse);
      expect(morning.isOpenAt(435), isTrue);
      expect(morning.isOpenAt(735), isTrue);
      expect(morning.isOpenAt(736), isFalse);
    });

    test('grace is capped at 11:59 PM and opening at midnight', () {
      const late = HoursBlock(1320, 1439);
      expect(late.graceEnd, 1439);
      const early = HoursBlock(5, 120);
      expect(early.opensAt, 0);
    });
  });

  group('blocksProblem', () {
    test('accepts the default, one stretch and a day off', () {
      expect(blocksProblem(defaultHoursBlocks), isNull);
      expect(blocksProblem(const [HoursBlock(480, 1020)]), isNull);
      expect(blocksProblem(const []), isNull);
    });

    test('refuses short, long, reversed, too close and too many', () {
      expect(blocksProblem(const [HoursBlock(480, 500)]), contains('30'));
      expect(blocksProblem(const [HoursBlock(0, 800)]), contains('12'));
      expect(blocksProblem(const [HoursBlock(600, 540)]), isNotNull);
      expect(
        blocksProblem(const [HoursBlock(450, 720), HoursBlock(740, 1000)]),
        contains('30 minutes'),
      );
      expect(
        blocksProblem(const [HoursBlock(750, 1020), HoursBlock(450, 720)]),
        isNotNull,
      );
      expect(
        blocksProblem(const [
          HoursBlock(400, 500),
          HoursBlock(600, 700),
          HoursBlock(800, 900),
        ]),
        isNotNull,
      );
    });
  });

  group('resolveHours', () {
    final office = OfficeHours(
      officeId: 'o1',
      days: {
        for (var d = 1; d <= 5; d++) d: const [HoursBlock(480, 1020)],
        6: const [],
        7: const [],
      },
    );
    final own = OfficeHours(
      officeId: 'o1',
      assistantId: 'sa1',
      days: {
        1: const [HoursBlock(780, 1080)],
      },
    );

    test('own day first, then the office, then the default', () {
      final monday = resolveHours(own: own, office: office, weekday: 1);
      expect(monday.source, 'own');
      expect(monday.blocks, const [HoursBlock(780, 1080)]);
      final tuesday = resolveHours(own: own, office: office, weekday: 2);
      expect(tuesday.source, 'office');
      expect(tuesday.blocks, const [HoursBlock(480, 1020)]);
      expect(resolveHours(office: office, weekday: 6).blocks, isEmpty);
      final none = resolveHours(weekday: 3);
      expect(none.source, 'default');
      expect(none.blocks, defaultHoursBlocks);
    });

    test('ids: the office alone, or office__uid', () {
      expect(office.id, 'o1');
      expect(own.id, 'o1__sa1');
      expect(own.isOwn, isTrue);
    });
  });

  group('OfficeHours.fromJson', () {
    test('reads flat lists and leaves out a day that breaks the rules', () {
      final hours = OfficeHours.fromJson({
        'officeId': 'o1',
        'assistantId': '',
        'days': {
          '1': [480, 720, 780, 1020],
          '2': <int>[],
          '3': [480, 490],
          '9': [480, 720],
          '4': [480, 'x'],
          '5': 'off',
        },
      });
      expect(hours.blocksOn(1), const [
        HoursBlock(480, 720),
        HoursBlock(780, 1020),
      ]);
      expect(hours.blocksOn(2), isEmpty);
      expect(hours.blocksOn(3), isNull);
      expect(hours.blocksOn(4), isNull);
      // Not a list: follows the office, as the server reads it.
      expect(hours.blocksOn(5), isNull);
      expect(hours.daysJson()['1'], [480, 720, 780, 1020]);
    });
  });

  group('clock-in and pay', () {
    test('a clock-in belongs to the block that has opened', () {
      expect(blockForClockIn(defaultHoursBlocks, 434), isNull);
      expect(blockForClockIn(defaultHoursBlocks, 435), morning);
      expect(blockForClockIn(defaultHoursBlocks, 719), morning);
      // 12:15: the afternoon's early clock-in, the morning has ended.
      expect(blockForClockIn(defaultHoursBlocks, 735), afternoon);
      expect(blockForClockIn(defaultHoursBlocks, 1020), isNull);
    });

    test('pay runs only inside the block', () {
      expect(paidMinutesIn(morning, 440, 735), 270);
      expect(paidMinutesIn(morning, 500, 600), 100);
      expect(paidMinutesIn(morning, 730, 740), 0);
    });

    test('legacy records follow the old half-day split', () {
      expect(legacyBlockFor(720), morning);
      expect(legacyBlockFor(721), afternoon);
    });
  });

  group('QR keys', () {
    final day = DateTime(2026, 9, 28);

    test('a block key round-trips', () {
      final key = qrSessionKey(day, const HoursBlock(480, 1020));
      expect(key, '20260928-0800-1700');
      final parsed = parseQrSessionKey(key)!;
      expect(parsed.day, '20260928');
      expect(parsed.block, const HoursBlock(480, 1020));
    });

    test('old AM/PM keys mean the default blocks', () {
      expect(parseQrSessionKey('20260928-AM')!.block, morning);
      expect(parseQrSessionKey('20260928-PM')!.block, afternoon);
      expect(parseQrSessionKey('20260928'), isNull);
      expect(parseQrSessionKey('20260928-1200-0800'), isNull);
      // Minutes past 59 aren't a time.
      expect(parseQrSessionKey('20260928-0760-1200'), isNull);
      expect(parseQrSessionKey('20260928-0730-1199'), isNull);
    });
  });

  group('Philippine time', () {
    test('a Philippine minute as UTC', () {
      expect(
        philippineMomentUtc(DateTime(2026, 9, 28), 450),
        DateTime.utc(2026, 9, 27, 23, 30),
      );
    });
  });

  group('weekSummary', () {
    test('runs days with the same hours together', () {
      final lines = weekSummary(
        (d) => d <= 5 ? defaultHoursBlocks : const <HoursBlock>[],
      );
      expect(lines, [
        'Mon–Fri: 7:30 AM–12:00 PM, 12:30 PM–5:00 PM',
        'Sat–Sun: Day off',
      ]);
    });

    test('own hours: unset days follow the office', () {
      final lines = weekSummary(
        (d) => d == 3 ? const [HoursBlock(480, 600)] : null,
      );
      expect(lines, [
        'Mon–Tue: Same as office',
        'Wed: 8:00 AM–10:00 AM',
        'Thu–Sun: Same as office',
      ]);
    });
  });

  group('AttendanceRecord', () {
    test('keeps its block and says how late', () {
      final record = AttendanceRecord.fromJson({
        'id': 'r1',
        'studentId': 'sa1',
        'studentName': 'Ana',
        'date': 'Sep 28, 2026',
        'timeIn': '8:12 AM',
        'blockStart': 480,
        'blockEnd': 1020,
        'lateMinutes': 12,
      });
      expect(record.block, const HoursBlock(480, 1020));
      expect(record.isLate, isTrue);
      expect(record.lateLabel, '12 minutes late');
    });

    test('a record from before office hours gets the default block', () {
      final record = AttendanceRecord.fromJson({
        'id': 'r2',
        'studentId': 'sa1',
        'studentName': 'Ana',
        'date': 'Sep 28, 2026',
        'timeIn': '1:05 PM',
      });
      expect(record.block, afternoon);
      expect(record.isLate, isFalse);
      expect(record.lateLabel, isNull);
    });
  });
  group('classClashes', () {
    RecurringScheduleRule subject(
      int weekday,
      int h1,
      int m1,
      int h2,
      int m2,
    ) => RecurringScheduleRule(
      id: 'math_$weekday',
      ownerName: 'Ana Reyes',
      label: 'Math',
      weekday: weekday,
      startTime: TimeOfDay(hour: h1, minute: m1),
      endTime: TimeOfDay(hour: h2, minute: m2),
      color: Colors.red,
      icon: Icons.school_outlined,
      isSubject: true,
    );

    test('warns of a class during the hours, not one outside them', () {
      final clashes = classClashes(
        {1: defaultHoursBlocks, 2: defaultHoursBlocks, 3: const []},
        [
          (
            name: 'Ana',
            subjects: [
              subject(1, 9, 0, 10, 30),
              subject(2, 12, 0, 12, 30),
              subject(3, 9, 0, 10, 0),
            ],
          ),
        ],
      );
      expect(clashes, hasLength(1));
      expect(clashes.single.message, contains('Ana has a class Mon'));
    });
  });
  group('DTR pairs', () {
    AttendanceRecord rec(
      String timeIn,
      String? timeOut, [
      int? start,
      int? end,
    ]) => AttendanceRecord(
      id: timeIn,
      studentName: 'Ana',
      date: 'Sep 28, 2026',
      timeIn: timeIn,
      timeOut: timeOut,
      blockStart: start,
      blockEnd: end,
    );

    test('the default hours fill MORNING and AFTERNOON', () {
      final pairs = dtrPairsOf([
        rec('7:35 AM', '12:00 PM', 450, 720),
        rec('12:30 PM', '5:00 PM', 750, 1020),
      ]);
      expect(pairs.amIn, '7:35 AM');
      expect(pairs.amOut, '12:00 PM');
      expect(pairs.pmIn, '12:30 PM');
      expect(pairs.pmOut, '5:00 PM');
    });

    test('two afternoon stretches use both pairs', () {
      final pairs = dtrPairsOf([
        rec('1:00 PM', '3:00 PM', 780, 900),
        rec('4:00 PM', '6:00 PM', 960, 1080),
      ]);
      expect(pairs.pmIn, '1:00 PM');
      expect(pairs.pmOut, '3:00 PM');
      expect(pairs.amIn, '4:00 PM');
      expect(pairs.amOut, '6:00 PM');
    });

    test('records of one stretch share its pair', () {
      final pairs = dtrPairsOf([
        rec('8:00 AM', '9:00 AM', 480, 1020),
        rec('1:00 PM', '5:00 PM', 480, 1020),
      ]);
      expect(pairs.amIn, '8:00 AM');
      expect(pairs.amOut, '5:00 PM');
      expect(pairs.pmIn, isNull);
    });

    test('records of one stretch keep the first in and the last out, '
        'whatever order they come in', () {
      // Attendance arrives newest first.
      final pairs = dtrPairsOf([
        rec('1:40 PM', '3:00 PM'),
        rec('1:05 PM', '1:20 PM'),
      ]);
      expect(pairs.pmIn, '1:05 PM');
      expect(pairs.pmOut, '3:00 PM');
      expect(pairs.amIn, isNull);
    });

    test('an open record keeps the latest time-out shown', () {
      final pairs = dtrPairsOf([
        rec('1:05 PM', '1:20 PM'),
        rec('1:40 PM', null),
      ]);
      expect(pairs.pmIn, '1:05 PM');
      expect(pairs.pmOut, '1:20 PM');
    });

    test('old records without a block go by their time-in', () {
      final pairs = dtrPairsOf([rec('1:05 PM', '4:00 PM')]);
      expect(pairs.pmIn, '1:05 PM');
      expect(pairs.amIn, isNull);
    });
  });
}
