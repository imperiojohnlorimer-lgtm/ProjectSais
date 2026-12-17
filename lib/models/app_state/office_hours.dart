part of '../app_state.dart';

// ─── Office hours ──────────────────────────────────
// When an office's Student Assistants work, set by its Supervisor or the
// Head (see office_hours.dart). The clock-attendance function decides every
// scan from the same documents; these are the app's views of them.
extension AppStateOfficeHours on AppState {
  /// The hours saved for [officeId] itself, or null (the default hours).
  OfficeHours? hoursOfOffice(String officeId) =>
      officeHours.where((h) => h.officeId == officeId && !h.isOwn).firstOrNull;

  /// [assistantId]'s own hours in [officeId], or null (they follow the
  /// office's).
  OfficeHours? ownHoursOf(String officeId, String assistantId) => officeHours
      .where((h) => h.officeId == officeId && h.assistantId == assistantId)
      .firstOrNull;

  /// The active office [assistantId] works in (listed by account id), or
  /// null.
  Office? officeOfAssistant(String assistantId) {
    if (assistantId.isEmpty) return null;
    return offices
        .where((o) => o.isActive && o.assistantIds.contains(assistantId))
        .firstOrNull;
  }

  /// [assistantId]'s hours on [weekday] (Monday = 1): their own in their
  /// office, else the office's, else the default. [officeId] names the
  /// office when it is known (the one a record was made in).
  ResolvedHours hoursFor(String assistantId, int weekday, {String? officeId}) {
    final office = officeId ?? officeOfAssistant(assistantId)?.id;
    if (office == null) {
      return const ResolvedHours(defaultHoursBlocks, 'default');
    }
    return resolveHours(
      own: ownHoursOf(office, assistantId),
      office: hoursOfOffice(office),
      weekday: weekday,
    );
  }

  /// The signed-in Student Assistant's hours on [day] (a Philippine date).
  ResolvedHours myHoursOn(DateTime day) =>
      hoursFor(currentUser?.id ?? '', day.weekday);

  /// The stretch of the signed-in Student Assistant's hours a clock-in at
  /// [at] (Philippine time, default now) would be for, or null.
  HoursBlock? myBlockNow([DateTime? at]) {
    final now = at ?? philippineClock();
    return blockForClockIn(myHoursOn(now).blocks, now.hour * 60 + now.minute);
  }

  /// The next stretch of their hours today that hasn't opened yet, or null.
  HoursBlock? myNextBlock([DateTime? at]) {
    final now = at ?? philippineClock();
    final minute = now.hour * 60 + now.minute;
    return myHoursOn(now).blocks.where((b) => b.opensAt > minute).firstOrNull;
  }

  /// Whether the signed-in user may set [office]'s hours (and its
  /// assistants' own): the Head, or a Supervisor listed on it by id. The
  /// Firestore rules check the same.
  bool mayEditHours(Office office) {
    final id = currentUser?.id ?? '';
    if (role == 'Head') return true;
    return role == 'Supervisor' &&
        id.isNotEmpty &&
        office.isActive &&
        office.headIds.contains(id);
  }

  /// Saves [days] as [office]'s hours (every day), or as [assistantId]'s
  /// own hours in it (the days given; the rest follow the office). Returns
  /// null once saved, else why not. The people concerned are told; the new
  /// hours apply from the next clock-in (a stretch already clocked in to
  /// keeps the hours it started with).
  Future<String?> saveOfficeHours(
    Office office,
    Map<int, List<HoursBlock>> days, {
    String assistantId = '',
  }) async {
    final user = currentUser;
    if (user == null || !mayEditHours(office)) {
      return "You can't change this office's hours.";
    }
    if (assistantId.isNotEmpty && !office.assistantIds.contains(assistantId)) {
      return 'That student assistant is no longer in this office.';
    }
    if (assistantId.isEmpty && days.length != 7) {
      return "Set the office's hours for every day of the week.";
    }
    for (final entry in days.entries) {
      final problem = blocksProblem(entry.value);
      if (problem != null) {
        return '${weekdayNames[entry.key - 1]}: $problem';
      }
    }
    final hours = OfficeHours(
      officeId: office.id,
      assistantId: assistantId,
      days: {for (final d in days.keys.toList()..sort()) d: List.of(days[d]!)},
      updatedById: user.id,
      updatedByName: user.name,
      updatedByRole: role,
      updatedAt: DateTime.now(),
    );
    try {
      _firestoreService ??= FirestoreService();
      await _firestoreService!.saveOfficeHours(
        hours,
        byId: user.id,
        byName: user.name,
        byRole: role,
      );
    } catch (error) {
      debugPrint('Could not save the office hours: $error');
      return error.toString().contains('permission-denied')
          ? "Couldn't save: you may not change these hours."
          : "Couldn't save the hours. Check your connection and try again.";
    }
    officeHours = [
      for (final h in officeHours)
        if (h.id != hours.id) h,
      hours,
    ];
    _tellOfHoursChange(office, assistantId);
    _notify();
    return null;
  }

