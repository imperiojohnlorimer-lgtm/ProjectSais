import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/screens/app_shell.dart';
import 'package:projectsais/screens/student_portal/student_portal_shell.dart';
import 'package:projectsais/services/firestore_service.dart';
import 'package:projectsais/theme/app_theme.dart';
import 'package:projectsais/tour/tour_host.dart';
import 'package:projectsais/tour/tour_overlay.dart';
import 'package:projectsais/tour/tour_steps.dart';
import 'package:projectsais/tour/tour_targets.dart';

import 'support/account_writes.dart';
import 'support/fake_connectivity.dart';

/// The first-time tour: who gets it, what it points at, what it saves.

class _Store extends FirestoreService with AccountWrites {
  final saved = <User>[];

  /// While set, a field write never answers (a dropped connection, where
  /// Firestore keeps the write and waits).
  bool hang = false;

  @override
  Future<void> updateUserFields(String id, Map<String, dynamic> fields) =>
      hang ? Completer<void>().future : super.updateUserFields(id, fields);

  @override
  Future<void> setUserProfile(User user) async => saved.add(user);
}

const _roles = ['Admin', 'Head', 'Supervisor', 'Student Assistant', 'Student'];

const _made = '2026-11-30T01:02:03.000Z';

User _user(String role, {String? createdAt = _made, String? tourDoneAt}) =>
    User(
      id: 'u1',
      name: 'Sam Santos',
      email: 'sam@marsu.edu.ph',
      role: role,
      createdAt: createdAt,
      tourDoneAt: tourDoneAt,
    );

AppState _state(User user, {_Store? store, FakeConnectivity? connection}) {
  final s = store ?? _Store();
  s.profiles[user.id] = user;
  return AppState(
      firestoreService: s,
      connectivity: connection ?? FakeConnectivity(),
    )
    ..currentUser = user
    ..users = [user];
}

