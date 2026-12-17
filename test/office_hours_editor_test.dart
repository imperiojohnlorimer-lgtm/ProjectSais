import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/services/firestore_service.dart';
import 'package:projectsais/widgets/office_hours_editor.dart';

import 'support/account_writes.dart';

class _Store extends FirestoreService with AccountWrites {
  final saved = <OfficeHours>[];
  final deleted = <String>[];
  final notes = <Map<String, dynamic>>[];

  @override
  Future<void> saveOfficeHours(
    OfficeHours hours, {
    required String byId,
    required String byName,
    required String byRole,
  }) async => saved.add(hours);

  @override
  Future<void> deleteOfficeHours(String id) async => deleted.add(id);

  @override
  Future<void> addNotification(Map<String, dynamic> payload) async =>
      notes.add(payload);

  @override
  Future<OwnerSchedule> getOwnerSchedule(String ownerId) async =>
      const OwnerSchedule();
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
const _clinic = Office(
  id: 'cln',
  name: 'Clinic',
  code: 'CLN',
  headIds: ['someone'],
  headNames: ['Someone Else'],
);

void main() {
  late _Store store;
  late AppState state;

  setUp(() {
    store = _Store();
    state = AppState(firestoreService: store)
      ..currentUser = _sid
      ..users = [_head, _sid, _ana]
      ..offices = [_library, _clinic];
  });

  Future<void> openEditor(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1000, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showOfficeHoursEditor(context, _library),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> pickMode(WidgetTester tester, int dayIndex, String mode) async {
    final mode0 = find.byKey(ValueKey('day$dayIndex-mode'));
    await tester.scrollUntilVisible(
      mode0,
      150,
      scrollable: find
          .descendant(
            of: find.byType(OfficeHoursEditor),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.pumpAndSettle();
    await tester.tap(mode0);
    await tester.pumpAndSettle();
    await tester.tap(find.text(mode).last);
    await tester.pumpAndSettle();
  }

  Future<void> saveAndConfirm(WidgetTester tester) async {
    await tester.tap(find.text('Save hours'));
    await tester.pumpAndSettle();
    expect(find.text('Save these hours?'), findsOneWidget);
    await tester.tap(find.widgetWithText(ElevatedButton, 'Save'));
    await tester.pumpAndSettle();
  }

  test('only the Head and the office\'s own Supervisor may edit', () {
    expect(state.mayEditHours(_library), isTrue);
    expect(state.mayEditHours(_clinic), isFalse);
    state.currentUser = _head;
    expect(state.mayEditHours(_clinic), isTrue);
    state.currentUser = _ana;
    expect(state.mayEditHours(_library), isFalse);
  });

  testWidgets('saves the office hours for every day and tells the people', (
    tester,
  ) async {
    await openEditor(tester);
    expect(find.text('Office hours'), findsWidgets);
    await pickMode(tester, 5, 'Day off');
    await pickMode(tester, 6, 'Day off');
    await saveAndConfirm(tester);

    expect(store.saved, hasLength(1));
    final hours = store.saved.single;
    expect(hours.id, 'lib');
    expect(hours.days.keys.toList()..sort(), [1, 2, 3, 4, 5, 6, 7]);
    expect(hours.blocksOn(1), defaultHoursBlocks);
    expect(hours.blocksOn(6), isEmpty);
    expect(hours.blocksOn(7), isEmpty);
    // The editor closed and the app holds the new hours.
    expect(find.text('Save hours'), findsNothing);
    expect(state.hoursOfOffice('lib')?.blocksOn(6), isEmpty);
    await tester.pumpAndSettle();
    final told = store.notes.map((n) => n['userId']).toSet();
    expect(told, containsAll(['ana', 'head1']));
    expect(told, isNot(contains('sid')));
  });

  testWidgets("an assistant's own hours keep only the days set", (
    tester,
  ) async {
    await openEditor(tester);
    await tester.tap(find.byKey(const ValueKey('whose-hours')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Reyes').last);
    await tester.pumpAndSettle();
    await pickMode(tester, 0, 'One stretch');
    await saveAndConfirm(tester);

    final hours = store.saved.single;
    expect(hours.id, 'lib__ana');
    expect(hours.days.keys, [1]);
    expect(hours.blocksOn(1), hasLength(1));
    expect(state.hoursFor('ana', 1).source, 'own');
    expect(state.hoursFor('ana', 2).source, 'default');
  });

  testWidgets('refuses stretches too close together', (tester) async {
    state.officeHours = [
      OfficeHours(
        officeId: 'lib',
        days: {for (var d = 1; d <= 7; d++) d: defaultHoursBlocks},
      ),
    ];
    // Saving straight through the state refuses a 10-minute gap.
    final problem = await state.saveOfficeHours(_library, {
      for (var d = 1; d <= 7; d++)
        d: const [HoursBlock(450, 720), HoursBlock(730, 1000)],
    });
    expect(problem, contains('30 minutes'));
    expect(store.saved, isEmpty);
  });
}
