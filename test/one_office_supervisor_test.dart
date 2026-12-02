// A supervisor heads one office: the Head can't put them on a second one,
// a request can't make them head another, and older doubles are shown to
// the Head and to the supervisor's QR picker.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/screens/accounts/offices_screen.dart';
import 'package:projectsais/screens/supervisor/sv_announcements_screen.dart';
import 'package:projectsais/services/firestore_service.dart';
import 'package:projectsais/theme/app_theme.dart';
import 'package:provider/provider.dart';

import 'support/account_writes.dart';

class _Store extends FirestoreService with AccountWrites {
  final announcementWrites = <String, Map<String, dynamic>>{};
  final savedOffices = <Office>[];

  @override
  Future<void> setOffice(Office office) async {
    savedOffices.add(office);
    officeDocs[office.id] = office;
  }

  @override
  Future<void> updateAnnouncement(String id, Map<String, dynamic> data) async =>
      announcementWrites[id] = data;

  @override
  Future<void> approveAnnouncementWithOffice(
    String id,
    Map<String, dynamic> data,
    Office office,
  ) async {
    announcementWrites[id] = data;
    savedOffices.add(office);
  }

  @override
  Future<Map<String, String>> getOfficeAssignments() async =>
      Map.of(assignmentDocs);

  @override
  Future<void> writeOfficeAssignments(Map<String, String?> changes) async {}

  @override
  Future<void> addNotification(Map<String, dynamic> payload) async {}

  @override
  Future<DocumentReference> addAnnouncement({
    required String title,
    required String body,
    Map<String, dynamic>? extra,
    String? id,
  }) async => throw UnimplementedError();
}

final _head = User(
  id: 'head1',
  name: 'Helen Head',
  email: 'head@example.com',
  role: 'Head',
);
final _sid = User(
  id: 'sid',
  name: 'Sid Supervisor',
  email: 'sid@example.com',
  role: 'Supervisor',
);
final _tess = User(
  id: 'tess',
  name: 'Tess Supervisor',
  email: 'tess@example.com',
  role: 'Supervisor',
);

const _library = Office(
  id: 'lib',
  name: 'Library',
  code: 'LIB',
  headIds: ['sid'],
  headNames: ['Sid Supervisor'],
);
const _clinic = Office(
  id: 'cln',
  name: 'Clinic',
  code: 'CLN',
  headIds: ['tess'],
  headNames: ['Tess Supervisor'],
);

Announcement _request({String? officeId, String? officeName}) => Announcement(
  id: 'req1',
  title: 'Office Aide',
  body: 'Help with records.',
  postedBy: _sid.name,
  postedByRole: 'Supervisor',
  postedById: _sid.id,
  postedAt: '10/1/2026',
  slots: '1',
  officeId: officeId,
  officeName: officeName,
  approvalStatus: 'Pending',
  isOpen: false,
);