/// Shows [state]'s shell at [width] px (see [_shellTest]).
Future<void> _pumpShell(
  WidgetTester tester,
  AppState state, {
  double width = 1400,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider<AppState>.value(
      value: state,
      child: MaterialApp(
        theme: AppTheme.theme,
        home: state.role == 'Student'
            ? const StudentPortalShell()
            : const AppShell(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

/// A widget test whose shell may overflow under the test font, which draws
/// every glyph as a full square: those are ignored, anything else thrown
/// fails it afterwards.
void _shellTest(String name, Future<void> Function(WidgetTester) body) {
  testWidgets(name, (tester) async {
    final problems = <String>[];
    final original = FlutterError.onError;
    FlutterError.onError = (details) {
      final message = details.exceptionAsString();
      if (!message.contains('overflowed')) {
        problems.add(message.split('\n').first);
      }
    };
    try {
      await body(tester);
    } finally {
      FlutterError.onError = original;
    }
    expect(problems, isEmpty);
  });
}

/// Text inside the tour's own bubble (a page has the same words on it).
Finder _inTour(String text) =>
    find.descendant(of: find.byType(TourOverlay), matching: find.text(text));

void main() {
  group('the steps', () {
    test('every role has a tour that starts and ends in the same way', () {
      for (final role in _roles) {
        for (final phone in [false, true]) {
          final steps = tourStepsFor(role, isPhone: phone);
          expect(steps.length, inInclusiveRange(3, 7), reason: '$role $phone');
          expect(steps.first.target, isNull, reason: 'a welcome in the middle');
          for (final step in steps) {
            expect(step.title.trim(), isNotEmpty);
            expect(step.body.trim(), isNotEmpty);
          }
        }
      }
    });

    test(
      'a phone is shown the menu button, not sidebar items it has not got',
      () {
        for (final role in [
          'Admin',
          'Head',
          'Supervisor',
          'Student Assistant',
        ]) {
          final targets = tourTargetsFor(role, isPhone: true);
          expect(targets, contains(TourIds.menu), reason: role);
          expect(
            targets.any((t) => t.startsWith('nav:')),
            isFalse,
            reason: role,
          );
          expect(targets, isNot(contains(TourIds.help)), reason: role);
        }
        // A Student's phone has a bottom bar, which is always there.
        expect(
          tourTargetsFor('Student', isPhone: true),
          containsAll([TourIds.nav('announcements'), TourIds.nav('profile')]),
        );
      },
    );

    test('a computer points at the sidebar and ends on Help', () {
      for (final role in _roles) {
        final steps = tourStepsFor(role, isPhone: false);
        expect(steps.last.target, TourIds.help, reason: role);
        expect(
          tourTargetsFor(role, isPhone: false).any((t) => t.startsWith('nav:')),
          isTrue,
          reason: role,
        );
      }
    });
  });

  group('the profile fields', () {
    test(
      'are left out until they exist, so an older profile saves as it was',
      () {
        final old = _user('Student', createdAt: null);
        expect(old.toJson().containsKey('createdAt'), isFalse);
        expect(old.toJson().containsKey('tourDoneAt'), isFalse);
        final now = _user('Student', tourDoneAt: '2026-11-30T02:00:00.000Z');
        expect(now.toJson()['createdAt'], _made);
        expect(now.toJson()['tourDoneAt'], '2026-11-30T02:00:00.000Z');
      },
    );

    test('read back, and a new account is due its tour until it is seen', () {
      final back = User.fromJson(
        _user('Student', tourDoneAt: '2026-11-30T02:00:00.000Z').toJson(),
      );
      expect(back.createdAt, _made);
      expect(back.tourDoneAt, '2026-11-30T02:00:00.000Z');
      expect(back.tourDue, isFalse);
      expect(_user('Student').tourDue, isTrue);
      expect(_user('Student', createdAt: null).tourDue, isFalse);
    });

    test('survive copying, and only the tour stamp is set by copyWith', () {
      final done = _user('Student').copyWith(tourDoneAt: 'then');
      expect(done.createdAt, _made);
      expect(done.copyWith(phone: '0917').tourDoneAt, 'then');
      expect(done.copyWith(createdAt: 'later').createdAt, 'later');
      expect(_user('Student').copyWith(phone: '0917').createdAt, _made);
    });

    test(
      'an Admin edit from an older dialog copy keeps the person latest',
      () async {
        final store = _Store();
        final admin = User(
          id: 'a1',
          name: 'Ana Admin',
          email: 'admin@marsu.edu.ph',
          role: 'Admin',
        );
        final latest = _user('Student', tourDoneAt: '2026-11-30T02:00:00.000Z');
        final state =
            AppState(firestoreService: store, connectivity: FakeConnectivity())
              ..currentUser = admin
              ..users = [admin, latest];

        // The dialog opened before the tour was finished.
        await state.updateManagedUser(
          _user('Student').copyWith(phone: '0917 123 4567'),
        );

        expect(store.saved.single.phone, '0917 123 4567');
        expect(store.saved.single.tourDoneAt, '2026-11-30T02:00:00.000Z');
        expect(store.saved.single.createdAt, _made);
      },
    );
  });

  group('when it opens by itself', () {
    test('for a new account on its first page, once', () {
      final state = _state(_user('Student Assistant'));
      expect(state.tourShouldStart, isTrue);
      state.startTourIfDue();
      expect(state.tourOpen, isTrue);
      expect(state.tourShouldStart, isFalse);
    });

    test('not for an older account, or one that has seen it', () {
      expect(_state(_user('Head', createdAt: null)).tourShouldStart, isFalse);
      expect(
        _state(
          _user('Head', tourDoneAt: '2026-11-30T02:00:00.000Z'),
        ).tourShouldStart,
        isFalse,
      );
    });

    test('not while on another page, or offline', () {
      final state = _state(_user('Supervisor'))..activeTab = 'tasks';
      expect(state.tourShouldStart, isFalse);
      state.activeTab = 'dashboard';
      expect(state.tourShouldStart, isTrue);

      final connection = FakeConnectivity(online: false);
      final offline = _state(_user('Supervisor'), connection: connection);
      expect(offline.tourShouldStart, isFalse);
      connection.set(true);
      expect(offline.tourShouldStart, isTrue);
    });

    test('a Student starts from Home', () {
      final state = _state(_user('Student'))..activeTab = 'home';
      expect(state.tourShouldStart, isTrue);
      expect(state.tourLandingTab, 'home');
      expect(_state(_user('Head')).tourLandingTab, 'dashboard');
    });

    test('signing out ends it, and the next person gets their own', () {
      final state = _state(_user('Student Assistant'))..startTourIfDue();
      expect(state.tourOpen, isTrue);
      state.logout();
      expect(state.tourOpen, isFalse);
      state.currentUser = _user('Head');
      expect(state.tourShouldStart, isTrue);
    });
  });

  group('saving', () {
    test('Done saves tourDoneAt on its own, once', () async {
      final store = _Store();
      final state = _state(_user('Student Assistant'), store: store)
        ..startTourIfDue();

      await state.finishTour();

      expect(state.tourOpen, isFalse);
      expect(state.currentUser!.tourDoneAt, isNotNull);
      expect(store.profileFieldWrites.single.fields.keys, ['tourDoneAt']);
      expect(store.profiles['u1']!.tourDoneAt, isNotNull);
      // The same list the shell reads.
      expect(state.users.single.tourDoneAt, state.currentUser!.tourDoneAt);

      state.startTour();
      await state.finishTour();
      expect(store.profileFieldWrites, hasLength(1));
    });

    test('opening it again from Help saves nothing', () async {
      final store = _Store();
      final state = _state(
        _user('Head', tourDoneAt: '2026-11-30T02:00:00.000Z'),
        store: store,
      )..activeTab = 'tasks';

      state.startTour();
      expect(state.tourOpen, isTrue);
      expect(state.activeTab, 'dashboard', reason: 'the tour starts at home');
      await state.finishTour();

      expect(state.tourOpen, isFalse);
      expect(store.profileFieldWrites, isEmpty);
    });

    test('a write that never answers is not reported as a failure', () async {
      final saved = AppState.tourSaveTimeout;
      AppState.tourSaveTimeout = const Duration(milliseconds: 20);
      addTearDown(() => AppState.tourSaveTimeout = saved);
      final store = _Store()..hang = true;
      final state = _state(_user('Head'), store: store)..startTourIfDue();
      final notices = <String>[];
      final sub = state.problemNotices.listen(notices.add);

      await state.finishTour();
      await sub.cancel();

      expect(notices, isEmpty);
      expect(state.tourOpen, isFalse);
      expect(state.currentUser!.tourDoneAt, isNotNull);
      expect(state.tourShouldStart, isFalse);
    });

    test(
      'a failed save is reported and does not bring the tour back',
      () async {
        final store = _Store()..failAccountWrites = true;
        final state = _state(_user('Student Assistant'), store: store)
          ..startTourIfDue();
        final notices = <String>[];
        final sub = state.problemNotices.listen(notices.add);

        await state.finishTour();
        await Future<void>.delayed(Duration.zero);
        await sub.cancel();

        expect(notices.single, contains('tour'));
        expect(state.tourOpen, isFalse);
        expect(state.tourShouldStart, isFalse);
      },
    );
  });

  group('on screen', () {
    _shellTest('a new account is shown the tour and can walk through it', (
      tester,
    ) async {
      final store = _Store();
      final state = _state(_user('Head'), store: store);
      await _pumpShell(tester, state);
      await tester.pump();
      await tester.pump();

      expect(find.byType(TourOverlay), findsOneWidget);
      expect(_inTour('Welcome to SAIS'), findsOneWidget);
      expect(find.byKey(const Key('tour-back')), findsNothing);

      final steps = tourStepsFor('Head', isPhone: false);
      for (var i = 1; i < steps.length; i++) {
        await tester.tap(find.byKey(const Key('tour-next')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(_inTour(steps[i].title), findsOneWidget, reason: 'step $i');
      }
      // Back steps back.
      await tester.tap(find.byKey(const Key('tour-back')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(_inTour(steps[steps.length - 2].title), findsOneWidget);
      await tester.tap(find.byKey(const Key('tour-next')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(_inTour('Done'), findsOneWidget);
      expect(find.byKey(const Key('tour-skip')), findsNothing);
      await tester.tap(find.byKey(const Key('tour-next')));
      await tester.pump();
      await tester.pump();

      expect(find.byType(TourOverlay), findsNothing);
      expect(store.profileFieldWrites, hasLength(1));
      // It doesn't come back when the page redraws.
      state.setTab('dashboard');
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(TourOverlay), findsNothing);
    });

    _shellTest('Skip closes it and remembers', (tester) async {
      final store = _Store();
      final state = _state(_user('Supervisor'), store: store);
      await _pumpShell(tester, state);
      await tester.pump();

      await tester.tap(find.byKey(const Key('tour-skip')));
      await tester.pump();
      await tester.pump();

      expect(find.byType(TourOverlay), findsNothing);
      expect(store.profileFieldWrites.single.fields, contains('tourDoneAt'));
    });

    _shellTest('Escape skips it', (tester) async {
      final store = _Store();
      final state = _state(_user('Admin'), store: store);
      await _pumpShell(tester, state);
      await tester.pump();
      expect(find.byType(TourOverlay), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump();

      expect(find.byType(TourOverlay), findsNothing);
      expect(store.profileFieldWrites, hasLength(1));
    });

    _shellTest('an older account is not shown it, but Help brings it up', (
      tester,
    ) async {
      final store = _Store();
      final state = _state(_user('Head', createdAt: null), store: store);
      await _pumpShell(tester, state);
      await tester.pump();
      expect(find.byType(TourOverlay), findsNothing);

      await tester.tap(find.byTooltip('Take the tour'));
      await tester.pump();
      await tester.pump();
      expect(find.byType(TourOverlay), findsOneWidget);

      await tester.tap(find.byKey(const Key('tour-skip')));
      await tester.pump();
      await tester.pump();
      expect(find.byType(TourOverlay), findsNothing);
      // An account with no createdAt is still marked, so the stamp says so.
      expect(store.profileFieldWrites, hasLength(1));
    });

    _shellTest('the Tab key cannot reach what the tour covers', (tester) async {
      final state = _state(_user('Head'));
      await _pumpShell(tester, state);
      await tester.pump();

      // The host's own ExcludeFocus (the first inside it) is switched on.
      final host = find.descendant(
        of: find.byType(TourHost),
        matching: find.byType(ExcludeFocus),
      );
      expect(tester.widget<ExcludeFocus>(host.first).excluding, isTrue);

      await tester.tap(find.byKey(const Key('tour-skip')));
      await tester.pump();
      await tester.pump();
      expect(tester.widget<ExcludeFocus>(host.first).excluding, isFalse);
    });

    _shellTest('Escape closes a tour opened from Help', (tester) async {
      final state = _state(
        _user('Head', tourDoneAt: '2026-11-30T02:00:00.000Z'),
      );
      await _pumpShell(tester, state);
      await tester.tap(find.byTooltip('Take the tour'));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(find.byType(TourOverlay), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump();

      expect(find.byType(TourOverlay), findsNothing);
    });

    _shellTest('the arrow keys move between steps', (tester) async {
      final state = _state(_user('Supervisor'));
      await _pumpShell(tester, state);
      await tester.pump();
      final steps = tourStepsFor('Supervisor', isPhone: false);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(_inTour(steps[1].title), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(_inTour(steps[0].title), findsOneWidget);
    });

    for (final role in _roles) {
      for (final width in const [1400.0, 390.0]) {
        _shellTest(
          '$role at ${width.toInt()} px: every step finds what it points at',
          (tester) async {
            final state = _state(_user(role));
            await _pumpShell(tester, state, width: width);
            await tester.pump();
            expect(find.byType(TourOverlay), findsOneWidget);

            final registry = TourTargets.maybeOf(
              tester.element(find.byType(TourOverlay)),
            )!;
            final steps = tourStepsFor(role, isPhone: width < 900);
            for (var i = 0; i < steps.length; i++) {
              final target = steps[i].target;
              if (target != null) {
                expect(
                  registry.has(target),
                  isTrue,
                  reason: '$role step $i points at $target',
                );
              }
              expect(_inTour(steps[i].title), findsOneWidget);
              if (i < steps.length - 1) {
                await tester.tap(find.byKey(const Key('tour-next')));
                await tester.pump();
                await tester.pump(const Duration(milliseconds: 50));
              }
            }
          },
        );
      }
    }

    _shellTest('a phone reaches the tour again from the menu', (tester) async {
      final store = _Store();
      final state = _state(
        _user('Supervisor', tourDoneAt: '2026-11-30T02:00:00.000Z'),
        store: store,
      );
      await _pumpShell(tester, state, width: 390);
      expect(find.byType(TourOverlay), findsNothing);

      await tester.tap(find.byIcon(Icons.menu_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Take the tour'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(TourOverlay), findsOneWidget);
    });

    _shellTest('a step whose target never shows up falls back to the middle', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final registry = TourTargetRegistry();
      addTearDown(registry.dispose);
      var closed = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.theme,
          home: Scaffold(
            body: TourOverlay(
              steps: const [
                TourStep(title: 'Lost', body: 'Not there.', target: 'nope'),
              ],
              registry: registry,
              onClose: () => closed++,
            ),
          ),
        ),
      );
      // Waiting for it: no bubble yet.
      expect(find.text('Lost'), findsNothing);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(find.text('Lost'), findsOneWidget);
      await tester.tap(find.byKey(const Key('tour-next')));
      expect(closed, 1);
    });

    _shellTest('a target registered late is found', (tester) async {
      tester.view.physicalSize = const Size(900, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final registry = TourTargetRegistry();
      addTearDown(registry.dispose);
      final show = ValueNotifier(false);
      addTearDown(show.dispose);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.theme,
          home: TourTargets(
            registry: registry,
            child: Scaffold(
              body: Stack(
                children: [
                  ValueListenableBuilder<bool>(
                    valueListenable: show,
                    builder: (_, shown, _) => shown
                        ? const Positioned(
                            left: 100,
                            top: 100,
                            child: TourTarget(
                              id: 'late',
                              child: SizedBox(width: 80, height: 40),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                  TourOverlay(
                    steps: const [
                      TourStep(
                        title: 'Late',
                        body: 'Here now.',
                        target: 'late',
                      ),
                    ],
                    registry: registry,
                    onClose: () {},
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Late'), findsNothing);

      show.value = true;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Late'), findsOneWidget);
    });
  });
}
