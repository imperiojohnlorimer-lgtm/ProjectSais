import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/screens/accounts/applicant_screening_screen.dart';
import 'package:projectsais/services/firestore_service.dart';
import 'package:projectsais/theme/app_theme.dart';

/// A Firestore that keeps screening records in memory.
class _Store extends FirestoreService {
  final records = <String, ScreeningRecord>{};

  /// Every archive (true) and restore (false), in order.
  final archiveCalls = <(String, bool, String?)>[];
  bool failArchive = false;

  @override
  Future<void> setScreeningRecordArchived(
    String id, {
    required bool archived,
    String? by,
  }) async {
    if (failArchive) throw Exception('offline');
    archiveCalls.add((id, archived, by));
  }

  @override
  Future<void> setScreeningRecord(ScreeningRecord record) async =>
      records[record.id] = record;

  @override
  Future<List<ScreeningRecord>> getAllScreeningRecords() async =>
      records.values.toList();

  @override
  Future<void> deleteScreeningRecord(String id) async => records.remove(id);
}

const _skillNames = [
  'Communication Skills',
  'Time Management',
  'Technical Proficiency',
  'Initiative & Problem-Solving',
  'Professionalism & Work Ethic',
  'Adaptability & Learning Ability',
  'Teamwork & Collaboration',
];
const _overallNames = [
  'Suitability for the Role',
  'Enthusiasm & Motivation',
  'Potential for Growth',
  'Overall Impression',
];

final _head = User(
  id: 'h1',
  name: 'John Lori',
  email: 'head@marsu.edu.ph',
  role: 'Head',
);

ScreeningRecord _record({
  String id = 'screen-s1-2026-2027',
  String applicationId = '',
  String applicantId = 's1',
  String fullName = 'Kristel Macutong',
  String studentNumber = '23B0626',
  String? archivedAt,
  String? archivedBy,
}) => ScreeningRecord(
  id: id,
  applicationId: applicationId,
  applicantId: applicantId,
  fullName: fullName,
  studentNumber: studentNumber,
  academicProgram: 'BSIT',
  yearLevel: '4th Year',
  permanentAddress: 'Boac',
  presentAddress: 'Boac',
  contactInformation: '0917 123 4567',
  targetOfficeId: 'o1',
  targetOfficeName: 'Registrar',
  skills: {for (final k in _skillNames) k: 4},
  skillNotes: {for (final k in _skillNames) k: ''},
  overall: {for (final k in _overallNames) k: 4},
  overallNotes: {for (final k in _overallNames) k: ''},
  recommendation: 'Recommended',
  interviewerName: 'John Lori',
  interviewerDate: '2026-09-02',
  notedByName: 'John Lori',
  notedByTitle: 'Head of Student Assistantship',
  generalNotes: '',
  academicYear: '2026-2027',
  archivedAt: archivedAt,
  archivedBy: archivedBy,
);

