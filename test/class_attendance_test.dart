// No attendance during a class on the approved class schedule: the app's
// side of the clock-attendance function's "class rules" (classes.test.ts).
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/models/recurring_schedule.dart';
import 'package:projectsais/screens/attendance/attendance_screen.dart';
import 'package:projectsais/services/firestore_service.dart';
import 'package:provider/provider.dart';

class _Store extends FirestoreService {
  final schedules = <String, OwnerSchedule>{};
  bool failSchedules = false;
  final savedAttendance = <String, Map<String, dynamic>>{};
  final attendanceUpdates = <String, Map<String, dynamic>>{};
  final scheduleReads = <String>[];

  @override
  Future<OwnerSchedule> getOwnerSchedule(String ownerId) async {
    scheduleReads.add(ownerId);
    if (failSchedules) throw Exception('unavailable');
    return schedules[ownerId] ?? const OwnerSchedule();
  }

  @override
  Future<DocumentReference> addAttendance(
    Map<String, dynamic> data, {
    String? id,
  }) async {
    savedAttendance[id!] = data;
    return _FakeRef();
  }

  @override
  Future<void> updateAttendance(String id, Map<String, dynamic> data) async =>
      attendanceUpdates[id] = data;

  @override
  Future<void> addNotification(Map<String, dynamic> payload) async {}
}

