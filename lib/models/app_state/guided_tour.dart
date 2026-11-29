part of '../app_state.dart';

// ─── First-time tour ───────────────────────────────
// A spotlight tour (lib/tour/) that opens by itself once for an account that
// is new (its profile has `createdAt` and no `tourDoneAt`), and again
// whenever someone taps Help. Which page it points at, and how, is the
// overlay's business; this is only whether it is open and the one write that
// remembers it was seen.
extension AppStateGuidedTour on AppState {
  /// The page the tour is about: the one a signed-in person lands on.
  String get tourLandingTab => role == 'Student' ? 'home' : 'dashboard';

  /// Whether the open page is the one the tour starts from. (The Student
  /// portal's first page is 'home'; a fresh session's [activeTab] still says
  /// 'dashboard', which that portal shows as Home.)
  bool get onTourLandingTab => activeTab == 'dashboard' || activeTab == 'home';

  /// Whether the tour should open by itself now: a new account that hasn't
  /// seen it, with its first screen loaded and the person online (so a
  /// failed save can't bring it back), on its landing page, once per
  /// sign-in.
  bool get tourShouldStart =>
      !tourOpen &&
      !_tourAutoStarted &&
      (currentUser?.tourDue ?? false) &&
      initialDataReady &&
      !isOffline &&
      onTourLandingTab;

  /// Opens the tour if [tourShouldStart]. The shell calls it after a frame.
  void startTourIfDue() {
    if (!tourShouldStart) return;
    _tourAutoStarted = true;
    tourOpen = true;
    _notify();
  }

  /// Opens the tour from the Help button, on the landing page whatever
  /// page the person was on. Doesn't save anything.
  void startTour() {
    if (currentUser == null) return;
    _tourAutoStarted = true;
    activeTab = tourLandingTab;
    tourOpen = true;
    _notify();
  }

  /// Closes the tour (done or skipped) and, the first time, remembers it:
  /// `tourDoneAt` on the person's own profile, written by itself so a stale
  /// copy of the rest of the profile can't undo anything.
  ///
  /// The tour closes at once; the write follows. Offline, Firestore keeps
  /// the write and sends it later, so a slow answer isn't a failure.
  Future<void> finishTour() async {
    tourOpen = false;
    final user = currentUser;
    if (user == null || user.tourDoneAt != null) {
      _notify();
      return;
    }
    final at = DateTime.now().toUtc().toIso8601String();
    currentUser = user.copyWith(tourDoneAt: at);
    users = [for (final u in users) u.id == user.id ? currentUser! : u];
    _notify();
    try {
      _firestoreService ??= FirestoreService();
      await _firestoreService!
          .updateUserFields(user.id, {'tourDoneAt': at})
          .timeout(AppState.tourSaveTimeout);
    } on TimeoutException {
      // Queued for when the connection is back.
    } catch (error) {
      debugPrint('Could not save that the tour was seen: $error');
      if (!_problemNotices.isClosed) {
        _problemNotices.add(
          "Couldn't save that you finished the tour, so it may show again "
          'the next time you sign in.',
        );
      }
    }
  }
}
