// After approval: a requirement returned inside the approved payroll holds
// the whole release; the Admins hear once when the Head has everyone ready.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/screens/accounts/payroll_screen.dart';
import 'package:projectsais/services/firestore_service.dart';
import 'package:projectsais/theme/app_theme.dart';

class _Store extends FirestoreService {
  final notifications = <Map<String, dynamic>>[];
  final payroll = <String, Map<String, dynamic>>{};

  @override
  Future<void> addNotification(Map<String, dynamic> payload) async =>
      notifications.add(payload);

  @override
  Future<void> setPayrollCheckItem({
    required String studentId,
    required String studentName,
    required String key,
    required PayrollCheckMark? mark,
  }) async {}

  @override
  Future<void> setPayrollExclusion({
    required String studentId,
    required String studentName,
    required String termLabel,
    required PayrollExclusion? exclusion,
  }) async {}

  @override
  Future<bool> createPayrollRecord(PayrollRecord record) async {
    if (payroll.containsKey(record.id)) return false;
    payroll[record.id] = record.toJson();
    return true;
  }

  @override
  Future<bool> deleteApprovedPayrollRecord(String id) async {
    if (payroll[id]?['status'] != 'Approved') return false;
    payroll.remove(id);
    return true;
  }

  @override
  Future<bool> undoPayrollReleaseRecord(
    String id,
    Map<String, dynamic> data,
  ) async {
    final current = payroll[id];
    if (current == null || current['status'] != 'Released') return false;
    payroll[id] = {...current, ...data, 'status': 'Approved'}
      ..remove('releasedAt')
      ..remove('releasedBy');
    return true;
  }

  @override
  Future<bool> releasePayrollRecord(
    String id,
    Map<String, dynamic> data,
  ) async {
    final current = payroll[id];
    if (current == null || current['status'] != 'Approved') return false;
    payroll[id] = {...current, ...data};
    return true;
  }
}

const _term = '1st Semester, AY 2026-2027';
final _start = DateTime(2026, 8, 1);
final _end = DateTime(2026, 12, 31);

User _assistant(String id, String name) => User(
  id: id,
  name: name,
  email: '$id@example.com',
  role: 'Student Assistant',
);

AttendanceRecord _hours(String id, String studentId, String date) =>
    AttendanceRecord(
      id: id,
      studentId: studentId,
      studentName: studentId,
      date: date,
      timeIn: '8:00 AM',
      timeOut: '12:00 PM',
      totalHours: 4,
    );

const _checked = PayrollCheckMark(
  status: PayrollCheckMark.checked,
  by: 'Hana Head',
  at: '2026-12-01T09:00:00.000',
);

PayrollCheck _allChecked(String studentId) => PayrollCheck(
  studentId: studentId,
  items: {
    PayrollRequirement.requirementsKey: _checked,
    PayrollRequirement.endorsementKey: _checked,
    PayrollRequirement.contractKey(_term): _checked,
    PayrollRequirement.dtrKey(2026, 9): _checked,
  },
);

final _admin = User(
  id: 'admin1',
  name: 'Ada Admin',
  email: 'admin@example.com',
  role: 'Admin',
);
final _head = User(
  id: 'head1',
  name: 'Hana Head',
  email: 'head@example.com',
  role: 'Head',
);