// ignore: subtype_of_sealed_class
class _FakeRef implements DocumentReference<Map<String, dynamic>> {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

RecurringScheduleRule _class(
  String label,
  int weekday,
  TimeOfDay start,
  TimeOfDay end, {
  String mode = 'Face-to-Face',
}) => RecurringScheduleRule(
  id: '${label}_$weekday',
  ownerName: 'Ana Reyes',
  label: label,
  weekday: weekday,
  startTime: start,
  endTime: end,
  color: Colors.red,
  icon: Icons.school_outlined,
  mode: mode,
  isSubject: true,
);

ClassScheduleVersion _version(
  List<RecurringScheduleRule> subjects, {
  String effectiveFrom = '2026-11-19',
  String? academicYear = '2026-2027',
}) => ClassScheduleVersion(
  id: 'v_$effectiveFrom',
  academicYear: academicYear,
  effectiveFrom: effectiveFrom,
  fileName: 'schedule.png',
  filePath: 'schedules/ana/schedule.png',
  subjects: subjects,
  approvedAt: '2026-11-19T00:00:00Z',
  approvedBy: 'Helen Head',
  source: 'head',
);

const _t730 = TimeOfDay(hour: 7, minute: 30);
const _t900 = TimeOfDay(hour: 9, minute: 0);
const _t1300 = TimeOfDay(hour: 13, minute: 0);
const _t1430 = TimeOfDay(hour: 14, minute: 30);

// Friday, Nov 27, 2026.
final _friday = DateTime(2026, 11, 27);
// Nov 27, 2026, 2:00 PM in the Philippines.
final _now = DateTime.utc(2026, 11, 27, 6, 0);

final _sid = User(
  id: 'sid',
  name: 'Sid Supervisor',
  email: 'sid@example.com',
  role: 'Supervisor',
);
final _ana = User(
  id: 'ana',
  name: 'Ana Reyes',
  email: 'ana@example.com',
  role: 'Student Assistant',
);

const _library = Office(
  id: 'lib',
  name: 'Library',
  code: 'LIB',
  headIds: ['sid'],
  headNames: ['Sid Supervisor'],
  assistantIds: ['ana'],
  assistantNames: ['Ana Reyes'],
);

final _it401 = _class('IT 401', DateTime.friday, _t730, _t900);
final _it402 = _class(
  'IT 402',
  DateTime.friday,
  _t1300,
  _t1430,
  mode: 'Online',
);

void main() {
  group('the class rules', () {
    final classes = classesOn([
      _version([_it402, _it401]),
    ], _friday);

    test('are the day\'s classes of the version in effect, earliest first', () {
      expect(classes.map((c) => c.label), ['IT 401', 'IT 402']);
      expect(
        classesOn([
          _version([_it401]),
        ], DateTime(2026, 11, 26)),
        isEmpty,
      );
      // Before the version took effect.
      expect(
        classesOn([
          _version([_it401]),
        ], DateTime(2026, 11, 13)),
        isEmpty,
      );
    });

    test('follow the academic year (a version with none counts for any)', () {
      expect(
        classesOn(
          [
            _version([_it401]),
          ],
          _friday,
          academicYear: '2027-2028',
        ),
        isEmpty,
      );
      expect(
        classesOn(
          [
            _version([_it401], academicYear: null),
          ],
          _friday,
          academicYear: '2027-2028',
        ),
        hasLength(1),
      );
    });

    test('take the newest version, and the later of two on one day', () {
      final it403 = _class(
        'IT 403',
        DateTime.friday,
        const TimeOfDay(hour: 10, minute: 0),
        const TimeOfDay(hour: 11, minute: 0),
      );
      expect(
        classesOn([
          _version([_it401]),
          _version([it403], effectiveFrom: '2026-11-26'),
        ], _friday).single.label,
        'IT 403',
      );
      expect(
        classesOn([
          _version([_it401]),
          _version([it403]),
        ], _friday).single.label,
        'IT 403',
      );
    });

    test('block from the start of a class until it ends, online too', () {
      expect(classAt(classes, 7 * 60 + 30)?.label, 'IT 401');
      expect(classAt(classes, 8 * 60 + 59)?.label, 'IT 401');
      expect(classAt(classes, 9 * 60), isNull);
      expect(classAt(classes, 13 * 60 + 15)?.label, 'IT 402');
    });

    test('stop the hours at the first class a session runs into', () {
      final cut = classCut(classes, 9 * 60, 15 * 60)!;
      expect(cut.meeting.label, 'IT 402');
      expect(cut.at, 13 * 60);
      // A time-in inside a class earns nothing.
      expect(classCut(classes, 8 * 60, 10 * 60)!.at, 8 * 60);
      expect(classCut(classes, 9 * 60, 12 * 60), isNull);
      expect(classLabel(_it401), 'IT 401, 7:30 AM–9:00 AM');
    });
  });

  group('Record attendance', () {
    late _Store store;
    late AppState state;

    setUp(() {
      store = _Store();
      state = AppState(firestoreService: store)
        ..currentUser = _sid
        ..users = [_sid, _ana]
        ..offices = [_library];
    });

    Future<String?> record(String timeIn, String timeOut) =>
        state.recordManualAttendance(
          assistant: _ana,
          day: _friday,
          timeIn: timeIn,
          timeOut: timeOut,
          now: _now,
        );

    test('refuses times that overlap a class', () async {
      store.schedules['ana'] = OwnerSchedule(
        versions: [
          _version([_it401, _it402]),
        ],
      );
      expect(
        await record('8:00 AM', '11:00 AM'),
        'Ana Reyes has a class that day (IT 401, 7:30 AM–9:00 AM). Record '
        'the time outside class.',
      );
      expect(await record('12:30 PM', '1:30 PM'), contains('IT 402'));
      expect(store.savedAttendance, isEmpty);
      expect(store.scheduleReads, everyElement('ana'));
    });

    test('takes times outside class', () async {
      store.schedules['ana'] = OwnerSchedule(
        versions: [
          _version([_it401, _it402]),
        ],
      );
      expect(await record('9:00 AM', '11:00 AM'), isNull);
      expect(store.savedAttendance, hasLength(1));
    });

    test(
      'checks nothing without a schedule, or when it can\'t be read',
      () async {
        expect(await record('8:00 AM', '9:00 AM'), isNull);
        store.failSchedules = true;
        expect(await record('10:00 AM', '11:00 AM'), isNull);
        expect(store.savedAttendance, hasLength(2));
      },
    );
  });

  group('Record time-out', () {
    late _Store store;
    late AppState state;

    setUp(() {
      store = _Store()
        ..schedules['ana'] = OwnerSchedule(
          versions: [
            _version([_it401, _it402]),
          ],
        );
      state = AppState(firestoreService: store)
        ..currentUser = _sid
        ..users = [_sid, _ana]
        ..offices = [_library]
        ..enforceAssistantHourCap = false;
    });

    AttendanceRecord open(String timeIn, {String? studentId = 'ana'}) =>
        AttendanceRecord(
          id: 'r1',
          studentName: 'Ana Reyes',
          studentId: studentId,
          date: 'Nov 27, 2026',
          timeIn: timeIn,
        );

    test('counts hours only until the class started', () async {
      state.attendance = [open('12:30 PM')];
      expect(await state.setManualTimeOut('r1', '2:00 PM'), isTrue);
      final saved = store.attendanceUpdates['r1']!;
      expect(saved['totalHours'], 0.5);
      expect(saved['hoursBeforeClassCut'], 1.5);
      expect(
        saved['editNote'],
        contains('hours counted until class at 1:00 PM'),
      );
      expect(state.attendance.single.totalHours, 0.5);
    });

    test('a time-in inside a class earns nothing', () async {
      state.attendance = [open('1:15 PM')];
      expect(await state.setManualTimeOut('r1', '3:00 PM'), isTrue);
      expect(store.attendanceUpdates['r1']!['totalHours'], 0.0);
      expect(store.attendanceUpdates['r1']!['hoursBeforeClassCut'], 1.75);
      expect(
        store.attendanceUpdates['r1']!['editNote'],
        contains('the time-in was during class (IT 402)'),
      );
    });

    test('a session clear of classes counts in full', () async {
      state.attendance = [open('9:00 AM')];
      expect(await state.setManualTimeOut('r1', '11:00 AM'), isTrue);
      final saved = store.attendanceUpdates['r1']!;
      expect(saved['totalHours'], 2.0);
      expect(saved.containsKey('hoursBeforeClassCut'), isFalse);
    });

    test('a class during the early clock-in cuts nothing', () async {
      // Hours from 9:00 AM; clocked in at 8:50, while IT 401 (7:30–9:00)
      // was still on. Pay starts at 9:00, after the class: as the server
      // decides it, the class doesn't cut the stretch.
      state.attendance = [
        AttendanceRecord(
          id: 'r1',
          studentName: 'Ana Reyes',
          studentId: 'ana',
          date: 'Nov 27, 2026',
          timeIn: '8:50 AM',
          blockStart: 540,
          blockEnd: 720,
        ),
      ];
      expect(await state.setManualTimeOut('r1', '11:00 AM'), isTrue);
      final saved = store.attendanceUpdates['r1']!;
      expect(saved['totalHours'], 2.0);
      expect(saved.containsKey('hoursBeforeClassCut'), isFalse);
      expect(saved['hoursBeforeBlockClip'], closeTo(2 + 10 / 60, 0.01));
    });

    test('a record saved by name finds its student', () async {
      state.attendance = [open('12:30 PM', studentId: null)];
      expect(await state.setManualTimeOut('r1', '2:00 PM'), isTrue);
      expect(store.attendanceUpdates['r1']!['totalHours'], 0.5);
    });

    test('an unreadable schedule cuts nothing', () async {
      store.failSchedules = true;
      state.attendance = [open('12:30 PM')];
      expect(await state.setManualTimeOut('r1', '2:00 PM'), isTrue);
      expect(store.attendanceUpdates['r1']!['totalHours'], 1.5);
    });
  });

  group('the Student Assistant\'s note', () {
    // A class all day, every day: whatever the clock says, one is on.
    final allDay = [
      for (var d = DateTime.monday; d <= DateTime.sunday; d++)
        _class(
          'IT 401',
          d,
          const TimeOfDay(hour: 0, minute: 0),
          const TimeOfDay(hour: 23, minute: 59),
        ),
    ];

    Future<void> pump(WidgetTester tester, AppState state) => tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: const MaterialApp(home: Scaffold(body: ClassesTodayNote())),
      ),
    );

    testWidgets('says a class is on and when clock-in opens', (tester) async {
      final state = AppState(firestoreService: _Store())
        ..currentUser = _ana
        ..myClassVersions = [
          _version(allDay, effectiveFrom: '2026-01-01', academicYear: null),
        ];
      await pump(tester, state);
      // The class ends at 11:59 PM: in that last minute it's over.
      final now = state.philippineClock();
      if (now.hour == 23 && now.minute == 59) {
        expect(find.text('No clock-in during class'), findsOneWidget);
        return;
      }
      expect(find.text('Class now: IT 401'), findsOneWidget);
      expect(
        find.text('You can clock in when it ends at 11:59 PM.'),
        findsOneWidget,
      );
    });

    testWidgets('is hidden without classes today', (tester) async {
      final state = AppState(firestoreService: _Store())..currentUser = _ana;
      await pump(tester, state);
      expect(find.textContaining('class'), findsNothing);
    });
  });
}
