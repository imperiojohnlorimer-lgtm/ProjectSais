// A DTR is decided once, on Sent to Head or Payroll Requirements, and
// Return goes only where someone can fix it: DTRs to the supervisor, the
// application requirements to the student (who sends a corrected copy);
// the Endorsement Letter and Contract are the Head's to remake.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/screens/accounts/head_forwards_screen.dart';
import 'package:projectsais/screens/accounts/payroll_requirements_screen.dart';
import 'package:projectsais/screens/pay/my_pay_screen.dart';
import 'package:projectsais/services/firestore_service.dart';
import 'package:projectsais/services/supabase_storage_service.dart';
import 'package:projectsais/utils/file_names.dart';
import 'dart:typed_data';
import 'package:projectsais/theme/app_theme.dart';
import 'package:projectsais/widgets/focus_highlight.dart';

class _Store extends FirestoreService {
  final notifications = <Map<String, dynamic>>[];
  final items = <String, PayrollCheckMark?>{};
  final reviewed = <String, bool>{};
  final corrections = <String, Map<String, dynamic>>{};

  @override
  Future<void> addNotification(Map<String, dynamic> payload) async =>
      notifications.add(payload);

  @override
  Future<void> setPayrollCheckItem({
    required String studentId,
    required String studentName,
    required String key,
    required PayrollCheckMark? mark,
  }) async => items['$studentId/$key'] = mark;

  @override
  Future<void> setHeadForwardReviewed(String id, bool value) async =>
      reviewed[id] = value;

  @override
  Future<void> addPayrollCorrection(
    String id,
    Map<String, dynamic> data,
  ) async => corrections[id] = data;

  @override
  Future<List<String>> getHeadIds() async => ['head1'];

  final deletedCorrections = <String>[];

  @override
  Future<void> deletePayrollCorrection(String id) async =>
      deletedCorrections.add(id);
}

const _term = '1st Semester, AY 2026-2027';
final _start = DateTime(2026, 8, 1);
final _end = DateTime(2026, 12, 31);

final _head = User(
  id: 'head1',
  name: 'Hana Head',
  email: 'head@example.com',
  role: 'Head',
);
final _ana = User(
  id: 'sa1',
  name: 'Ana Reyes',
  email: 'sa1@example.com',
  role: 'Student Assistant',
);

AttendanceRecord _hours(String id, String date) => AttendanceRecord(
  id: id,
  studentId: 'sa1',
  studentName: 'Ana Reyes',
  date: date,
  timeIn: '8:00 AM',
  timeOut: '12:00 PM',
  totalHours: 4,
);

HeadForward _dtr(String id, String studentId, String month) => HeadForward(
  id: id,
  type: 'dtr_report',
  studentId: studentId,
  studentName: 'Ana Reyes',
  title: 'DTR/Accomplishment Report ($month)',
  fileName: '$id.docx',
  storagePath: 'reports/sv1/$id.docx',
  sentByName: 'Sam Supervisor',
  sentById: 'sv1',
  sentAt: 'Oct 2, 2026',
);

