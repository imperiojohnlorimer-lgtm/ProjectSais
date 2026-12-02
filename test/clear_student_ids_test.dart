import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/services/firestore_service.dart';
import 'package:projectsais/theme/app_theme.dart';
import 'package:projectsais/widgets/clear_student_ids_dialog.dart';

import 'support/account_writes.dart';

/// The Admin clears Student IDs the Head never checked: the dialog lists
/// them all ticked, and only the ticked ones are cleared.
class _Store extends FirestoreService with AccountWrites {
  /// Runs while the save is under way, as a live roster delivering the
  /// cleared profiles before the save returns.
  void Function()? duringClear;

  @override
  Future<void> clearStudentIds(List<String> uids) async {
    await super.clearStudentIds(uids);
    duringClear?.call();
  }
}

final _admin = User(
  id: 'a1',
  name: 'Ada Admin',
  email: 'a@x.ph',
  role: 'Admin',
);
final _checked = User(
  id: 's1',
  name: 'Carla Checked',
  email: 'c@x.ph',
  role: 'Student Assistant',
  studentId: '23B0001',
  studentIdVerifiedAt: '2026-11-25T00:00:00.000Z',
);
final _student = User(
  id: 's2',
  name: 'Ben Student',
  email: 'b@x.ph',
  role: 'Student',
  studentId: '23B0002',
);
final _assistant = User(
  id: 's3',
  name: 'Ana Assistant',
  email: 'n@x.ph',
  role: 'Student Assistant',
  studentId: '23B0003',
);
final _deleted = User(
  id: 's4',
  name: 'Gone Student',
  email: 'g@x.ph',
  role: 'Student',
  studentId: '23B0004',
  isDeleted: true,
);
final _noId = User(id: 's5', name: 'No Id', email: 'x@x.ph', role: 'Student');

AppState _state(_Store store) => AppState(firestoreService: store)
  ..currentUser = _admin
  ..users = [_admin, _checked, _student, _assistant, _deleted, _noId];

void main() {
  test('lists live accounts with an unchecked Student ID, by name', () {
    final state = _state(_Store());
    expect(state.unverifiedStudentIdAccounts.map((u) => u.id), ['s3', 's2']);
  });

  test(
    'clears only the accounts asked for that are still unverified',
    () async {
      final store = _Store();
      final state = _state(store);
      final problem = await state.clearUnverifiedStudentIds(['s2', 's1', 's4']);
      expect(problem, isNull);
      expect(store.clearedStudentIds, ['s2']);
      // Freed at once, so the ID can be used again straight away.
      expect(store.releasedStudentIds, [(key: '23B0002', holder: 's2')]);
      final ben = state.users.firstWhere((u) => u.id == 's2');
      expect(ben.studentId, isNull);
      expect(state.users.firstWhere((u) => u.id == 's1').studentId, '23B0001');
      expect(state.unverifiedStudentIdAccounts.map((u) => u.id), ['s3']);
    },
  );

  test(
    'frees the IDs even when the roster updates before the save returns',
    () async {
      final store = _Store();
      final state = _state(store);
      store.duringClear = () => state.users = [
        for (final u in state.users)
          u.id == 's2' ? u.copyWith(clearStudentId: true) : u,
      ];
      await state.clearUnverifiedStudentIds(['s2']);
      expect(store.releasedStudentIds, [(key: '23B0002', holder: 's2')]);
    },
  );

  test('a refused save changes nothing and says so', () async {
    final store = _Store()..failAccountWrites = true;
    final state = _state(store);
    final problem = await state.clearUnverifiedStudentIds(['s2']);
    expect(problem, contains('Could not clear the Student IDs'));
    expect(state.users.firstWhere((u) => u.id == 's2').studentId, '23B0002');
  });

  testWidgets('the dialog starts all ticked and clears what stays ticked', (
    tester,
  ) async {
    final store = _Store();
    final state = _state(store);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>.value(
        value: state,
        child: MaterialApp(
          theme: AppTheme.theme,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showClearStudentIdsDialog(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Select all (2)'), findsOneWidget);
    expect(find.text('23B0003 • Student Assistant'), findsOneWidget);
    expect(find.text('23B0002 • Student'), findsOneWidget);
    expect(find.text('Clear 2 IDs'), findsOneWidget);

    // Keep the Student Assistant's.
    await tester.tap(find.text('Ana Assistant'));
    await tester.pump();
    expect(find.text('Clear 1 ID'), findsOneWidget);

    await tester.tap(find.text('Clear 1 ID'));
    await tester.pumpAndSettle();

    expect(store.clearedStudentIds, ['s2']);
    expect(find.text('Cleared 1 Student ID.'), findsOneWidget);
    expect(find.text('Clear unverified Student IDs'), findsNothing);
  });
}
