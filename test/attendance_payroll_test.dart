import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/services/firestore_service.dart';

import 'support/account_writes.dart';

/// Stands in for Firestore: records what the app saves, and can be told to
/// refuse a save the way the rules or a dropped connection would.
class _FakeFirestore extends FirestoreService with AccountWrites {
  final added = <Map<String, dynamic>>[];
  final attendanceUpdates = <String, Map<String, dynamic>>{};
  final deletedStudents = <String>[];
  bool failWrites = false;

  /// What attendanceQr/{officeId} holds, by office id.
  final qrDocs = <String, Map<String, dynamic>>{};
  bool failQr = false;

  /// When set, a QR claim waits for it before answering.
  Completer<void>? holdQr;

  final _lists = <String, StreamController<List<Map<String, dynamic>>>>{};

  StreamController<List<Map<String, dynamic>>> list(String key) =>
      _lists.putIfAbsent(key, StreamController.broadcast);

  @override
  Stream<List<Map<String, dynamic>>> collectionStream(
    String collection, {
    bool newestFirst = false,
  }) => list(collection).stream;

  @override
  Stream<List<Map<String, dynamic>>> whereStream(
    String collection,
    String field,
    Object value, {
    bool newestFirst = false,
  }) => list('$collection.$field=$value').stream;

  @override
  Stream<List<Map<String, dynamic>>> whereInStream(
    String collection,
    String field,
    List<Object> values,
  ) => list('$collection.$field in $values').stream;

  @override
  Stream<Map<String, dynamic>?> docStream(String collection, String id) =>
      const Stream.empty();

  @override
  Future<List<String>> getStudentIdsForUser(String uid) async => [];

  @override
  Future<void> addNotification(Map<String, dynamic> payload) async =>
      added.add(payload);

  @override
  Future<void> setTask(Task t) async {
    if (failWrites) throw Exception('permission-denied');
  }

  @override
  Future<void> updateAttendance(String id, Map<String, dynamic> data) async {
    if (failWrites) throw Exception('permission-denied');
    attendanceUpdates[id] = data;
  }

  @override
  Future<void> setUserProfile(User user) async => profiles[user.id] = user;

  /// payrollRecords, by document id.
  final payroll = <String, Map<String, dynamic>>{};

  @override
  Future<bool> createPayrollRecord(PayrollRecord record) async {
    if (payroll.containsKey(record.id)) return false;
    payroll[record.id] = record.toJson();
    return true;
  }

  @override
  Future<void> updatePayrollRecord(
    String id,
    Map<String, dynamic> data,
  ) async => payroll[id] = {...?payroll[id], ...data};

  @override
  Future<bool> releasePayrollRecord(String id, Map<String, dynamic> data) async {
    final current = payroll[id];
    if (current == null || current['status'] != 'Approved') return false;
    payroll[id] = {...current, ...data};
    return true;
  }

  @override
  Future<void> deleteStudent(String id) async => deletedStudents.add(id);