void main() {
  late _Store store;
  late AppState state;

  setUp(() {
    store = _Store();
    state = AppState(firestoreService: store)
      ..currentUser = _admin
      ..users = [
        _admin,
        _head,
        _assistant('sa1', 'Ana Reyes'),
        _assistant('sa2', 'Ben Cruz'),
      ]
      ..attendance = [
        _hours('a1', 'sa1', 'Sep 10, 2026'),
        _hours('b1', 'sa2', 'Sep 11, 2026'),
      ]
      ..payrollChecks = [_allChecked('sa1'), _allChecked('sa2')];
  });

  List<PayrollRecord> preview() => state.buildPayrollPreview(
    start: _start,
    endInclusive: _end,
    periodLabel: _term,
  );

  Future<void> approveAll() async {
    final (count, _) = await state.approvePayroll(preview());
    expect(count, 2);
  }

  group('a requirement returned after approval', () {
    test('holds the release of everyone in the period', () async {
      await approveAll();
      expect(state.approvedPayrollBlockers(_start, _end), isEmpty);

      // The Head returns Ana's September DTR after the approval.
      state.payrollChecks = [
        PayrollCheck(
          studentId: 'sa1',
          items: {
            ..._allChecked('sa1').items,
            PayrollRequirement.dtrKey(2026, 9): const PayrollCheckMark(
              status: PayrollCheckMark.returned,
              note: 'Wrong month',
              by: 'Hana Head',
              at: '2026-12-02T09:00:00.000',
            ),
          },
        ),
        _allChecked('sa2'),
      ];
      final blockers = state.approvedPayrollBlockers(_start, _end);
      expect(blockers.single.record.studentName, 'Ana Reyes');
      expect(
        AppStatePayroll.payrollBlockerText(blockers.single),
        allOf(contains("Ana Reyes's"), contains('was returned after approval')),
      );

      // Even releasing only Ben (a filter) is refused: one bundle.
      final ben = preview().where((p) => p.studentId == 'sa2').toList();
      await expectLater(state.releasePayroll(ben), throwsStateError);
      expect(
        store.payroll.values.map((p) => p['status']),
        everyElement('Approved'),
      );
    });

    test('once checked again, the release goes through', () async {
      await approveAll();
      final approved = preview().where((p) => p.status == 'Approved').toList();
      final (count, _) = await state.releasePayroll(approved);
      expect(count, 2);
    });
  });

  group('the Admins hear when everyone is ready', () {
    // A term already over (the notice waits for the term's end).
    const pastTerm = '1st Semester, AY 2025-2026';
    PayrollCheck pastChecked(String id) => PayrollCheck(
      studentId: id,
      items: {
        PayrollRequirement.requirementsKey: _checked,
        PayrollRequirement.endorsementKey: _checked,
        PayrollRequirement.contractKey(pastTerm): _checked,
        PayrollRequirement.dtrKey(2025, 9): _checked,
      },
    );
    List<PayrollRecord> pastPreview() => state.buildPayrollPreview(
      start: DateTime(2025, 8, 1),
      endInclusive: DateTime(2025, 12, 31),
      periodLabel: pastTerm,
    );
    Iterable<Map<String, dynamic>> told() => store.notifications.where(
      (n) => n['title'] == 'Payroll Ready to Approve',
    );

    setUp(() {
      state
        ..currentUser = _head
        ..attendance = [
          _hours('a1', 'sa1', 'Sep 10, 2025'),
          _hours('b1', 'sa2', 'Sep 11, 2025'),
        ]
        ..payrollChecks = [
          pastChecked('sa1'),
          PayrollCheck(
            studentId: 'sa2',
            items: {...pastChecked('sa2').items}
              ..remove(PayrollRequirement.dtrKey(2025, 9)),
          ),
        ];
    });

    test('once, when the last requirement is checked', () async {
      final ben = pastPreview().firstWhere((p) => p.studentId == 'sa2');
      expect(ben.status, 'Incomplete');
      final dtr = ben.requirements.firstWhere(
        (r) => r.key == PayrollRequirement.dtrKey(2025, 9),
      );

      await state.checkPayrollRequirement(ben, dtr);
      await Future<void>.delayed(Duration.zero);
      expect(told().single['userId'], 'admin1');
      expect(told().single['message'], contains(pastTerm));

      // A second check the same session sends nothing more.
      await state.checkPayrollRequirement(ben, dtr);
      await Future<void>.delayed(Duration.zero);
      expect(told(), hasLength(1));
    });

    test('not while someone is still not ready', () async {
      final ana = pastPreview().firstWhere((p) => p.studentId == 'sa1');
      await state.checkPayrollRequirement(ana, ana.requirements.first);
      await Future<void>.delayed(Duration.zero);
      expect(told(), isEmpty);
    });

    test('not before the term is over', () async {
      state
        ..attendance = [
          _hours('a1', 'sa1', 'Sep 10, 2099'),
          _hours('b1', 'sa2', 'Sep 11, 2099'),
        ]
        ..payrollChecks = const [];
      final rows = state.buildPayrollPreview(
        start: DateTime(2099, 8, 1),
        endInclusive: DateTime(2099, 12, 31),
        periodLabel: '1st Semester, AY 2099-2100',
      );
      for (final row in rows) {
        for (final r in row.requirements) {
          await state.checkPayrollRequirement(row, r);
        }
      }
      await Future<void>.delayed(Duration.zero);
      expect(told(), isEmpty);
    });
  });

  group('undo', () {
    test('an approval taken back leaves them Ready again', () async {
      await approveAll();
      final approved = preview().where((p) => p.status == 'Approved').toList();
      expect(await state.undoPayrollApproval(approved), 2);
      expect(store.payroll, isEmpty);
      expect(preview().map((p) => p.status), everyElement('Ready'));
      expect(store.notifications, isEmpty);
    });

    test(
      "today's release taken back is Approved again, the student told",
      () async {
        await approveAll();
        final approved = preview()
            .where((p) => p.status == 'Approved')
            .toList();
        await state.releasePayroll(approved);
        final released = preview()
            .where((p) => p.status == 'Released')
            .toList();
        expect(released.every(state.canUndoRelease), isTrue);

        expect(await state.undoPayrollRelease(released), 2);
        await Future<void>.delayed(Duration.zero);
        expect(
          store.payroll.values.map((p) => p['status']),
          everyElement('Approved'),
        );
        expect(preview().map((p) => p.status), everyElement('Approved'));
        expect(
          store.notifications.where(
            (n) => n['title'] == 'Payout Release Undone',
          ),
          hasLength(2),
        );
        // Then the approval can be taken back too.
        expect(
          await state.undoPayrollApproval(
            preview().where((p) => p.status == 'Approved').toList(),
          ),
          2,
        );
      },
    );

    test("a release from another day can't be undone", () {
      final old = PayrollRecord(
        id: 'p1',
        studentId: 'sa1',
        studentName: 'Ana Reyes',
        office: '',
        periodStart: '2026-08-01',
        periodEnd: '2026-12-31',
        periodLabel: _term,
        monthlyBreakdown: const [],
        dtrVerified: true,
        reportVerified: true,
        status: 'Released',
        releasedAt: 'Jan 5, 2026',
      );
      expect(state.canUndoRelease(old), isFalse);
    });
  });

  group('on the Payroll page', () {
    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1400, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: AppTheme.theme,
            home: const Scaffold(body: PayrollScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    ElevatedButton releaseButton(WidgetTester tester) =>
        tester.widget<ElevatedButton>(
          find.ancestor(
            of: find.text('Release'),
            matching: find.byWidgetPredicate((w) => w is ElevatedButton),
          ),
        );

    testWidgets('a returned requirement holds Release and says why', (
      tester,
    ) async {
      await approveAll();
      state.payrollChecks = [
        PayrollCheck(
          studentId: 'sa1',
          items: {
            ..._allChecked('sa1').items,
            PayrollRequirement.dtrKey(2026, 9): const PayrollCheckMark(
              status: PayrollCheckMark.returned,
              note: 'Wrong month',
              by: 'Hana Head',
              at: '2026-12-02T09:00:00.000',
            ),
          },
        ),
        _allChecked('sa2'),
      ];
      await pump(tester);
      expect(find.text('Release is held'), findsOneWidget);
      expect(find.textContaining("Ana Reyes's"), findsWidgets);
      expect(releaseButton(tester).onPressed, isNull);
    });

    testWidgets('Undo approval puts it back after asking', (tester) async {
      await approveAll();
      await pump(tester);
      await tester.tap(find.text('Undo approval (2)'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Take back the approval of 2'),
        findsOneWidget,
      );
      await tester.tap(find.text('Undo approval').last);
      await tester.pumpAndSettle();
      expect(store.payroll, isEmpty);
      expect(find.textContaining('Undo approval ('), findsNothing);
    });

    testWidgets('with a filter on, Release names who it pays', (tester) async {
      state.users = [
        for (final u in state.users)
          u.id == 'sa1'
              ? u.copyWith(campus: 'Boac')
              : u.id == 'sa2'
              ? u.copyWith(campus: 'Gasan')
              : u,
      ];
      await approveAll();
      await pump(tester);
      expect(find.text('Release'), findsOneWidget);

      await tester.tap(find.text('All campuses'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Boac').last);
      await tester.pumpAndSettle();
      expect(find.text('Release 1 shown'), findsOneWidget);

      await tester.tap(find.text('Release 1 shown'));
      await tester.pumpAndSettle();
      expect(find.textContaining('the 1 shown (Campus: Boac)'), findsOneWidget);
      expect(
        find.textContaining(
          '1 other approved Student Assistant(s) are not '
          'included',
        ),
        findsOneWidget,
      );
    });
  });
}