void main() {
  late _Store store;
  late AppState state;
  final onError = FlutterError.onError;

  setUp(() => store = _Store());

  Future<void> pumpRecords(
    WidgetTester tester,
    List<ScreeningRecord> records,
  ) async {
    tester.view.physicalSize = const Size(1440, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // The test font draws every glyph as a full square, so some rows
    // overflow here though they fit in the app.
    addTearDown(() => FlutterError.onError = onError);
    FlutterError.onError = (details) =>
        details.exceptionAsString().contains('overflowed')
        ? null
        : onError?.call(details);
    for (final r in records) {
      store.records[r.id] = r;
    }
    state = AppState(firestoreService: store)
      ..currentUser = _head
      ..users = [_head]
      ..screeningRecords = records;
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(body: ApplicantScreeningScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Screening Records ('));
    await tester.pumpAndSettle();
  }

  Future<void> tapVisible(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('the Head archives a screening record and restores it', (
    tester,
  ) async {
    await pumpRecords(tester, [_record()]);
    expect(find.text('Screening Records (1)'), findsOneWidget);
    // Nothing archived yet: no Records | Archived switch.
    expect(find.textContaining('Archived ('), findsNothing);

    await tapVisible(tester, find.text('Archive'));
    expect(find.text('Archive screening record?'), findsOneWidget);
    await tester.tap(find.text('Archive').last);
    await tester.pumpAndSettle();

    expect(store.archiveCalls, [('screen-s1-2026-2027', true, 'John Lori')]);
    expect(state.screeningRecords.single.isArchived, isTrue);
    expect(
      find.text("Kristel Macutong's screening record was archived."),
      findsOneWidget,
    );
    // Off the list and the count, kept under "Archived".
    expect(find.text('Screening Records (0)'), findsOneWidget);
    expect(find.text('Kristel Macutong'), findsNothing);
    expect(find.text('Records (0)'), findsOneWidget);

    await tapVisible(tester, find.text('Archived (1)'));
    expect(find.text('Kristel Macutong'), findsOneWidget);
    expect(find.text('Archived by John Lori'), findsOneWidget);

    await tapVisible(tester, find.text('Restore'));
    expect(store.archiveCalls.last, (
      'screen-s1-2026-2027',
      false,
      'John Lori',
    ));
    expect(state.screeningRecords.single.isArchived, isFalse);
    // Back in the list; with nothing archived the switch goes away.
    expect(find.text('Screening Records (1)'), findsOneWidget);
    expect(find.text('Kristel Macutong'), findsOneWidget);
    expect(find.textContaining('Archived ('), findsNothing);
  });

  testWidgets('a failed archive says why and keeps the card', (tester) async {
    store.failArchive = true;
    await pumpRecords(tester, [_record()]);

    await tapVisible(tester, find.text('Archive'));
    await tester.tap(find.text('Archive').last);
    await tester.pumpAndSettle();

    expect(
      find.text('Could not archive it. Check your connection and try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('That did not go through'), findsNothing);
    expect(state.screeningRecords.single.isArchived, isFalse);
    expect(find.text('Kristel Macutong'), findsOneWidget);
    expect(find.text('Screening Records (1)'), findsOneWidget);
  });

  testWidgets('an archived record saved again stays archived', (tester) async {
    // An older record, saved under an id that isn't the stable one: the
    // save moves it to the stable id and deletes this copy.
    await pumpRecords(tester, [
      _record(
        id: 'legacy-1',
        archivedAt: '2026-12-01T00:00:00.000Z',
        archivedBy: 'John Lori',
      ),
    ]);
    await tapVisible(tester, find.text('Archived (1)'));
    await tapVisible(tester, find.text('Review Sheet'));
    await tapVisible(tester, find.text('Save Assessment Record').first);

    final saved = store.records['screen-s1-2026-2027'];
    expect(saved, isNotNull);
    expect(store.records.containsKey('legacy-1'), isFalse);
    expect(saved!.archivedAt, '2026-12-01T00:00:00.000Z');
    expect(saved.archivedBy, 'John Lori');
    expect(saved.toJson()['archivedAt'], '2026-12-01T00:00:00.000Z');
    // Back on the Archived list, where the record is.
    expect(find.text('Archived (1)'), findsOneWidget);
    expect(find.text('Archived by John Lori'), findsOneWidget);
    expect(find.text('Kristel Macutong'), findsOneWidget);
  });

  testWidgets('a restore made while the form is open is kept by its save', (
    tester,
  ) async {
    await pumpRecords(tester, [
      _record(archivedAt: '2026-12-01T00:00:00.000Z', archivedBy: 'John Lori'),
    ]);
    await tapVisible(tester, find.text('Archived (1)'));
    await tapVisible(tester, find.text('Review Sheet'));
    // Away from the form, restore the record, then back to the form.
    await tapVisible(tester, find.text('Screening Records (0)'));
    await tapVisible(tester, find.text('Archived (1)'));
    await tapVisible(tester, find.text('Restore'));
    // Let the "back in the list" message go: it covers the Save button.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Official Evaluation Sheet'));
    await tapVisible(tester, find.text('Save Assessment Record').first);

    expect(store.records['screen-s1-2026-2027']!.isArchived, isFalse);
    expect(state.screeningRecords.single.isArchived, isFalse);
    expect(find.text('Screening Records (1)'), findsOneWidget);
    expect(find.text('Kristel Macutong'), findsOneWidget);
    expect(find.textContaining('Archived ('), findsNothing);
  });

  testWidgets('after the last restore, archiving again stays on Records', (
    tester,
  ) async {
    await pumpRecords(tester, [
      _record(),
      _record(
        id: 'screen-s2-2026-2027',
        applicantId: 's2',
        fullName: 'Ana Reyes',
        studentNumber: '23B0627',
      ),
    ]);
    // Each card's button is keyed by its record.
    Future<void> archive(String id) async {
      await tapVisible(tester, find.byKey(ValueKey('archive-record-$id')));
      await tester.tap(find.text('Archive').last);
      await tester.pumpAndSettle();
    }

    await archive('screen-s1-2026-2027');
    await tapVisible(tester, find.text('Archived (1)'));
    await tapVisible(tester, find.text('Restore'));
    await archive('screen-s2-2026-2027');

    // Still on Records: Kristel's card, not the archived one.
    expect(find.text('Kristel Macutong'), findsOneWidget);
    expect(find.text('Ana Reyes'), findsNothing);
    expect(find.text('Archived (1)'), findsOneWidget);
  });

  test('only the Head archives screening records', () async {
    final state = AppState(firestoreService: store)
      ..currentUser = User(
        id: 'sv1',
        name: 'Sam Supervisor',
        email: 'sv@marsu.edu.ph',
        role: 'Supervisor',
      )
      ..screeningRecords = [_record()];
    expect(
      await state.setScreeningRecordArchived('screen-s1-2026-2027', true),
      'Only the Head can archive screening records.',
    );
    expect(store.archiveCalls, isEmpty);
    expect(state.screeningRecords.single.isArchived, isFalse);
  });

  testWidgets('searching while on Archived stays on Archived', (tester) async {
    await pumpRecords(tester, [
      _record(),
      _record(
        id: 'screen-s2-2026-2027',
        applicantId: 's2',
        fullName: 'Ana Reyes',
        studentNumber: '23B0627',
        archivedAt: '2026-12-01T00:00:00.000Z',
        archivedBy: 'John Lori',
      ),
    ]);
    await tapVisible(tester, find.text('Archived (1)'));
    expect(find.text('Ana Reyes'), findsOneWidget);

    // Kristel's record isn't archived: nothing found, still on Archived.
    await tester.enterText(find.byType(TextField).first, 'Kristel');
    await tester.pumpAndSettle();
    expect(find.text('No records found'), findsOneWidget);
    expect(find.text('Kristel Macutong'), findsNothing);
    expect(find.text('Archived (1)'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();
    expect(find.text('Ana Reyes'), findsOneWidget);
  });

  group('walk-in screenings', () {
    String idOf({
      String applicantId = '',
      String? applicationId = '',
      String? fallback,
    }) => ScreeningRecord.stableIdForApplicant(
      applicantId: applicantId,
      applicationId: applicationId,
      fallback: fallback,
      academicYear: '2026-2027',
    );

    test('each gets its own id, kept when saved again', () {
      final id = idOf();
      expect(id, matches(RegExp(r'^screen-\d+-2026-2027$')));
      expect(idOf(fallback: id), id);
      // One saved before this fix keeps the id it has.
      expect(idOf(fallback: 'screen--2026-2027'), 'screen--2026-2027');
      expect(idOf(fallback: 'legacy-1'), 'screen-legacy-1-2026-2027');
      // Applicants and applications are keyed as before.
      expect(
        idOf(applicantId: 's1', applicationId: 'app_1', fallback: 'x'),
        'screen-s1-2026-2027',
      );
      expect(
        idOf(applicationId: 'app_1', fallback: 'screen-x'),
        'screen-app_1-2026-2027',
      );
      expect(
        idOf(applicationId: null, fallback: 'old'),
        'screen-old-2026-2027',
      );
    });

    testWidgets('two walk-ins are two records', (tester) async {
      await pumpRecords(tester, []);
      Future<void> walkIn(String name, String studentId) async {
        await tapVisible(tester, find.text('New Applicant Screening'));
        await tester.enterText(
          find.widgetWithText(TextField, 'Full Name'),
          name,
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Student ID / Applicant #'),
          studentId,
        );
        // Typing scrolls the field into view once the frame settles: let it,
        // or it scrolls the Save button back out.
        await tester.pumpAndSettle();
        await tapVisible(tester, find.text('Save Assessment Record').first);
      }

      await walkIn('Juan Dela Cruz', '23B0001');
      // No Student ID: the duplicate clean-up leaves it alone.
      await walkIn('Maria Santos', '');

      expect(store.records, hasLength(2));
      expect(store.records.keys, everyElement(isNot('screen--2026-2027')));
      expect(
        store.records.values.map((r) => r.fullName),
        unorderedEquals(['Juan Dela Cruz', 'Maria Santos']),
      );
      expect(find.text('Screening Records (2)'), findsOneWidget);
      expect(find.text('Juan Dela Cruz'), findsOneWidget);
      expect(find.text('Maria Santos'), findsOneWidget);
    });

    testWidgets('a walk-in saved before the fix keeps its id when edited', (
      tester,
    ) async {
      await pumpRecords(tester, [
        _record(
          id: 'screen--2026-2027',
          applicantId: '',
          fullName: 'Walk In',
          studentNumber: '23B0002',
        ),
      ]);
      await tapVisible(tester, find.text('Review Sheet'));
      await tapVisible(tester, find.text('Save Assessment Record').first);

      expect(store.records.keys, ['screen--2026-2027']);
      expect(find.text('Screening Records (1)'), findsOneWidget);
    });

    testWidgets('a record with only an application is keyed by it', (
      tester,
    ) async {
      await pumpRecords(tester, [
        _record(
          id: 'old-app9',
          applicationId: 'app_9',
          applicantId: '',
          fullName: 'Ana Reyes',
          studentNumber: '23B0003',
        ),
      ]);
      await tapVisible(tester, find.text('Review Sheet'));
      await tapVisible(tester, find.text('Save Assessment Record').first);

      expect(store.records.keys, ['screen-app_9-2026-2027']);
      expect(store.records['screen-app_9-2026-2027']!.applicationId, 'app_9');
    });
  });

  test('archive fields are saved only when set', () {
    expect(_record().toJson().containsKey('archivedAt'), isFalse);
    expect(_record().toJson().containsKey('archivedBy'), isFalse);
    final archived = ScreeningRecord.fromJson(
      _record(archivedAt: '2026-12-01T00:00:00.000Z', archivedBy: 'H').toJson(),
    );
    expect(archived.isArchived, isTrue);
    expect(archived.archivedBy, 'H');
    expect(archived.copyWithMeta(clearArchive: true).isArchived, isFalse);
    expect(
      ScreeningRecord.fromJson({
        ..._record().toJson(),
        'archivedAt': '',
      }).isArchived,
      isFalse,
    );
  });
}
