import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/screens/accounts/applicant_screening_screen.dart';
import 'package:projectsais/services/firestore_service.dart';
import 'package:projectsais/theme/app_theme.dart';
import 'package:projectsais/utils/save_file.dart';

import 'support/account_writes.dart';

/// A Firestore whose ID counter a test can hold back.
class _Store extends FirestoreService with AccountWrites {
  Completer<void>? gate;

  @override
  Future<String> allocateSaId(String userId, {int? seedMax}) async {
    await gate?.future;
    return super.allocateSaId(userId, seedMax: seedMax ?? 0);
  }
}

final _head = User(
  id: 'h1',
  name: 'John Lori',
  email: 'head@marsu.edu.ph',
  role: 'Head',
);

User _assistant(int n, {bool withId = true}) => User(
  id: 's$n',
  name: 'Student $n',
  email: 'student$n@gmail.com',
  role: 'Student Assistant',
  saId: withId ? 'SA 0${n + 50}' : null,
);

Application _approved(User user) => Application(
  id: 'app_${user.id}',
  announcementId: 'ann1',
  announcementTitle: 'Hiring',
  applicantId: user.id,
  applicantName: user.name,
  appliedAt: '2026-09-01T00:00:00.000',
  status: 'Approved',
);

void main() {
  late _Store store;
  final onError = FlutterError.onError;

  setUp(() => store = _Store());

  Future<void> pumpPage(
    WidgetTester tester,
    List<User> assistants, {
    double width = 1440,
    List<Application> extraApplications = const [],
  }) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    // The test font draws every glyph as a full square, so some rows
    // overflow here though they fit in the app.
    addTearDown(() => FlutterError.onError = onError);
    FlutterError.onError = (details) =>
        details.exceptionAsString().contains('overflowed')
        ? null
        : onError?.call(details);
    for (final user in assistants) {
      store.profiles[user.id] = user;
    }
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>(
        create: (_) => AppState(firestoreService: store)
          ..currentUser = _head
          ..users = [_head, ...assistants]
          ..applications = [
            for (final u in assistants) _approved(u),
            ...extraApplications,
          ],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(body: ApplicantScreeningScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final dialogTitle = find.text('Generate Endorsement Summary');

  TextField field(WidgetTester tester, String label) => tester.widget<TextField>(
    find.widgetWithText(TextField, label),
  );

  testWidgets('opens the letter form for 17 approved students', (tester) async {
    await pumpPage(tester, [for (var i = 1; i <= 17; i++) _assistant(i)]);

    await tester.tap(find.text('Endorsement Summary'));
    await tester.pumpAndSettle();

    expect(dialogTitle, findsOneWidget);
    expect(find.text('Approved Student Assistants (17)'), findsOneWidget);
  });

  testWidgets('shows it is preparing while IDs are being given out', (
    tester,
  ) async {
    store.gate = Completer<void>();
    await pumpPage(tester, [_assistant(1), _assistant(2, withId: false)]);

    await tester.tap(find.text('Endorsement Summary'));
    await tester.pump();

    expect(find.text('Preparing…'), findsOneWidget);
    expect(find.text('Endorsement Summary'), findsNothing);
    expect(dialogTitle, findsNothing);

    store.gate!.complete();
    await tester.pumpAndSettle();

    expect(dialogTitle, findsOneWidget);
    expect(find.text('SA 001'), findsOneWidget);
    expect(find.text('SA 051'), findsOneWidget); // the one it already held
  });

  testWidgets('says so when an ID cannot be given', (tester) async {
    await pumpPage(tester, [_assistant(1, withId: false)]);
    store.failAccountWrites = true;

    await tester.tap(find.text('Endorsement Summary'));
    await tester.pumpAndSettle();

    expect(dialogTitle, findsNothing);
    expect(
      find.textContaining('Could not prepare the Endorsement Summary'),
      findsOneWidget,
    );
    // The button is back for another try.
    expect(find.text('Endorsement Summary'), findsOneWidget);
    expect(find.text('Preparing…'), findsNothing);
  });

  testWidgets('leaves off an applicant whose account is gone', (tester) async {
    final stranger = User(
      id: 'gone',
      name: 'Missing Person',
      email: 'gone@gmail.com',
      role: 'Student Assistant',
    );
    await pumpPage(
      tester,
      [_assistant(1)],
      extraApplications: [_approved(stranger)],
    );

    await tester.tap(find.text('Endorsement Summary'));
    await tester.pumpAndSettle();

    // The letter opens without them, and says so.
    expect(dialogTitle, findsOneWidget);
    expect(find.text('Approved Student Assistants (1)'), findsOneWidget);
    expect(
      find.textContaining('Left off the letter, no account found: Missing Person'),
      findsOneWidget,
    );
  });

  testWidgets('with nobody approved it says so', (tester) async {
    await pumpPage(tester, const []);

    await tester.tap(find.text('Endorsement Summary'));
    await tester.pumpAndSettle();

    expect(find.text('No approved applicants to endorse yet.'), findsOneWidget);
  });

  testWidgets('Generate & Download waits, then reports a failure in the form', (
    tester,
  ) async {
    // Saving waits until the test lets it fail.
    final saving = Completer<SaveOutcome>();
    var asked = false;
    debugFileSaver = (name, bytes) {
      asked = true;
      return saving.future;
    };
    addTearDown(() => debugFileSaver = null);
    await pumpPage(tester, [_assistant(1)]);
    await tester.tap(find.text('Endorsement Summary'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Campus Director Name'),
      'DIRECTOR NAME',
    );

    await tester.tap(find.text('Generate & Download'));
    await tester.pump();
    expect(find.text('Generating…'), findsOneWidget);

    // The letter is drawn for real, then handed to the saving step.
    for (var i = 0; i < 50 && !asked; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    expect(asked, isTrue);
    expect(find.text('Generating…'), findsOneWidget);

    // Saving it fails, which is the failure shown.
    saving.completeError(Exception('disk full'));
    await tester.pumpAndSettle();

    expect(find.text('Generate & Download'), findsOneWidget);
    // Past the document: it failed saving the file.
    expect(
      find.textContaining('Could not generate document: Exception: disk full'),
      findsOneWidget,
    );
    expect(dialogTitle, findsOneWidget);
    // The letter was made before saving it failed: the names are kept.
    expect(store.signatories?.campusDirectorName, 'DIRECTOR NAME');
    expect(store.signatories?.vpName, EndorsementSignatories.defaultVpName);
  });

  testWidgets('Generate & Download saves the PDF and closes the form', (
    tester,
  ) async {
    String? saved;
    debugFileSaver = (name, bytes) async {
      saved = name;
      return SaveOutcome.downloaded;
    };
    addTearDown(() => debugFileSaver = null);
    await pumpPage(tester, [_assistant(1)]);
    await tester.tap(find.text('Endorsement Summary'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Campus Director Name'),
      'DIRECTOR NAME',
    );

    await tester.tap(find.text('Generate & Download'));
    for (var i = 0; i < 50 && saved == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(saved, endsWith('.pdf'));
    expect(find.text('Generated $saved'), findsOneWidget);
    expect(dialogTitle, findsNothing);
  });

  testWidgets('starts with the usual officials and the current term', (
    tester,
  ) async {
    await pumpPage(tester, [_assistant(1)]);
    await tester.tap(find.text('Endorsement Summary'));
    await tester.pumpAndSettle();

    expect(
      field(tester, 'VP Name').controller!.text,
      'MARVIN P. PLATA, MAN, RN, RM',
    );
    expect(field(tester, 'VP surname in "Dear VP …"').controller!.text, 'Plata');
    expect(
      field(tester, 'Head, Student Welfare Services').controller!.text,
      'EMELITA R. RODELAS, RGC',
    );
    expect(
      field(tester, 'Prepared By (Title)').controller!.text,
      'Head, Student Assistantship',
    );
    expect(field(tester, 'Semester').controller!.text, isNotEmpty);
    final period = field(
      tester,
      'Effective Period (e.g. "January 5, 2026, to April 30, 2026")',
    ).controller!.text;
    expect(period, contains(', to '));
  });

  testWidgets('remembers the names typed last time', (tester) async {
    store.signatories = const EndorsementSignatories(
      vpName: 'JUAN DELA CRUZ, PHD',
      campusDirectorName: 'MARIA SANTOS',
      headSwsName: 'PEDRO REYES',
      preparedByTitle: 'Head, Student Assistantship',
    );
    await pumpPage(tester, [_assistant(1)]);
    await tester.tap(find.text('Endorsement Summary'));
    await tester.pumpAndSettle();

    expect(field(tester, 'VP Name').controller!.text, 'JUAN DELA CRUZ, PHD');
    expect(field(tester, 'VP surname in "Dear VP …"').controller!.text, 'Cruz');
    expect(
      field(tester, 'Campus Director Name').controller!.text,
      'MARIA SANTOS',
    );
    expect(
      field(tester, 'Head, Student Welfare Services').controller!.text,
      'PEDRO REYES',
    );
  });

  testWidgets('a new VP name brings its surname; a typed one is kept', (
    tester,
  ) async {
    store.signatories = const EndorsementSignatories(
      vpName: 'JUAN DELA CRUZ, PHD',
      vpSurname: 'Dela Cruz',
    );
    await pumpPage(tester, [_assistant(1)]);
    await tester.tap(find.text('Endorsement Summary'));
    await tester.pumpAndSettle();
    final surname = find.widgetWithText(TextField, 'VP surname in "Dear VP …"');
    expect(field(tester, 'VP surname in "Dear VP …"').controller!.text, 'Dela Cruz');

    // A typed surname stays when the name is retyped...
    await tester.enterText(
      find.widgetWithText(TextField, 'VP Name'),
      'JUAN DELA CRUZ, PHD, EDD',
    );
    expect(field(tester, 'VP surname in "Dear VP …"').controller!.text, 'Dela Cruz');

    // ...and one taken from the name follows a new name.
    await tester.enterText(surname, 'Cruz');
    await tester.enterText(
      find.widgetWithText(TextField, 'VP Name'),
      'ANA B. REYES, PHD',
    );
    expect(field(tester, 'VP surname in "Dear VP …"').controller!.text, 'Reyes');
  });

  testWidgets('will not make a letter with a blank official', (tester) async {
    await pumpPage(tester, [_assistant(1)]);
    await tester.tap(find.text('Endorsement Summary'));
    await tester.pumpAndSettle();

    // The Campus Director starts blank.
    await tester.tap(find.text('Generate & Download'));
    await tester.pumpAndSettle();

    expect(find.text('Fill in: Campus Director Name.'), findsOneWidget);
    expect(find.text('Generating…'), findsNothing);
    expect(store.signatories, isNull);
    expect(dialogTitle, findsOneWidget);
  });

  test('the "Dear VP" surname comes from the name before its titles', () {
    expect(
      EndorsementSignatories.surnameOf('MARVIN P. PLATA, MAN, RN, RM'),
      'Plata',
    );
    expect(EndorsementSignatories.surnameOf('Ana Reyes'), 'Reyes');
    expect(EndorsementSignatories.surnameOf(''), '');
  });
}