  @override
  Future<Map<String, dynamic>> claimSessionQrToken(
    String officeId,
    String officeName,
    String candidate,
    String sessionKey, {
    required String? Function(Map<String, dynamic> doc) sessionOf,
    bool Function(Map<String, dynamic> doc)? keep,
  }) async {
    await holdQr?.future;
    if (failQr) throw Exception('unavailable');
    final saved = qrDocs[officeId];
    if (saved != null &&
        (sessionOf(saved) == sessionKey || (keep?.call(saved) ?? false))) {
      return saved;
    }
    return qrDocs[officeId] = {
      'token': candidate,
      'sessionKey': sessionKey,
      'officeName': officeName,
    };
  }
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

AttendanceRecord _record(
  String id, {
  String? studentId,
  required String studentName,
  String date = 'Sep 10, 2026',
  String timeIn = '8:00 AM',
  String? timeOut = '12:00 PM',
  double? totalHours = 4,
  bool isInvalid = false,
}) => AttendanceRecord(
  id: id,
  studentId: studentId,
  studentName: studentName,
  date: date,
  timeIn: timeIn,
  timeOut: timeOut,
  totalHours: totalHours,
  isInvalid: isInvalid,
);

User _assistant(String id, String name) => User(
  id: id,
  name: name,
  email: '$id@example.com',
  role: 'Student Assistant',
);

/// The Head has checked every requirement [studentId] has for the
/// "September 2026" period these tests pay.
PayrollCheck _allChecked(String studentId) {
  const mark = PayrollCheckMark(
    status: PayrollCheckMark.checked,
    by: 'Hana Head',
    at: '2026-10-01T09:00:00.000',
  );
  return PayrollCheck(
    studentId: studentId,
    items: {
      PayrollRequirement.requirementsKey: mark,
      PayrollRequirement.endorsementKey: mark,
      PayrollRequirement.contractKey('September 2026'): mark,
      PayrollRequirement.dtrKey(2026, 9): mark,
    },
  );
}

void main() {
  late _FakeFirestore fake;
  late AppState state;

  setUp(() {
    fake = _FakeFirestore();
    state = AppState(firestoreService: fake);
  });

  group('payroll', () {
    Map<String, double> hoursPaid() => {
      for (final p in state.buildPayrollPreview(
        start: DateTime(2026, 9, 1),
        endInclusive: DateTime(2026, 9, 30),
        periodLabel: 'September 2026',
      ))
        p.studentId: p.hoursWorked,
    };

    test('never pays a record flagged as a missed time-out', () {
      state
        ..users = [_assistant('sa1', 'Ana Reyes')]
        ..attendance = [
          _record('r1', studentId: 'sa1', studentName: 'Ana Reyes'),
          // Closed at 5 PM after a missed morning time-out: 9 hours on
          // paper, none of them verified.
          _record(
            'r2',
            studentId: 'sa1',
            studentName: 'Ana Reyes',
            date: 'Sep 11, 2026',
            timeIn: '8:00 AM',
            timeOut: '5:00 PM',
            totalHours: 9,
            isInvalid: true,
          ),
        ];

      expect(hoursPaid()['sa1'], 4);
    });

    test("doesn't pay one student for a namesake's hours", () {
      state
        ..users = [
          _assistant('sa1', 'Juan Dela Cruz'),
          _assistant('sa2', 'Juan Dela Cruz'),
        ]
        ..attendance = [
          _record('r1', studentId: 'sa1', studentName: 'Juan Dela Cruz'),
          _record(
            'r2',
            studentId: 'sa2',
            studentName: 'Juan Dela Cruz',
            totalHours: 3,
          ),
        ];

      expect(hoursPaid(), {'sa1': 4, 'sa2': 3});
    });

    test("the Head's checks only count for their own student", () {
      state
        ..users = [
          _assistant('sa1', 'Juan Dela Cruz'),
          _assistant('sa2', 'Juan Dela Cruz'),
        ]
        ..attendance = [
          _record('r1', studentId: 'sa1', studentName: 'Juan Dela Cruz'),
          _record('r2', studentId: 'sa2', studentName: 'Juan Dela Cruz'),
        ]
        ..payrollChecks = [_allChecked('sa1')];

      final preview = state.buildPayrollPreview(
        start: DateTime(2026, 9, 1),
        endInclusive: DateTime(2026, 9, 30),
        periodLabel: 'September 2026',
      );

      expect(
        {for (final p in preview) p.studentId: p.reportVerified},
        {'sa1': true, 'sa2': false},
      );
    });

    test('still counts older records saved with only a name', () {
      state
        ..users = [_assistant('sa3', 'Maria Legacy')]
        ..attendance = [
          _record('r1', studentName: 'maria legacy ', totalHours: 2),
        ];

      expect(hoursPaid()['sa3'], 2);
    });

    test('lists an assistant with no office as unassigned', () {
      const department = 'College of Information and Computing Sciences';
      state
        ..users = [
          User(
            id: 'sa1',
            name: 'Ana Reyes',
            email: 'sa1@example.com',
            role: 'Student Assistant',
            department: department,
          ),
          User(
            id: 'sa2',
            name: 'Ben Cruz',
            email: 'sa2@example.com',
            role: 'Student Assistant',
            department: department,
          ),
        ]
        ..offices = [
          const Office(
            id: 'o1',
            name: 'CICS Office',
            code: 'CICS',
            assistantIds: ['sa2'],
            assistantNames: ['Ben Cruz'],
          ),
        ];

      final preview = state.buildPayrollPreview(
        start: DateTime(2026, 9, 1),
        endInclusive: DateTime(2026, 9, 30),
        periodLabel: 'September 2026',
      );

      // Not under an "office" named after the department.
      expect(
        {for (final p in preview) p.studentId: p.office},
        {'sa1': '', 'sa2': 'CICS Office'},
      );
    });

    test('pays someone no longer an assistant for hours they worked', () {
      state
        ..users = [
          // Not rehired before payroll ran: back to Student.
          User(
            id: 'sa1',
            name: 'Ana Reyes',
            email: 'sa1@example.com',
            role: 'Student',
          ),
          User(
            id: 'st2',
            name: 'Ben Cruz',
            email: 'st2@example.com',
            role: 'Student',
          ),
        ]
        ..attendance = [
          _record('r1', studentId: 'sa1', studentName: 'Ana Reyes'),
        ];

      // A student who never worked isn't listed.
      expect(hoursPaid(), {'sa1': 4});
    });

    test('pays hours archived with their year, not ones archived by hand', () {
      AttendanceRecord archived(String id, {String? withYear}) =>
          AttendanceRecord(
            id: id,
            studentId: 'sa1',
            studentName: 'Ana Reyes',
            date: 'Sep 10, 2026',
            timeIn: '8:00 AM',
            timeOut: '12:00 PM',
            totalHours: 4,
            isArchived: true,
            archivedAcademicYear: withYear,
          );
      state
        ..users = [_assistant('sa1', 'Ana Reyes')]
        ..attendance = [archived('r1', withYear: '2026-2027'), archived('r2')];

      expect(hoursPaid()['sa1'], 4);
    });

    group('approving and releasing', () {
      PayrollRecord approved(
        String studentId, {
        String start = '2026-09-01',
        String end = '2026-09-30',
      }) => PayrollRecord(
        id: PayrollRecord.idFor(studentId, start, end),
        studentId: studentId,
        studentName: studentId,
        office: '',
        periodStart: start,
        periodEnd: end,
        periodLabel: 'September 2026',
        dtrVerified: true,
        reportVerified: true,
        status: 'Approved',
      );

      setUp(() {
        state
          ..users = [_assistant('sa1', 'Ana Reyes')]
          ..attendance = [
            _record('r1', studentId: 'sa1', studentName: 'Ana Reyes'),
            _record(
              'r2',
              studentId: 'sa1',
              studentName: 'Ana Reyes',
              date: 'Sep 20, 2026',
            ),
          ]
          ..payrollChecks = [_allChecked('sa1')];
      });

      List<PayrollRecord> preview({DateTime? start, DateTime? end}) =>
          state.buildPayrollPreview(
            start: start ?? DateTime(2026, 9, 1),
            endInclusive: end ?? DateTime(2026, 9, 30),
            periodLabel: 'September 2026',
          );

      test('days already paid under another period are held back', () {
        state.payrollRecords = [approved('sa1', end: '2026-09-15')];

        final row = preview().single;

        expect(row.status, 'Incomplete');
        expect(row.overlappingPayroll?.periodEnd, '2026-09-15');
        // A period that doesn't share days is fine.
        expect(
          preview(
            start: DateTime(2026, 9, 16),
            end: DateTime(2026, 9, 30),
          ).single.status,
          'Ready',
        );
      });

      test('approving a period twice saves it once', () async {
        final rows = preview();

        expect((await state.approvePayroll(rows)).$1, 1);
        // As if another session approved it first, before this one's
        // records caught up.
        state.payrollRecords = [];
        expect((await state.approvePayroll(rows)).$1, 0);
        expect(fake.payroll.keys, [
          PayrollRecord.idFor('sa1', '2026-09-01', '2026-09-30'),
        ]);
      });

      test('release pays only the records it is given', () async {
        final one = approved('sa1');
        final other = approved('sa2');
        state.payrollRecords = [one, other];
        // Both are saved as Approved; only the one given is released.
        fake.payroll[one.id] = one.toJson();
        fake.payroll[other.id] = other.toJson();

        final (count, _) = await state.releasePayroll([one]);

        expect(count, 1);
        expect(fake.payroll[other.id]?['status'], 'Approved');
        expect(fake.payroll[one.id]?['status'], 'Released');
        expect(
          state.payrollRecords.firstWhere((p) => p.id == other.id).status,
          'Approved',
        );
        expect(fake.added.map((n) => n['userId']), ['sa1']);
      });

      // TC-067: each student assistant is told the hours and the amount.
      test('the release notice carries the hours and the amount', () async {
        final one = PayrollRecord(
          id: PayrollRecord.idFor('sa1', '2026-09-01', '2026-09-30'),
          studentId: 'sa1',
          studentName: 'Ana Reyes',
          office: '',
          periodStart: '2026-09-01',
          periodEnd: '2026-09-30',
          periodLabel: 'September 2026',
          monthlyBreakdown: const [
            PayrollMonthBreakdown(
              month: 9,
              year: 2026,
              hoursWorked: 32,
              payableHours: 32,
            ),
          ],
          dtrVerified: true,
          reportVerified: true,
          status: 'Approved',
        );
        state.payrollRecords = [one];
        fake.payroll[one.id] = one.toJson();

        final (count, total) = await state.releasePayroll([one]);

        expect(count, 1);
        expect(total, 800);
        final notice = fake.added.single;
        expect(notice['userId'], 'sa1');
        expect(notice['title'], 'Payout Released');
        expect(
          notice['message'],
          'Your pay for September 2026 (32.0 hrs · ₱800.00) has been released.',
        );
      });

      test('a record already released is not paid or told a second time', () async {
        final one = approved('sa1');
        state.payrollRecords = [one];
        fake.payroll[one.id] = one.toJson();

        final first = await state.releasePayroll([one]);
        // Another Admin's screen still lists it as Approved.
        final second = await state.releasePayroll([one]);

        expect(first.$1, 1);
        expect(second.$1, 0);
        expect(fake.added.where((n) => n['title'] == 'Payout Released'), hasLength(1));
      });
    });
  });

  group('verified DTR hours', () {
    final student = Student(
      id: 'roster1',
      name: 'Juan Dela Cruz',
      email: 'sa1@example.com',
      department: 'CICS',
      userId: 'sa1',
    );

    test('counts only the student\'s own verified records', () {
      state
        ..currentUser = User(
          id: 'h1',
          name: 'Helen Head',
          email: 'h@example.com',
          role: 'Head',
        )
        ..attendance = [
          _record('r1', studentId: 'sa1', studentName: 'Juan Dela Cruz'),
          _record(
            'r2',
            studentId: 'sa2',
            studentName: 'Juan Dela Cruz',
            totalHours: 3,
          ),
          _record(
            'r3',
            studentId: 'sa1',
            studentName: 'Juan Dela Cruz',
            totalHours: 5,
            isInvalid: true,
          ),
        ];

      expect(state.verifiedDtrHoursForStudent(student), 4);
    });
  });

  group('offices', () {
    const office = Office(
      id: 'o1',
      name: 'Library',
      code: 'LIB',
      assistantIds: ['sa2', ''],
      assistantNames: ['Juan Dela Cruz', 'Old Entry'],
    );

    test('membership goes by id, not a shared name', () {
      expect(office.hasAssistant('sa2', 'Juan Dela Cruz'), isTrue);
      expect(office.hasAssistant('sa1', 'Juan Dela Cruz'), isFalse);
      // A position saved without an id still matches by name.
      expect(office.hasAssistant('sa9', 'old entry'), isTrue);
    });

    test("removing a student leaves their namesake's place alone", () {
      final updated = office.withoutAssistant('sa1', 'Juan Dela Cruz');
      expect(updated.assistantIds, ['sa2', '']);

      final removed = office.withoutAssistant('sa2', 'Juan Dela Cruz');
      expect(removed.assistantIds, ['']);
      expect(removed.assistantNames, ['Old Entry']);
    });

    test("a student isn't placed in a namesake's office", () {
      state.offices = [office];
      expect(
        state.officesForUser(_assistant('sa1', 'Juan Dela Cruz')),
        isEmpty,
      );
      expect(state.officesForUser(_assistant('sa2', 'Juan Dela Cruz')), [
        office,
      ]);
    });
  });

  group('attendance QR', () {
    final morning = DateTime(2026, 9, 28, 9, 0);
    final supervisor = User(
      id: 'sup1',
      name: 'Sam Supervisor',
      email: 'sup1@example.com',
      role: 'Supervisor',
    );
    const library = Office(
      id: 'o1',
      name: 'Library',
      code: 'LIB',
      headIds: ['sup1'],
      headNames: ['Sam Supervisor'],
    );
    const clinic = Office(
      id: 'o2',
      name: 'Clinic',
      code: 'CLN',
      headIds: ['sup1'],
      headNames: ['Sam Supervisor'],
    );

    setUp(() {
      state
        ..currentUser = supervisor
        ..offices = [library, clinic];
    });

    test('reuses the code already saved for the session', () async {
      fake.qrDocs['o1'] = {
        'token': 'POSTED',
        'sessionKey': '20260928-0730-1200',
      };

      expect(await state.generateAttendanceQrToken(library, morning), 'POSTED');
      expect(state.attendanceQrFor('o1')?.token, 'POSTED');
    });

    test("an old morning code still counts as the morning's", () async {
      fake.qrDocs['o1'] = {'token': 'POSTED', 'sessionKey': '20260928-AM'};

      expect(await state.generateAttendanceQrToken(library, morning), 'POSTED');
      expect(state.attendanceQrFor('o1')?.token, 'POSTED');
    });

    test('saves a new code for a new session', () async {
      fake.qrDocs['o1'] = {'token': 'YESTERDAY', 'sessionKey': '20260927-PM'};

      final token = await state.generateAttendanceQrToken(library, morning);

      expect(token, startsWith('SAIS-ATT-20260928-0730-1200-'));
      expect(fake.qrDocs['o1']?['token'], token);
      expect(fake.qrDocs['o1']?['officeName'], 'Library');
    });

    test('each office gets its own code', () async {
      final first = await state.generateAttendanceQrToken(library, morning);
      final second = await state.generateAttendanceQrToken(clinic, morning);

      expect(first, isNot(second));
      expect(state.attendanceQrFor('o1')?.token, first);
      expect(state.attendanceQrFor('o2')?.token, second);
      // Asking again in the same session hands back the same codes.
      expect(await state.generateAttendanceQrToken(library, morning), first);
    });

    test("never shows a code it couldn't save", () async {
      fake.failQr = true;

      await expectLater(
        state.generateAttendanceQrToken(library, morning),
        throwsException,
      );
      expect(state.attendanceQrFor('o1'), isNull);
    });

    test('no code outside the hours', () async {
      expect(
        await state.generateAttendanceQrToken(
          library,
          DateTime(2026, 9, 28, 17, 30),
        ),
        isNull,
      );
      expect(fake.qrDocs, isEmpty);
    });

    test("the office's own hours decide which code is made", () async {
      state.officeHours = [
        OfficeHours(
          officeId: 'o1',
          days: {
            for (var d = 1; d <= 7; d++) d: const [HoursBlock(1080, 1260)],
          },
        ),
      ];
      expect(await state.generateAttendanceQrToken(library, morning), isNull);
      // 5:45 PM: clock-in opens 15 minutes before 6:00 PM.
      final token = await state.generateAttendanceQrToken(
        library,
        DateTime(2026, 9, 28, 17, 45),
      );
      expect(token, startsWith('SAIS-ATT-20260928-1800-2100-'));
      expect(state.qrBlocksToday(library, DateTime(2026, 9, 28, 21, 16)), isEmpty);
    });

    test('a code still in use is kept unless replacing is confirmed', () async {
      // 12:15 PM: the morning's code still takes clock-outs, the
      // afternoon's clock-in has opened.
      final noon = DateTime(2026, 9, 28, 12, 15);
      fake.qrDocs['o1'] = {
        'token': 'MORNING',
        'sessionKey': '20260928-0730-1200',
      };
      expect(state.qrBlocksToday(library, noon), defaultHoursBlocks);
      expect(
        await state.generateAttendanceQrToken(
          library,
          noon,
          defaultHoursBlocks[1],
        ),
        'MORNING',
      );
      final fresh = await state.generateAttendanceQrToken(
        library,
        noon,
        defaultHoursBlocks[1],
        true,
      );
      expect(fresh, startsWith('SAIS-ATT-20260928-1230-1700-'));
      expect(fake.qrDocs['o1']?['token'], fresh);
    });

    test('offers only active offices that list the supervisor by id', () {
      state.offices = [
        library,
        clinic.copyWith(isActive: false),
        const Office(
          id: 'o3',
          name: 'Registrar',
          code: 'REG',
          headIds: [''],
          headNames: ['Sam Supervisor'],
        ),
        const Office(
          id: 'o4',
          name: 'Cashier',
          code: 'CSH',
          headIds: ['someone-else'],
          headNames: ['Someone Else'],
        ),
      ];

      expect(state.qrOffices.map((office) => office.id), ['o1']);
      expect(state.headsOfficeByNameOnly, isTrue);

      state.offices = [library];
      expect(state.headsOfficeByNameOnly, isFalse);
    });

    test('signing out forgets the codes', () async {
      await state.generateAttendanceQrToken(library, morning);
      expect(state.attendanceQrFor('o1'), isNotNull);

      state.logout();

      expect(state.attendanceQrCodes, isEmpty);
    });

    test('a code that arrives after signing out is not kept', () async {
      fake.holdQr = Completer<void>();
      final pending = state.generateAttendanceQrToken(library, morning);

      state.logout();
      fake.holdQr!.complete();

      expect(await pending, isNull);
      expect(state.attendanceQrCodes, isEmpty);
    });

    test('only a Supervisor is offered offices to show a code for', () {
      state.currentUser = User(
        id: 'sup1',
        name: 'Sam Supervisor',
        email: 'sup1@example.com',
        role: 'Head',
      );

      expect(state.qrOffices, isEmpty);
    });
  });

  group('deleting an account', () {
    final admin = User(
      id: 'a1',
      name: 'Ana Admin',
      email: 'admin@example.com',
      role: 'Admin',
    );
    final doomed = _assistant('sa1', 'Juan Dela Cruz');

    test('keeps the profile, archived and marked deleted', () async {
      fake.profiles['sa1'] = doomed;
      state
        ..currentUser = admin
        ..users = [admin, doomed];

      expect(await state.deleteManagedUser('sa1'), isTrue);

      final saved = fake.profiles['sa1']!;
      expect(saved.status, 'Archived');
      expect(saved.isDeleted, isTrue);
      expect(state.users.map((u) => u.id), ['a1']);
    });

    test('stays hidden when the roster reloads', () async {
      state.currentUser = admin;
      await state.init();

      fake.list('users').add([
        admin.toJson(),
        doomed.copyWith(status: 'Archived', isDeleted: true).toJson(),
      ]);
      await _settle();

      expect(state.users.map((u) => u.id), ['a1']);
    });

    test('the deleted mark survives a save and reload', () {
      final json = doomed.copyWith(isDeleted: true).toJson();
      expect(json['deleted'], isTrue);
      expect(User.fromJson(json).isDeleted, isTrue);
      // Untouched profiles don't gain the field.
      expect(doomed.toJson().containsKey('deleted'), isFalse);
    });
  });

  group('saves that fail', () {
    test('a task status the server refuses is undone', () async {
      fake.failWrites = true;
      state
        ..currentUser = _assistant('sa1', 'Juan Dela Cruz')
        ..tasks = [
          Task(
            id: 't1',
            title: 'File the forms',
            description: '',
            status: 'Not Started',
            priority: 'Medium',
            dueDate: 'Oct 1, 2026',
            assignedTo: 'sa1',
            assignedBy: 'sup1',
          ),
        ];

      final saved = await state.updateTaskStatus('t1', 'Completed');

      expect(saved, isFalse);
      expect(state.tasks.single.status, 'Not Started');
      expect(fake.added, isEmpty);
    });

    test('a manual time-out the server refuses is undone', () async {
      fake.failWrites = true;
      state.attendance = [
        _record(
          'r1',
          studentId: 'sa1',
          studentName: 'Juan Dela Cruz',
          timeOut: null,
          totalHours: null,
          isInvalid: true,
        ),
      ];

      final saved = await state.setManualTimeOut('r1', '11:30 AM');

      expect(saved, isFalse);
      expect(state.attendance.single.timeOut, isNull);
      expect(state.attendance.single.isInvalid, isTrue);
    });

    test('a manual time-out that saves is kept', () async {
      state.attendance = [
        _record(
          'r1',
          studentId: 'sa1',
          studentName: 'Juan Dela Cruz',
          timeOut: null,
          totalHours: null,
          isInvalid: true,
        ),
      ];

      final saved = await state.setManualTimeOut('r1', '11:30 AM');

      expect(saved, isTrue);
      expect(state.attendance.single.totalHours, 3.5);
      expect(fake.attendanceUpdates['r1']?['isInvalid'], isFalse);
    });
  });

  group('the weekly hours cap on corrections', () {
    // Monday Sep 7 to Sunday Sep 13, 2026: 18 hours already credited by
    // Friday, so only 2 of the 20 are left for Saturday.
    List<AttendanceRecord> week() => [
      for (final day in [7, 8, 9, 10])
        _record(
          'w$day',
          studentId: 'sa1',
          studentName: 'Ana Reyes',
          date: 'Sep $day, 2026',
        ),
      _record(
        'w11',
        studentId: 'sa1',
        studentName: 'Ana Reyes',
        date: 'Sep 11, 2026',
        timeOut: '10:00 AM',
        totalHours: 2,
      ),
    ];

    AttendanceRecord saturdayOpen() => _record(
      'sat',
      studentId: 'sa1',
      studentName: 'Ana Reyes',
      date: 'Sep 12, 2026',
      timeOut: null,
      totalHours: null,
    );

    test('a manual time-out credits only what the week has room for', () async {
      state.attendance = [...week(), saturdayOpen()];

      expect(await state.setManualTimeOut('sat', '12:00 PM'), isTrue);

      final saved = state.attendance.firstWhere((r) => r.id == 'sat');
      expect(saved.totalHours, 2.0);
      expect(fake.attendanceUpdates['sat']?['totalHours'], 2.0);
      // The full figure is kept alongside, as clock-attendance does.
      expect(fake.attendanceUpdates['sat']?['hoursBeforeWeeklyCap'], 4.0);
    });

    test('a manual time-out is not trimmed when the cap is off', () async {
      state
        ..enforceAssistantHourCap = false
        ..attendance = [...week(), saturdayOpen()];

      await state.setManualTimeOut('sat', '12:00 PM');

      expect(state.attendance.firstWhere((r) => r.id == 'sat').totalHours, 4.0);
      expect(
        fake.attendanceUpdates['sat']!.containsKey('hoursBeforeWeeklyCap'),
        isFalse,
      );
    });

    test('a manual time-out within the cap keeps the full hours', () async {
      state.attendance = [week().first, saturdayOpen()];

      await state.setManualTimeOut('sat', '12:00 PM');

      expect(state.attendance.firstWhere((r) => r.id == 'sat').totalHours, 4.0);
    });
  });

  group('notification text', () {
    test('is cut to the length the rules allow', () {
      final long = 'x' * 600;

      final title = AppState.clipNotificationText(
        long,
        AppState.notificationTitleMax,
      );
      final message = AppState.clipNotificationText(
        long,
        AppState.notificationMessageMax,
      );

      expect(title.length, AppState.notificationTitleMax);
      expect(title.endsWith('…'), isTrue);
      expect(message.length, AppState.notificationMessageMax);
    });

    test('a long rejection reason is cut before it is saved', () async {
      state.announcements = [
        Announcement(
          id: '',
          title: 'Need two assistants',
          body: 'Library',
          postedBy: 'Sam Supervisor',
          postedByRole: 'Supervisor',
          postedAt: 'Oct 1, 2026',
          postedById: 'sup1',
          approvalStatus: 'Pending',
        ),
      ];

      await state.rejectAnnouncement('', reason: 'z' * 800);

      final saved = fake.added.single;
      expect(
        (saved['message'] as String).length,
        AppState.notificationMessageMax,
      );
      expect(saved['title'], 'Announcement Rejected');
      expect(
        state.notifications.single.message.length,
        AppState.notificationMessageMax,
      );
    });

    test('is left alone when it already fits', () {
      expect(
        AppState.clipNotificationText('Short', AppState.notificationTitleMax),
        'Short',
      );
      final exact = 'y' * AppState.notificationTitleMax;
      expect(
        AppState.clipNotificationText(exact, AppState.notificationTitleMax),
        exact,
      );
    });
  });
}
