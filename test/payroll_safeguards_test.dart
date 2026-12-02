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
    setUp(() {
      state
        ..currentUser = _head
        ..payrollChecks = [
          _allChecked('sa1'),
          PayrollCheck(
            studentId: 'sa2',
            items: {..._allChecked('sa2').items}
              ..remove(PayrollRequirement.dtrKey(2026, 9)),
          ),
        ];
    });

    test('once, when the last requirement is checked', () async {
      final ben = preview().firstWhere((p) => p.studentId == 'sa2');
      expect(ben.status, 'Incomplete');
      final dtr = ben.requirements.firstWhere(
        (r) => r.key == PayrollRequirement.dtrKey(2026, 9),
      );

      await state.checkPayrollRequirement(ben, dtr);
      await Future<void>.delayed(Duration.zero);
      final told = store.notifications.where(
        (n) => n['title'] == 'Payroll Ready to Approve',
      );
      expect(told.single['userId'], 'admin1');
      expect(told.single['message'], contains(_term));

      // A second check the same session sends nothing more.
      await state.checkPayrollRequirement(ben, dtr);
      await Future<void>.delayed(Duration.zero);
      expect(
        store.notifications.where(
          (n) => n['title'] == 'Payroll Ready to Approve',
        ),
        hasLength(1),
      );
    });

    test('not while someone is still not ready', () async {
      final ana = preview().firstWhere((p) => p.studentId == 'sa1');
      await state.checkPayrollRequirement(ana, ana.requirements.first);
      await Future<void>.delayed(Duration.zero);
      expect(
        store.notifications.where(
          (n) => n['title'] == 'Payroll Ready to Approve',
        ),
        isEmpty,
      );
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