void main() {
  late _Store store;
  late AppState state;

  setUp(() {
    store = _Store()
      ..officeDocs['lib'] = _library
      ..officeDocs['cln'] = _clinic;
    state = AppState(firestoreService: store)
      ..currentUser = _head
      ..users = [_head, _sid, _tess]
      ..offices = [_library, _clinic];
  });

  group('which office a supervisor heads', () {
    test('another office by id, active or not', () {
      expect(state.otherOfficeOfSupervisor('sid')?.id, 'lib');
      expect(
        state.otherOfficeOfSupervisor('sid', exceptOfficeId: 'lib'),
        isNull,
      );
      state.offices = [_library.copyWith(isActive: false), _clinic];
      expect(
        state.otherOfficeOfSupervisor('sid', exceptOfficeId: 'x')?.id,
        'lib',
      );
      expect(state.otherOfficeOfSupervisor(''), isNull);
    });

    test('a name-only entry blocks nobody', () {
      state.offices = [
        const Office(
          id: 'old',
          name: 'Old Office',
          code: 'OLD',
          headIds: [''],
          headNames: ['Sid Supervisor'],
        ),
      ];
      expect(state.otherOfficeOfSupervisor('sid'), isNull);
    });

    test('supervisors already on several offices are listed', () {
      expect(state.supervisorsOnSeveralOffices, isEmpty);
      state.offices = [
        _library,
        _clinic.copyWith(headIds: ['tess', 'sid']),
      ];
      final entry = state.supervisorsOnSeveralOffices.single;
      expect(entry.supervisor.id, 'sid');
      expect(entry.offices.map((o) => o.name), ['Library', 'Clinic']);
    });
  });

  group('saving an office', () {
    test('refuses a supervisor added from another office', () async {
      final problem = await state.saveOffice(
        _clinic.copyWith(
          headIds: ['tess', 'sid'],
          headNames: ['Tess Supervisor', 'Sid Supervisor'],
        ),
        basedOn: _clinic,
      );
      expect(
        problem,
        'Sid Supervisor already supervises Library. A supervisor heads one '
        'office: remove them there first.',
      );
      expect(store.officeDocs['cln']!.headIds, ['tess']);
    });

    test('refuses a new office for a supervisor who has one', () async {
      final problem = await state.saveOffice(
        const Office(
          id: 'new',
          name: 'Registrar',
          code: 'REG',
          headIds: ['sid'],
          headNames: ['Sid Supervisor'],
        ),
      );
      expect(problem, contains('already supervises Library'));
      expect(store.savedOffices, isEmpty);
    });

    test('an office holding an older double can still be renamed', () async {
      final double = _clinic.copyWith(
        headIds: ['tess', 'sid'],
        headNames: ['Tess Supervisor', 'Sid Supervisor'],
      );
      store.officeDocs['cln'] = double;
      state.offices = [_library, double];
      final problem = await state.saveOffice(
        double.copyWith(name: 'Health Clinic'),
        basedOn: double,
      );
      expect(problem, isNull);
      expect(store.officeDocs['cln']!.name, 'Health Clinic');
    });
  });

  group('approving a request', () {
    test('a new office for a supervisor who has one is refused', () async {
      final request = _request(officeName: 'Registrar');
      state.announcements = [request];
      final plan = state.officePlanFor(request)!;
      expect(plan.createsOffice, isTrue);
      expect(plan.supervisesElsewhere?.id, 'lib');
      expect(
        plan.problem(_sid.name),
        'Sid Supervisor already supervises Library: a supervisor heads one '
        'office. Reject this request, or remove them from Library first.',
      );
      expect(await state.approveAnnouncement('req1'), isFalse);
      expect(store.announcementWrites, isEmpty);
      expect(store.savedOffices, isEmpty);
    });

    test('someone else\'s office by name is refused too', () {
      final plan = state.officePlanFor(_request(officeName: 'clinic'))!;
      expect(plan.addsSupervisor, isTrue);
      expect(plan.supervisesElsewhere?.id, 'lib');
    });

    test('their own office is fine', () async {
      final request = _request(officeId: 'lib', officeName: 'Library');
      state.announcements = [request];
      final plan = state.officePlanFor(request)!;
      expect(plan.supervisesElsewhere, isNull);
      expect(await state.approveAnnouncement('req1'), isTrue);
    });

    test('a supervisor with no office may have one created', () {
      state.offices = [_clinic];
      final plan = state.officePlanFor(_request(officeName: 'Registrar'))!;
      expect(plan.supervisesElsewhere, isNull);
    });
  });

  group('linking a name-only supervisor', () {
    const oldOffice = Office(
      id: 'old',
      name: 'Old Office',
      code: 'OLD',
      headIds: [''],
      headNames: ['Sid Supervisor'],
    );

    test('is not offered when they head another office', () {
      state.offices = [_library, oldOffice];
      final person = state.unlinkedOfficePeople.single;
      expect(person.isSupervisor, isTrue);
      expect(person.match, isNull);
    });

    test('is refused when they head another office', () async {
      store.officeDocs['old'] = oldOffice;
      state.offices = [_library, oldOffice];
      final linked = await state.linkOfficePerson(
        UnlinkedOfficePerson(
          office: oldOffice,
          isSupervisor: true,
          name: 'Sid Supervisor',
          match: _sid,
        ),
      );
      expect(linked, isFalse);
      expect(store.officeDocs['old']!.headIds, ['']);
    });

    test('is offered when it is their only office', () {
      state.offices = [oldOffice];
      expect(state.unlinkedOfficePeople.single.match?.id, 'sid');
    });
  });

  testWidgets('the Offices form locks a supervisor of another office', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(body: OfficesScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Edit office').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Office heads (Supervisors)'));
    await tester.pumpAndSettle();

    final locked = find.text('Sid Supervisor · Library');
    expect(locked, findsOneWidget);
    await tester.ensureVisible(locked);
    await tester.tap(locked);
    await tester.pumpAndSettle();
    // No confirm dialog: the form says why instead.
    expect(find.text('Assign Office Supervisor'), findsNothing);
    expect(
      find.textContaining('Sid Supervisor already supervises Library.'),
      findsOneWidget,
    );
  });

  testWidgets('a supervisor only on an inactive office asks for that one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>(
        create: (_) => AppState(firestoreService: _Store())
          ..currentUser = _sid
          ..users = [_head, _sid]
          ..offices = [_library.copyWith(isActive: false)],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(body: SvAnnouncementsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Request'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputDecorator, 'Library'), findsOneWidget);
    expect(find.text('New Office Name'), findsNothing);
  });

  testWidgets('the Head sees supervisors on several offices', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SupervisorsOnSeveralOfficesCallout(
            entries: [
              (supervisor: _sid, offices: [_library, _clinic]),
            ],
          ),
        ),
      ),
    );
    expect(
      find.text('Sid Supervisor is on 2 offices: Library, Clinic.'),
      findsOneWidget,
    );
  });

  testWidgets('a supervisor\'s request shows their one office, read-only', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>(
        create: (_) => AppState(firestoreService: _Store())
          ..currentUser = _sid
          ..users = [_head, _sid]
          ..offices = const [_library],
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(body: SvAnnouncementsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Request'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(InputDecorator, 'Library'), findsOneWidget);
    expect(find.text('Add a new office'), findsNothing);
    expect(find.text('New Office Name'), findsNothing);
  });
}
