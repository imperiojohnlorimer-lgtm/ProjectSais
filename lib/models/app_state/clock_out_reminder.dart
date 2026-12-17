part of '../app_state.dart';

// ─── Clock-out reminder ────────────────────────────
extension AppStateClockOutReminder on AppState {
  /// When the holder of [record] is reminded to clock out:
  /// [AppState.clockOutReminderLead] before the hours it was clocked in for
  /// ([AttendanceRecord.block]) end, as the clockout-reminders job does.
  /// Null when its time-in can't be read or comes at or after that moment
  /// (they'd be reminded the instant they clocked in).
  DateTime? clockOutReminderTime(AttendanceRecord record) {
    final day = _parseFormattedDate(record.date);
    final start = day == null ? null : _parseTime(record.timeIn, day);
    final block = record.block;
    if (day == null || start == null || block == null) return null;
    final end = day.add(Duration(minutes: block.end));
    final remindAt = end.subtract(AppState.clockOutReminderLead);
    return start.isBefore(remindAt) ? remindAt : null;
  }

  /// The reminder's text for hours ending at [end], as the clockout-reminders
  /// job words it.
  static String clockOutReminderMessage(DateTime end) =>
      'Your hours end at ${minutesLabel(end.hour * 60 + end.minute)}. Scan '
      'the attendance QR code to clock out by then, or this stretch won\'t '
      'count toward your hours.';

  /// Reminds the signed-in Student Assistant to clock out once a session
  /// they're clocked in to is [AppState.clockOutReminderLead] from its end, and sets
  /// a timer for a reminder still ahead. Runs on every change to their
  /// attendance, so clocking in sets the timer and clocking out clears it,
  /// and opening the app late in a session sends the reminder it missed
  /// while closed. Returns the reminder sent, if any.
  AppNotification? remindToClockOutIfDue([DateTime? at]) {
    _clockOutReminderTimer?.cancel();
    _clockOutReminderTimer = null;
    final user = currentUser;
    if (user == null || role != 'Student Assistant') return null;
    final now = at ?? philippineClock();

    AppNotification? sent;
    DateTime? next;
    for (final record in filteredAttendance) {
      if (!record.isActive || record.isInvalid || record.isArchived) continue;
      final remindAt = clockOutReminderTime(record);
      if (remindAt == null) continue;
      final end = remindAt.add(AppState.clockOutReminderLead);
      if (now.isBefore(remindAt)) {
        if (next == null || remindAt.isBefore(next)) next = remindAt;
      } else if (now.isBefore(end)) {
        sent ??= _sendClockOutReminder(user, record, end);
      }
      // Past its end it's too late to say "by then" (and 15 minutes on,
      // a missed time-out, which staff sessions void).
    }

    if (next != null) {
      _clockOutReminderTimer = Timer(
        next.difference(now),
        () => remindToClockOutIfDue(),
      );
    }
    return sent;
  }

  AppNotification? _sendClockOutReminder(
    User user,
    AttendanceRecord record,
    DateTime end,
  ) {
    final id = AppState.clockOutReminderId(record.id);
    if (!_clockOutRemindersHandled.add(id) ||
        notifications.any((n) => n.id == id)) {
      return null;
    }

    final reminder = AppNotification(
      id: id,
      userId: user.id,
      title: 'Time to Clock Out',
      message: AppStateClockOutReminder.clockOutReminderMessage(end),
      type: 'attendance',
      createdAt: _formattedToday(),
    );
    // Not pushed from here: the clockout-reminders job pushes it to the
    // student's devices on its own schedule.
    _addNotification(reminder, id: id, push: false);
    _notify();
    if (!_clockOutReminderAlerts.isClosed) {
      _clockOutReminderAlerts.add(reminder);
    }
    return reminder;
  }
}
