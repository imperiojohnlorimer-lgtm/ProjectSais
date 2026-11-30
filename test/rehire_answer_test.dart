import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/models/rehire_answer.dart';
import 'package:projectsais/screens/accounts/rehiring_screen.dart';
import 'package:projectsais/services/firestore_service.dart';
import 'package:projectsais/theme/app_theme.dart';
import 'package:projectsais/widgets/next_term_card.dart';

/// Keeps what the app saves, in memory.
class _Store extends FirestoreService {
  final answers = <String, RehireAnswer>{};
  final records = <String, RehireRecord>{};
  final notifications = <Map<String, dynamic>>[];
  final deletedDocuments = <String>[];
  bool failAnswers = false;

  /// Runs when an answer is saved: a test's live list echoing it first.
  void Function(RehireAnswer answer)? onSetAnswer;

  @override
  Future<void> setRehireAnswer(RehireAnswer answer) async {
    if (failAnswers) throw Exception('permission-denied');
    answers[answer.id] = answer;
    onSetAnswer?.call(answer);
  }

  @override
  Future<void> setRehireRecord(RehireRecord record) async =>
      records[record.id] = record;

  @override
  Future<void> deleteDocument(String id) async => deletedDocuments.add(id);

  @override
  Future<void> addNotification(Map<String, dynamic> payload) async =>
      notifications.add(payload);
}

final _head = User(
  id: 'head',
  name: 'Hana Head',
  email: 'h@x.com',
  role: 'Head',
);
final _sup = User(
  id: 'sup',
  name: 'Sam Supervisor',
  email: 's@x.com',
  role: 'Supervisor',
);
final _sa = User(
  id: 'sa',
  name: 'Sia Assistant',
  email: 'a@x.com',
  role: 'Student Assistant',
);

// The term the page and the card ask about with the default settings
// (2026-2027, 1st Semester): the one after it.
const _year = '2026-2027';
const _semester = '2nd Semester';
const _termLabel = '2nd Semester, AY 2026-2027';

AppState _state(_Store store, User me) => AppState(firestoreService: store)
  ..currentUser = me
  ..users = [_head, _sup, _sa]
  ..offices = [
    Office(
      id: 'o1',
      name: 'Library',
      code: 'LIB',
      headIds: const ['sup'],
      headNames: const ['Sam Supervisor'],
      assistantIds: const ['sa'],
      assistantNames: const ['Sia Assistant'],
    ),
  ];

RehireAnswer _answer({bool wants = false, String note = ''}) => RehireAnswer(
  id: RehireAnswer.idFor('sa', _year, _semester),
  studentId: 'sa',
  studentName: 'Sia Assistant',
  academicYear: _year,
  semester: _semester,
  wantsToContinue: wants,
  note: note,
);

RehireRecord _record({
  String decision = RehireRecord.rehired,
  bool studentDeclined = false,
}) => RehireRecord(
  id: RehireRecord.idFor('sa', _year, _semester),
  studentId: 'sa',
  studentName: 'Sia Assistant',
  academicYear: _year,
  semester: _semester,
  decision: decision,
  decidedById: 'head',
  decidedByName: 'Hana Head',
  decidedAt: '2026-11-30T00:00:00.000',
  studentDeclined: studentDeclined,
);

Future<void> _pump(WidgetTester tester, AppState state, Widget page) {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  return tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        theme: AppTheme.theme,
        home: Scaffold(body: SingleChildScrollView(child: page)),
      ),
    ),
  );
}