void main() {
  late _Store store;
  late AppState state;

  setUp(() {
    store = _Store();
    state = AppState(firestoreService: store)
      ..currentUser = _head
      ..users = [_head, _ana]
      ..offices = [
        const Office(
          id: 'o1',
          name: 'Registrar',
          code: 'REG',
          headIds: ['sv1'],
          headNames: ['Sam Supervisor'],
          assistantIds: ['sa1'],
          assistantNames: ['Ana Reyes'],
        ),
      ]
      // Ana's roster record: a forward may name it instead of her account.
      ..students = [
        Student(
          id: 'r1',
          name: 'Ana Reyes',
          email: 'sa1@example.com',
          department: 'CICS',
          userId: 'sa1',
        ),
      ]
      ..attendance = [_hours('a1', 'Sep 10, 2026')]
      ..headForwards = [_dtr('f1', 'r1', 'September 2026')]
      ..applications = [
        Application(
          id: 'app1',
          announcementId: 'call1',
          announcementTitle: Application.generalTitle,
          applicantId: 'sa1',
          applicantName: 'Ana Reyes',
          appliedAt: '2026-07-20T10:00:00.000',
          status: 'Approved',
          submittedDocuments: [
            ApplicationDocument(
              id: 'd1',
              applicationId: 'app1',
              requirementName: 'Certificate of Registration',
              fileName: 'cor.pdf',
              uploadedAt: '2026-07-20T10:00:00.000',
            ),
          ],
        ),
      ];
  });

  PayrollRecord row() => state
      .buildPayrollPreview(
        start: _start,
        endInclusive: _end,
        periodLabel: _term,
      )
      .firstWhere((r) => r.studentId == 'sa1');
  PayrollRequirement req(String key) =>
      row().requirements.firstWhere((r) => r.key == key);
  Iterable<Map<String, dynamic>> toUser(String id) =>
      store.notifications.where((n) => n['userId'] == id);

  group('a DTR is decided once', () {
    test('a forward finds its requirement by the file, even by roster id', () {
      final found = state.dtrRequirementsByForward()['f1']!;
      expect(found.row.studentId, 'sa1');
      expect(found.requirement.key, PayrollRequirement.dtrKey(2026, 9));
    });

    test('a January DTR belongs to the 2nd Semester of the year before', () {
      state
        ..attendance = [_hours('a2', 'Jan 12, 2027')]
        ..headForwards = [_dtr('f2', 'sa1', 'January 2027')];
      final found = state.dtrRequirementsByForward()['f2']!;
      expect(found.row.periodLabel, '2nd Semester, AY 2026-2027');
    });

    test('checking it marks every copy seen and tells the sender; Undo '
        'unmarks', () async {
      state.headForwards = [
        _dtr('f1', 'r1', 'September 2026'),
        _dtr('f0', 'sa1', 'September 2026'),
      ];
      final dtr = req(PayrollRequirement.dtrKey(2026, 9));
      await state.checkPayrollRequirement(row(), dtr);
      await Future<void>.delayed(Duration.zero);
      expect(store.reviewed, {'f1': true, 'f0': true});
      expect(toUser('sv1').single['title'], 'DTR Checked');

      await state.clearPayrollRequirement(row(), dtr);
      expect(store.reviewed, {'f1': false, 'f0': false});
    });
  });

  group('Return goes where it can be fixed', () {
    test('the Endorsement Letter and Contract are remade, not returned', () {
      expect(
        () => state.returnPayrollRequirement(
          row(),
          req(PayrollRequirement.endorsementKey),
          'Wrong date',
        ),
        throwsStateError,
      );
    });

    test('application requirements go back to the student only', () async {
      await state.returnPayrollRequirement(
        row(),
        req(PayrollRequirement.requirementsKey),
        'Last semester\'s COR',
      );
      await Future<void>.delayed(Duration.zero);
      expect(toUser('sa1').single['message'], contains('Upload a corrected'));
      expect(toUser('sv1'), isEmpty);
    });

    test('a DTR still goes back to the supervisor and the student', () async {
      await state.returnPayrollRequirement(
        row(),
        req(PayrollRequirement.dtrKey(2026, 9)),
        'Missing time-out',
      );
      await Future<void>.delayed(Duration.zero);
      expect(toUser('sa1'), hasLength(1));
      expect(toUser('sv1'), hasLength(1));
      expect(store.reviewed['f1'], isTrue);
    });

    test('reminders reach only who can supply each item', () async {
      // Only the Head's own documents missing: nobody to remind.
      state.payrollChecks = [
        PayrollCheck(
          studentId: 'sa1',
          items: {
            PayrollRequirement.requirementsKey: _checked,
            PayrollRequirement.dtrKey(2026, 9): _checked,
          },
        ),
      ];
      state.headForwards = [];
      expect(state.remindPayrollRequirements([row()]), 0);

      // A missing DTR: the student and the supervisor.
      state.payrollChecks = [];
      state.applications = [];
      expect(state.remindPayrollRequirements([row()]), 1);
      await Future<void>.delayed(Duration.zero);
      expect(toUser('sa1'), hasLength(1));
      expect(toUser('sv1').single['message'], contains('DTR'));
      expect(toUser('sv1').single['message'], isNot(contains('Endorsement')));
    });
  });

  group('the student sends a corrected copy', () {
    test('the upload path passes the upload check and the rule', () async {
      final path = payrollCorrectionPath('sa1', 'My COR.pdf');
      expect(path, matches(RegExp(r'^applications/sa1/[^/]+/[^/]+$')));
      // The path check runs before anything is sent: a bad path fails with
      // its own message, a good one gets past it (here to the sign-in).
      Object? error;
      try {
        await SupabaseStorageService.instance.uploadDocument(
          bytes: Uint8List.fromList([37, 80, 68, 70]),
          path: path,
          contentType: 'application/pdf',
        );
      } catch (e) {
        error = e;
      }
      expect(
        error is FormatException &&
            error.message == 'Invalid document storage path.',
        isFalse,
      );
    });

    setUp(() {
      state.payrollChecks = [
        const PayrollCheck(
          studentId: 'sa1',
          items: {
            PayrollRequirement.requirementsKey: PayrollCheckMark(
              status: PayrollCheckMark.returned,
              note: 'Old COR',
              by: 'Hana Head',
              at: '2026-12-02T09:00:00.000',
              fileRef: 'app1',
            ),
          },
        ),
      ];
    });

    test('My Pay offers the upload, then says it was sent', () async {
      state.currentUser = _ana;
      var item = state.myPay!.items.first;
      expect(item.canSendCorrection, isTrue);

      expect(
        await state.sendPayrollCorrection(
          fileName: 'cor-new.pdf',
          storagePath: 'applications/sa1/1765000000000/cor-new.pdf',
        ),
        isNull,
      );
      await Future<void>.delayed(Duration.zero);
      expect(store.corrections.values.single['key'], 'requirements');
      expect(toUser('head1').single['title'], 'Corrected Copy Sent');
      item = state.myPay!.items.first;
      expect(item.sentCorrection, isTrue);
      expect(item.canSendCorrection, isFalse);
    });

    test('the Head sees a new copy to check, the corrected one first', () {
      expect(req(PayrollRequirement.requirementsKey).isResent, isFalse);
      state.payrollCorrections = [
        const PayrollCorrection(
          id: 'sa1_1765000000000',
          studentId: 'sa1',
          studentName: 'Ana Reyes',
          key: 'requirements',
          fileName: 'cor-new.pdf',
          storagePath: 'applications/sa1/1765000000000/cor-new.pdf',
        ),
      ];
      final r = req(PayrollRequirement.requirementsKey);
      expect(r.isResent, isTrue);
      expect(r.files.first.name, 'Corrected copy');
    });
  });

  group('taking a sent copy back', () {
    const copy = PayrollCorrection(
      id: 'sa1_1765000000000',
      studentId: 'sa1',
      studentName: 'Ana Reyes',
      key: 'requirements',
      fileName: 'wrong.pdf',
      storagePath: 'applications/sa1/1765000000000/wrong.pdf',
    );
    PayrollCheck check(String status, {String fileRef = 'app1'}) =>
        PayrollCheck(
          studentId: 'sa1',
          items: {
            PayrollRequirement.requirementsKey: PayrollCheckMark(
              status: status,
              by: 'Hana Head',
              at: '2026-12-02T09:00:00.000',
              fileRef: fileRef,
            ),
          },
        );

    setUp(() {
      state
        ..currentUser = _ana
        ..payrollCorrections = [copy];
    });

    test('a copy the Head hasn\'t decided on can be taken back', () async {
      state.payrollChecks = [check(PayrollCheckMark.returned)];
      expect(state.canWithdrawPayrollCorrection(copy), isTrue);
      expect(await state.withdrawPayrollCorrection(copy), isNull);
      expect(store.deletedCorrections, [copy.id]);
      expect(state.myPayrollCorrections, isEmpty);
      // Back to "returned, nothing sent": the upload shows again.
      expect(state.myPay!.items.first.canSendCorrection, isTrue);
    });

    test('not once the Head checked it, or returned this very copy', () async {
      state.payrollChecks = [check(PayrollCheckMark.checked, fileRef: copy.id)];
      expect(state.canWithdrawPayrollCorrection(copy), isFalse);
      state.payrollChecks = [
        check(PayrollCheckMark.returned, fileRef: copy.id),
      ];
      expect(state.canWithdrawPayrollCorrection(copy), isFalse);
      expect(
        await state.withdrawPayrollCorrection(copy),
        'This copy can no longer be taken back.',
      );
      expect(store.deletedCorrections, isEmpty);
    });

    testWidgets('My Pay shows the files and the copy to take back', (
      tester,
    ) async {
      state.payrollChecks = [check(PayrollCheckMark.returned)];
      // Her own upload is listed; the Endorsement Letter, kept in the
      // Head's folder (she can't open it), isn't.
      final hired = state.applications.single;
      state.applications = [
        Application(
          id: hired.id,
          announcementId: hired.announcementId,
          announcementTitle: hired.announcementTitle,
          applicantId: hired.applicantId,
          applicantName: hired.applicantName,
          appliedAt: hired.appliedAt,
          status: hired.status,
          submittedDocuments: [
            ApplicationDocument(
              id: 'd1',
              applicationId: 'app1',
              requirementName: 'Certificate of Registration',
              fileName: 'cor.pdf',
              storagePath: 'applications/sa1/1765000000000/cor.pdf',
              uploadedAt: '2026-07-20T10:00:00.000',
            ),
            ApplicationDocument(
              id: 'd2',
              applicationId: 'app1',
              requirementName: 'Endorsement Letter',
              fileName: 'endorsement-letter-ana.docx',
              storagePath:
                  'applications/head1/app1/d2/endorsement-letter-ana.docx',
              uploadedAt: '2026-07-25T10:00:00.000',
            ),
          ],
        ),
      ];
      tester.view.physicalSize = const Size(1200, 1800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: AppTheme.theme,
            home: const Scaffold(body: MyPayScreen()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your files'), findsOneWidget);
      expect(find.text('Certificate of Registration'), findsOneWidget);
      expect(find.text('wrong.pdf'), findsOneWidget);
      expect(find.text('cor.pdf'), findsOneWidget);
      expect(find.text('endorsement-letter-ana.docx'), findsNothing);
      expect(find.text('Take back'), findsOneWidget);

      await tester.tap(find.text('Take back'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Take back'));
      await tester.pumpAndSettle();
      expect(store.deletedCorrections, [copy.id]);
      expect(find.text('Upload corrected copy'), findsOneWidget);
    });
  });

  group('a notification opens its item', () {
    AppNotification notice(String type, {String? refId}) => AppNotification(
      id: 'n1',
      userId: 'head1',
      title: 'New copy to check',
      message: 'Ana Reyes sent a corrected copy.',
      type: type,
      createdAt: 'Dec 3, 2026',
      refId: refId,
    );

    Future<void> pump(WidgetTester tester, Widget screen) async {
      tester.view.physicalSize = const Size(1400, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: AppTheme.theme,
            home: Scaffold(body: screen),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    test('payroll notices name the student they are about', () async {
      final dtr = req(PayrollRequirement.dtrKey(2026, 9));
      await state.checkPayrollRequirement(row(), dtr);
      await Future<void>.delayed(Duration.zero);
      expect(toUser('sv1').single['refId'], 'sa1');
    });

    test('opening one keeps its item for that page only', () {
      expect(
        state.openNotification(notice('payroll_requirement', refId: 'sa1')),
        isTrue,
      );
      expect(state.activeTab, 'payroll_requirements');
      expect(state.focusFor('payroll_requirements'), 'sa1');
      expect(state.focusFor('head_forwards'), isNull);
      // Going elsewhere drops it: coming back from the menu later doesn't
      // jump to it.
      state.setTab('dashboard');
      expect(state.focusTarget, isNull);
      // An older notification without one just opens the page.
      state.openNotification(notice('payroll_requirement'));
      expect(state.activeTab, 'payroll_requirements');
      expect(state.focusTarget, isNull);
    });

    testWidgets('Payroll Requirements opens on the student, card open', (
      tester,
    ) async {
      state.openNotification(notice('payroll_requirement', refId: 'sa1'));
      await pump(tester, const PayrollRequirementsScreen());
      // Open without a tap: the checklist shows.
      expect(find.text('Certificate of Registration'), findsWidgets);
      expect(state.focusTarget, isNull);
      // Once it has glowed, the page lets go of it: a term or tab change
      // and back doesn't open and highlight it again.
      expect(
        tester
            .widgetList<FocusHighlight>(find.byType(FocusHighlight))
            .where((h) => h.active),
        isEmpty,
      );
    });

    testWidgets('Sent to Head opens the group holding the forward', (
      tester,
    ) async {
      state.openNotification(notice('head_forward', refId: 'f1'));
      expect(state.activeTab, 'head_forwards');
      await pump(tester, const HeadForwardsScreen());
      expect(find.textContaining('Waiting for your check'), findsOneWidget);
      expect(state.focusTarget, isNull);
    });

    testWidgets('without a notification, cards start closed', (tester) async {
      await pump(tester, const HeadForwardsScreen());
      expect(find.textContaining('Waiting for your check'), findsNothing);
    });
  });

  group('on the pages', () {
    Future<void> pump(WidgetTester tester, Widget screen) async {
      tester.view.physicalSize = const Size(1400, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppState>.value(
          value: state,
          child: MaterialApp(
            theme: AppTheme.theme,
            home: Scaffold(body: screen),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Sent to Head checks a DTR for payroll', (tester) async {
      await pump(tester, const HeadForwardsScreen());
      await tester.tap(find.text('Ana Reyes'));
      await tester.pumpAndSettle();
      expect(find.text('Mark as seen'), findsNothing);
      expect(find.textContaining('Waiting for your check'), findsOneWidget);
      await tester.tap(find.text('Check'));
      await tester.pumpAndSettle();
      expect(
        store.items['sa1/${PayrollRequirement.dtrKey(2026, 9)}']?.status,
        PayrollCheckMark.checked,
      );
      expect(find.textContaining('Checked for payroll'), findsOneWidget);
    });

    testWidgets('Payroll Requirements offers no Return for the Head\'s own '
        'documents', (tester) async {
      state.applications = [
        Application(
          id: 'app1',
          announcementId: 'call1',
          announcementTitle: Application.generalTitle,
          applicantId: 'sa1',
          applicantName: 'Ana Reyes',
          appliedAt: '2026-07-20T10:00:00.000',
          status: 'Approved',
          submittedDocuments: [
            ApplicationDocument(
              id: 'd2',
              applicationId: 'app1',
              requirementName: 'Endorsement Letter',
              fileName: 'endorsement-letter-ana.docx',
              uploadedAt: '2026-07-25T10:00:00.000',
            ),
          ],
        ),
      ];
      await pump(tester, const PayrollRequirementsScreen());
      await tester.tap(find.text('Ana Reyes').first);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Something wrong? Make a new one on Applications'),
        findsWidgets,
      );
      // Only the DTR has a Return (the endorsement and contract don't).
      expect(find.text('Return'), findsOneWidget);
    });
  });
}

const _checked = PayrollCheckMark(
  status: PayrollCheckMark.checked,
  by: 'Hana Head',
  at: '2026-12-01T09:00:00.000',
);