  /// Removes [office]'s hours (back to the default) or [assistantId]'s own
  /// (back to the office's). Returns null once done, else why not.
  Future<String?> clearOfficeHours(
    Office office, {
    String assistantId = '',
  }) async {
    if (!mayEditHours(office)) return "You can't change this office's hours.";
    final id = OfficeHours.idFor(office.id, assistantId);
    try {
      _firestoreService ??= FirestoreService();
      await _firestoreService!.deleteOfficeHours(id);
    } catch (error) {
      debugPrint('Could not remove the office hours: $error');
      return "Couldn't change the hours. Check your connection and try "
          'again.';
    }
    officeHours = [
      for (final h in officeHours)
        if (h.id != id) h,
    ];
    _tellOfHoursChange(office, assistantId);
    _notify();
    return null;
  }

  /// "Office Hours Changed": for an office's hours, its student assistants
  /// and the other side (the Heads when a Supervisor changed them, the
  /// office's Supervisors when the Head did); for own hours, that student
  /// assistant and the other side.
  void _tellOfHoursChange(Office office, String assistantId) {
    final me = currentUser?.id ?? '';
    final whose = assistantId.isEmpty
        ? "${office.name}'s hours"
        : 'Your own hours in ${office.name}';
    final assistants = assistantId.isEmpty
        ? office.assistantIds.where((id) => id.isNotEmpty).toSet()
        : {assistantId};
    void tell(String userId, String message) {
      if (userId.isEmpty || userId == me) return;
      _addNotification(
        AppNotification(
          id: '',
          userId: userId,
          title: 'Office Hours Changed',
          message: message,
          type: 'office',
          createdAt: _formattedToday(),
        ),
        quiet: true,
      );
    }

    for (final id in assistants) {
      tell(
        id,
        '$whose were changed by ${currentUser?.name ?? 'staff'}. They apply '
        'from your next clock-in: see My Office.',
      );
    }
    final who = assistantId.isEmpty
        ? "${office.name}'s hours"
        : 'The own hours of '
              '${users.where((u) => u.id == assistantId).firstOrNull?.name ?? 'a student assistant'} '
              'in ${office.name}';
    final note = '$who were changed by ${currentUser?.name ?? 'staff'}.';
    if (role == 'Head') {
      for (final id in office.headIds.where((id) => id.isNotEmpty).toSet()) {
        tell(id, note);
      }
    } else {
      _headIds().then((heads) {
        for (final id in heads) {
          tell(id, note);
        }
        _notify();
      });
    }
  }

  /// The stretches a code for [office] can be made for at [at] (Philippine
  /// time, default now): those of the office's hours and of its assistants'
  /// own hours today whose clock-in has opened (15 minutes early) and whose
  /// clock-out grace hasn't run out. Earliest first.
  List<HoursBlock> qrBlocksToday(Office office, [DateTime? at]) {
    final now = at ?? philippineClock();
    final minute = now.hour * 60 + now.minute;
    final weekday = now.weekday;
    final blocks = <HoursBlock>{
      ...resolveHours(
        office: hoursOfOffice(office.id),
        weekday: weekday,
      ).blocks,
      for (final id in office.assistantIds)
        if (id.isNotEmpty) ...?ownHoursOf(office.id, id)?.blocksOn(weekday),
    };
    return blocks.where((b) => b.isOpenAt(minute)).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  /// Everyone's hours today in [office], for the Supervisor's card:
  /// "7:30 AM–12:00 PM, 12:30 PM–5:00 PM", plus how many assistants have
  /// their own.
  String officeHoursToday(Office office, [DateTime? at]) {
    final now = at ?? philippineClock();
    final blocks = resolveHours(
      office: hoursOfOffice(office.id),
      weekday: now.weekday,
    ).blocks;
    final own = office.assistantIds
        .where(
          (id) =>
              id.isNotEmpty &&
              ownHoursOf(office.id, id)?.blocksOn(now.weekday) != null,
        )
        .length;
    return hoursSummary(blocks) +
        (own == 0 ? '' : ' ($own with their own hours)');
  }

  /// [accountId]'s classes over the next seven days (from today, Philippine
  /// time), from the class schedule in effect each day: one meeting per
  /// weekday it falls on. For the Office hours editor's class warning. Null
  /// when the schedule can't be read.
  Future<List<RecurringScheduleRule>?> upcomingClassesOf(
    String accountId, [
    DateTime? at,
  ]) async {
    if (accountId.trim().isEmpty) return const [];
    try {
      _firestoreService ??= FirestoreService();
      final owner = await _firestoreService!
          .getOwnerSchedule(accountId)
          .timeout(const Duration(seconds: 8));
      final today = at ?? philippineClock();
      return [
        for (var d = 0; d < 7; d++)
          ...classesOn(
            owner.versions,
            DateTime(today.year, today.month, today.day + d),
            academicYear: academicYear,
          ),
      ];
    } catch (error) {
      debugPrint('Could not read the class schedule of $accountId: $error');
      return null;
    }
  }
}