void main() {
  group('the model', () {
    test('an answer id holds the student and the term', () {
      expect(
        RehireAnswer.idFor('sa', '2026-2027', '2nd Semester'),
        'answer_sa_2026-2027_2nd-Semester',
      );
      expect(
        RehireAnswer.idFor('sa', '2027-2028', 'Summer'),
        'answer_sa_2027-2028_Summer',
      );
    });

    test('answeredAt reads a pending stamp, a Timestamp and a date text', () {
      final base = {
        'id': 'x',
        'studentId': 'sa',
        'wantsToContinue': true,
        'academicYear': _year,
        'semester': _semester,
      };
      expect(RehireAnswer.fromJson({...base}).answeredAt, isNull);
      expect(
        RehireAnswer.fromJson({
          ...base,
          'answeredAt': Timestamp.fromDate(DateTime.utc(2026, 11, 30)),
        }).answeredAt?.toUtc(),
        DateTime.utc(2026, 11, 30),
      );
      expect(
        RehireAnswer.fromJson({
          ...base,
          'answeredAt': '2026-11-30T01:00:00.000Z',
        }).answeredAt?.toUtc(),
        DateTime.utc(2026, 11, 30, 1),
      );
      expect(RehireAnswer.fromJson({...base}).declined, isFalse);
      expect(
        RehireAnswer.fromJson({...base, 'wantsToContinue': false}).declined,
        isTrue,
      );
    });

    test('a rehire record keeps studentDeclined through save and copy', () {
      final declined = _record(
        decision: RehireRecord.notRehired,
        studentDeclined: true,
      );
      expect(declined.toJson()['studentDeclined'], true);
      expect(RehireRecord.fromJson(declined.toJson()).studentDeclined, isTrue);
      expect(declined.copyWith(applied: true).studentDeclined, isTrue);
      // Left out entirely when false, so an older record saves as before.
      expect(_record().toJson().containsKey('studentDeclined'), isFalse);
      expect(
        RehireRecord.fromJson(_record().toJson()).studentDeclined,
        isFalse,
      );
    });
  });

  group('answering', () {
    test('a Student Assistant answers and the Head is told', () async {
      final store = _Store();
      final state = _state(store, _sa);
      final problem = await state.answerRehireQuestion(
        wantsToContinue: false,
        note: '  Graduating  ',
      );
      expect(problem, isNull);
      final saved = store.answers[RehireAnswer.idFor('sa', _year, _semester)]!;
      expect(saved.wantsToContinue, isFalse);
      expect(saved.note, 'Graduating');
      expect(saved.studentName, 'Sia Assistant');
      expect(state.myRehireAnswer?.declined, isTrue);
      final told = store.notifications.single;
      expect(told['userId'], 'head');
      expect(told['type'], 'rehire');
      expect(
        told['message'],
        "Sia Assistant doesn't want to continue as a Student Assistant for "
        '$_termLabel.',
      );
    });

    test('the Head is told only when the answer is new or changed', () async {
      final store = _Store();
      final state = _state(store, _sa);
      await state.answerRehireQuestion(wantsToContinue: true);
      expect(store.notifications, hasLength(1));
      // The same answer again (a new note, say) tells nobody again.
      await state.answerRehireQuestion(wantsToContinue: true, note: 'Thanks');
      expect(store.notifications, hasLength(1));
      // A different answer does.
      await state.answerRehireQuestion(wantsToContinue: false);
      expect(store.notifications, hasLength(2));
      expect(store.notifications.last['message'], contains("doesn't want"));
      expect(state.rehireAnswers, hasLength(1));
    });

    test('the change is noticed when the live list gets it first', () async {
      final store = _Store();
      final state = _state(store, _sa)..rehireAnswers = [_answer(wants: true)];
      store.onSetAnswer = (a) => state.rehireAnswers = [a];
      await state.answerRehireQuestion(wantsToContinue: false);
      expect(store.notifications, hasLength(1));
      expect(state.rehireAnswers, hasLength(1));
      expect(state.rehireAnswers.single.declined, isTrue);
    });

    test(
      'only a Student Assistant answers, and a long note is refused',
      () async {
        final store = _Store();
        expect(
          await _state(store, _sup).answerRehireQuestion(wantsToContinue: true),
          isNotNull,
        );
        expect(
          await _state(
            store,
            _sa,
          ).answerRehireQuestion(wantsToContinue: true, note: 'x' * 301),
          isNotNull,
        );
        expect(store.answers, isEmpty);
        expect(store.notifications, isEmpty);
      },
    );

    test('a failed save says so and tells nobody', () async {
      final store = _Store()..failAnswers = true;
      final state = _state(store, _sa);
      final problem = await state.answerRehireQuestion(wantsToContinue: true);
      expect(problem, contains("couldn't be saved"));
      expect(state.rehireAnswers, isEmpty);
      expect(store.notifications, isEmpty);
    });

    test('a rehire answer opens the Rehiring page for the Head', () {
      final state = _state(_Store(), _head);
      final note = AppNotification(
        id: 'n1',
        userId: 'head',
        title: 'Rehire Answer',
        message: 'x',
        type: 'rehire',
        createdAt: 'today',
      );
      expect(state.notificationTab(note), 'rehiring');
      expect(_state(_Store(), _sa).notificationTab(note), isNull);
    });
  });

  group('a student who said no', () {
    test('cannot be rehired, and loses nothing when refused', () async {
      final store = _Store();
      final state = _state(store, _head)
        ..rehireAnswers = [_answer(note: 'Graduating')]
        ..rehireRecords = [
          RehireRecord(
            id: RehireRecord.idFor('sa', _year, _semester),
            studentId: 'sa',
            studentName: 'Sia Assistant',
            academicYear: _year,
            semester: _semester,
            decision: RehireRecord.notRehired,
            decidedById: 'head',
            decidedByName: 'Hana Head',
            decidedAt: '2026-11-30T00:00:00.000',
            contractDocumentId: 'old_contract',
          ),
        ];
      final problem = await state.decideRehire(
        user: _sa,
        termYear: _year,
        termSemester: _semester,
        rehire: true,
        officeId: 'o1',
      );
      expect(problem, contains('do not want to continue'));
      // Nothing was changed: not the record, not the old contract.
      expect(store.records, isEmpty);
      expect(store.deletedDocuments, isEmpty);
      expect(store.notifications, isEmpty);
    });

    test('can be rehired again once they change their answer', () async {
      final store = _Store();
      final state = _state(store, _head)
        ..rehireAnswers = [_answer(wants: true)];
      // Past the "said no" check: it now only asks for an office.
      expect(
        await state.decideRehire(
          user: _sa,
          termYear: _year,
          termSemester: _semester,
          rehire: true,
        ),
        'Choose the office they will be rehired to.',
      );
    });

    test('Not rehire is recorded as declined by the student', () async {
      final store = _Store();
      final state = _state(store, _head)..rehireAnswers = [_answer()];
      final problem = await state.decideRehire(
        user: _sa,
        termYear: _year,
        termSemester: _semester,
        rehire: false,
        remarks: 'Declined by the student',
      );
      expect(problem, isNull);
      final record = store.records.values.single;
      expect(record.studentDeclined, isTrue);
      expect(record.isRehired, isFalse);
      final toStudent = store.notifications.firstWhere(
        (n) => n['userId'] == 'sa',
      );
      expect(toStudent['title'], 'Your Decision Was Recorded');
      expect(toStudent['message'], contains('As you asked'));
      expect(toStudent['message'], isNot(contains('not be renewed')));
    });

    test('Not rehire without an answer is an ordinary non-renewal', () async {
      final store = _Store();
      final state = _state(store, _head)
        ..rehireAnswers = [_answer(wants: true)];
      await state.decideRehire(
        user: _sa,
        termYear: _year,
        termSemester: _semester,
        rehire: false,
      );
      expect(store.records.values.single.studentDeclined, isFalse);
      final toStudent = store.notifications.firstWhere(
        (n) => n['userId'] == 'sa',
      );
      expect(toStudent['title'], 'Student Assistantship Not Renewed');
    });

    test('a rehire decided earlier is not put into effect', () async {
      final store = _Store();
      final record = _record();
      final state = _state(store, _head)
        ..rehireAnswers = [_answer()]
        ..rehireRecords = [record];
      final problem = await state.applyRehireDecisionNow(record);
      expect(problem, contains('does not want to continue'));
      expect(store.records, isEmpty);
      expect(state.rehireRecords.single.applied, isFalse);
    });
  });

  group('the Student Assistant card', () {
    testWidgets('asks, saves the answer, and shows it with a way to change', (
      tester,
    ) async {
      final store = _Store();
      final state = _state(store, _sa);
      await _pump(tester, state, const NextTermCard());

      expect(find.text('Next Term'), findsOneWidget);
      expect(find.text(_termLabel), findsOneWidget);
      expect(find.text('I want to continue'), findsOneWidget);
      expect(find.text("I don't want to continue"), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Moving away');

      // "No" asks first; Cancel saves nothing and tells nobody.
      await tester.tap(find.text("I don't want to continue"));
      await tester.pumpAndSettle();
      expect(find.text("Don't continue next term?"), findsOneWidget);
      expect(find.textContaining(_termLabel), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(store.answers, isEmpty);
      expect(store.notifications, isEmpty);
      expect(find.text('Moving away'), findsOneWidget);

      // Confirmed, it is saved.
      await tester.tap(find.text("I don't want to continue"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("Yes, I don't want to continue"));
      await tester.pumpAndSettle();

      expect(store.answers.values.single.declined, isTrue);
      expect(store.answers.values.single.note, 'Moving away');
      expect(
        find.text("You told the Head you don't want to continue."),
        findsOneWidget,
      );
      expect(find.text('Your note: Moving away'), findsOneWidget);
      expect(find.text('I want to continue'), findsNothing);

      // Change it: the note comes back, and Cancel leaves the answer alone.
      await tester.tap(find.text('Change my answer'));
      await tester.pumpAndSettle();
      expect(find.text('I want to continue'), findsOneWidget);
      expect(find.text('Moving away'), findsOneWidget);
      await tester.tap(find.text('I want to continue'));
      await tester.pumpAndSettle();
      expect(store.answers.values.single.wantsToContinue, isTrue);
      expect(
        find.text('You told the Head you want to continue.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'yes is saved without asking; a no already given is not asked again',
      (tester) async {
        final store = _Store();
        final state = _state(store, _sa);
        await _pump(tester, state, const NextTermCard());
        await tester.tap(find.text('I want to continue'));
        await tester.pumpAndSettle();
        expect(find.text("Don't continue next term?"), findsNothing);
        expect(store.answers.values.single.wantsToContinue, isTrue);

        // Already a no: changing just the note saves at once.
        state.rehireAnswers = [_answer()];
        store.answers.clear();
        await _pump(tester, state, const NextTermCard());
        await tester.tap(find.text('Change my answer'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Graduating in May');
        await tester.tap(find.text("I don't want to continue"));
        await tester.pumpAndSettle();
        expect(find.text("Don't continue next term?"), findsNothing);
        expect(store.answers.values.single.note, 'Graduating in May');
      },
    );

    testWidgets('a failed save shows the problem and keeps asking', (
      tester,
    ) async {
      final store = _Store()..failAnswers = true;
      final state = _state(store, _sa);
      await _pump(tester, state, const NextTermCard());
      await tester.tap(find.text('I want to continue'));
      await tester.pumpAndSettle();
      expect(find.textContaining("couldn't be saved"), findsOneWidget);
      expect(find.text('I want to continue'), findsOneWidget);
    });

    testWidgets('is not shown to anyone but a Student Assistant', (
      tester,
    ) async {
      await _pump(tester, _state(_Store(), _sup), const NextTermCard());
      expect(find.text('Next Term'), findsNothing);
    });
  });

  group('the Head\'s Rehiring page', () {
    testWidgets('shows what each student said and blocks Rehire for a no', (
      tester,
    ) async {
      final state = _state(_Store(), _head)
        ..rehireAnswers = [_answer(note: 'Graduating')];
      await _pump(tester, state, const RehiringScreen());
      expect(find.text("Student: doesn't want to continue"), findsOneWidget);
      expect(find.text("Student's note: Graduating"), findsOneWidget);
      final rehire = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Rehire'),
      );
      expect(rehire.onPressed, isNull);
    });

    testWidgets('a student with no answer can still be rehired', (
      tester,
    ) async {
      final state = _state(_Store(), _head);
      await _pump(tester, state, const RehiringScreen());
      expect(find.text('Student: no answer yet'), findsOneWidget);
      final rehire = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'Rehire'),
      );
      expect(rehire.onPressed, isNotNull);
    });

    testWidgets('the decision dialog opens on Don\'t rehire with the reason', (
      tester,
    ) async {
      final state = _state(_Store(), _head)..rehireAnswers = [_answer()];
      await _pump(tester, state, const RehiringScreen());
      await tester.tap(find.widgetWithText(OutlinedButton, "Don't Rehire"));
      await tester.pumpAndSettle();
      expect(find.text(declinedByStudentRemarks), findsOneWidget);
      expect(find.textContaining('The student says'), findsOneWidget);
      final rehireSegment = tester.widget<SegmentedButton<bool>>(
        find.byType(SegmentedButton<bool>),
      );
      expect(rehireSegment.segments.first.enabled, isFalse);
      expect(rehireSegment.selected, {false});
    });

    testWidgets(
      'a Rehired decision the student then refused cannot be applied',
      (tester) async {
        final state = _state(_Store(), _head)
          ..rehireRecords = [_record()]
          ..rehireAnswers = [_answer()];
        await _pump(tester, state, const RehiringScreen());
        expect(find.textContaining('The student now says'), findsOneWidget);
        expect(find.text('Apply now'), findsNothing);
        // Edit opens on Don't rehire, with the reason in the remarks.
        await tester.tap(find.widgetWithText(OutlinedButton, 'Edit'));
        await tester.pumpAndSettle();
        expect(find.text(declinedByStudentRemarks), findsOneWidget);
      },
    );

    // TC-S03: once the term starts the decision is in effect, no Apply now.
    testWidgets('a decision in effect says so and offers no Apply now', (
      tester,
    ) async {
      final state = _state(_Store(), _head)
        ..rehireRecords = [_record().copyWith(applied: true)];
      await _pump(tester, state, const RehiringScreen());
      expect(find.text('In effect'), findsOneWidget);
      expect(find.text('Apply now'), findsNothing);

      // Still waiting for its term: Apply now is offered instead.
      state.rehireRecords = [_record()];
      await _pump(tester, state, const RehiringScreen());
      expect(find.text('In effect'), findsNothing);
      expect(find.text('Apply now'), findsOneWidget);
    });

    test('the spreadsheet has a column for the answer', () {
      final rows = rehiringCsvRows(
        [_sa],
        {'sa': null},
        {'sa': null},
        _termLabel,
        {'sa': _answer()},
      );
      final header = rows.first;
      final column = header.indexOf("Student's answer");
      expect(column, greaterThan(-1));
      expect(rows[1][column], "Doesn't want to continue");
      // Without answers handed in, the column says so.
      expect(
        rehiringCsvRows([_sa], {'sa': null}, {
          'sa': null,
        }, _termLabel)[1][column],
        'No answer yet',
      );
    });
  });
}
