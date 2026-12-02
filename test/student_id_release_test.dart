// Deleting an account gives its Student ID up, so the real owner can
// register and apply with it again.
import 'package:flutter_test/flutter_test.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/services/firestore_service.dart';

import 'support/account_writes.dart';

class _Store extends FirestoreService with AccountWrites {
  /// studentIds: Student ID → account id.
  final claims = <String, String>{};

  @override
  Future<bool> releaseStudentIdOf(String key, String holder) async {
    await super.releaseStudentIdOf(key, holder);
    if (claims[key] != holder) return false;
    claims.remove(key);
    return true;
  }

  @override
  Future<String?> studentIdHolder(String key) async => claims[key];
}

final _admin = User(
  id: 'a1',
  name: 'Ada Admin',
  email: 'a@x.ph',
  role: 'Admin',
);
final _old = User(
  id: 'old',
  name: 'Test Student',
  email: 'test@x.ph',
  role: 'Student',
  studentId: '23B0626',
  studentIdVerifiedAt: '2026-11-25T00:00:00.000Z',
  studentIdVerifiedBy: 'Helen Head',
);

void main() {
  late _Store store;
  late AppState state;

  setUp(() {
    store = _Store()
      ..profiles['old'] = _old
      ..claims['23B0626'] = 'old';
    state = AppState(firestoreService: store)
      ..currentUser = _admin
      ..users = [_admin, _old];
  });

  test('deleting an account frees its Student ID', () async {
    expect(await state.deleteManagedUser('old'), isTrue);

    final write = store.profileFieldWrites.single;
    expect(write.fields['deleted'], isTrue);
    for (final field in [
      'studentId',
      'studentIdVerifiedAt',
      'studentIdVerifiedBy',
    ]) {
      expect(write.fields[field], isA<Object>(), reason: field);
    }
    expect(store.claims, isEmpty);

    // A new account may now apply with it.
    state.currentUser = User(
      id: 'new',
      name: 'Test Student',
      email: 'test2@x.ph',
      role: 'Student',
    );
    expect(await state.studentIdTakenByAnother('23B0626'), isFalse);
  });

  test('a reservation that moved to another account is left alone', () async {
    store.claims['23B0626'] = 'someone';
    expect(await state.deleteManagedUser('old'), isTrue);
    expect(store.claims, {'23B0626': 'someone'});
  });

  test('a deleted account and its application clash with nobody', () async {
    await state.deleteManagedUser('old');
    state.applications = [
      Application(
        id: 'app_old_2026-2027',
        announcementId: 'ann1',
        announcementTitle: Application.generalTitle,
        applicantId: 'old',
        applicantName: 'Test Student',
        appliedAt: '2026-10-01T00:00:00Z',
        studentNumber: '23B0626',
      ),
    ];
    final fresh = Application(
      id: 'app_new_2026-2027',
      announcementId: 'ann1',
      announcementTitle: Application.generalTitle,
      applicantId: 'new',
      applicantName: 'Test Student',
      appliedAt: '2026-12-02T00:00:00Z',
      studentNumber: '23B0626',
    );
    expect(state.studentIdClashFor(fresh), isNull);
  });

  test('a failed delete keeps the ID reserved', () async {
    store.failAccountWrites = true;
    expect(await state.deleteManagedUser('old'), isFalse);
    expect(store.claims, {'23B0626': 'old'});
  });
}
