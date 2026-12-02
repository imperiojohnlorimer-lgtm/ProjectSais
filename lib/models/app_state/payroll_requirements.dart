part of '../app_state.dart';

  // ─── Payroll requirements (Head) ───────────────────────
  // The Head checks each Student Assistant's requirements; the Admin's
  // payroll waits until every one is checked (see buildPayrollPreview).
extension AppStatePayrollRequirements on AppState {
  /// Applies a saved change to the local copy, ahead of the live feed.
  void _setLocalPayrollCheck(
    String studentId,
    String studentName, {
    Map<String, PayrollCheckMark?> items = const {},
    Map<String, PayrollExclusion?> exclusions = const {},
  }) {
    final old = payrollChecks
        .where((c) => c.studentId == studentId)
        .firstOrNull;
    final newItems = {...?old?.items};
    items.forEach(
      (key, mark) => mark == null ? newItems.remove(key) : newItems[key] = mark,
    );
    final newExclusions = {...?old?.exclusions};
    exclusions.forEach(
      (term, exclusion) => exclusion == null
          ? newExclusions.remove(term)
          : newExclusions[term] = exclusion,
    );
    final updated = PayrollCheck(
      studentId: studentId,
      studentName: studentName,
      items: newItems,
      exclusions: newExclusions,
    );
    payrollChecks = [
      ...payrollChecks.where((c) => c.studentId != studentId),
      updated,
    ];
  }

  Future<void> _savePayrollMark(
    PayrollRecord row,
    String key,
    PayrollCheckMark? mark,
  ) async {
    _firestoreService ??= FirestoreService();
    await _firestoreService!.setPayrollCheckItem(
      studentId: row.studentId,
      studentName: row.studentName,
      key: key,
      mark: mark,
    );
    _setLocalPayrollCheck(row.studentId, row.studentName, items: {key: mark});
    _notify();
  }

  PayrollCheckMark _payrollMark(
    String status,
    PayrollRequirement requirement, {
    String? note,
  }) => PayrollCheckMark(
    status: status,
    note: note,
    by: currentUser?.name ?? 'Head',
    byId: currentUser?.id,
    at: DateTime.now().toIso8601String(),
    fileRef: requirement.ref,
  );

  /// The supervisors of [studentId]'s office, who send their DTRs.
  Set<String> _payrollSupervisorIds(String studentId) {
    final user = users.where((u) => u.id == studentId).firstOrNull;
    if (user == null) return {};
    return {
      for (final office in officesForUser(user))
        for (final id in office.headIds)
          if (id.isNotEmpty) id,
    };
  }

  /// [studentId]: whose payroll it's about, so tapping it opens them.
  void _notifyPayroll(
    String userId,
    String title,
    String message, {
    String? studentId,
  }) => _addNotification(
    AppNotification(
      id: '',
      userId: userId,
      title: title,
      message: message,
      type: 'payroll_requirement',
      refId: studentId,
      createdAt: _formattedToday(),
    ),
  );

  /// Head: [requirement] of [row]'s student is in order.
  Future<void> checkPayrollRequirement(
    PayrollRecord row,
    PayrollRequirement requirement,
  ) async {
    await _savePayrollMark(
      row,
      requirement.key,
      _payrollMark(PayrollCheckMark.checked, requirement),
    );
    if (requirement.kind == PayrollRequirementKind.dtr) {
      await _markDtrCopiesSeen(requirement, true);
      // The supervisor who sent it hears it's done.
      final sender = headForwards
          .where((f) => f.id == requirement.ref)
          .firstOrNull
          ?.sentById;
      if (sender != null && sender.isNotEmpty) {
        _notifyPayroll(
          sender,
          'DTR Checked',
          'The Head checked ${row.studentName}\'s ${requirement.label} for '
              'payroll.',
          studentId: row.studentId,
        );
      }
    }
    _tellAdminsIfPayrollReady(row.periodLabel);
  }

  /// Every copy of a DTR sent to the Head (the requirement's files) marked
  /// seen, or not, on Sent to Head: a DTR is decided once, there or on
  /// Payroll Requirements.
  Future<void> _markDtrCopiesSeen(
    PayrollRequirement requirement,
    bool seen,
  ) async {
    for (final file in requirement.files) {
      final forward = headForwards.where((f) => f.id == file.ref).firstOrNull;
      if (forward == null || forward.reviewed == seen) continue;
      await setHeadForwardReviewed(forward.id, seen, notify: false);
    }
  }

  /// Each DTR sent to the Head, by its id, with the payroll requirement it
  /// is a copy of and that student's payroll row: found by the file (a
  /// forward may name a roster id), over the term of the month it covers.
  /// A forward with no requirement (no hours that month) isn't listed.
  Map<String, ({PayrollRecord row, PayrollRequirement requirement})>
  dtrRequirementsByForward() {
    final terms = <String, ({DateTime start, DateTime end})>{};
    for (final f in headForwards) {
      final month = f.dtrMonth;
      if (month == null) continue;
      final (year, m) = month;
      final (semester, ay) = m >= 8
          ? ('1st Semester', '$year-${year + 1}')
          : m <= 5
          ? ('2nd Semester', '${year - 1}-$year')
          : ('Summer', '${year - 1}-$year');
      final start = RehireRecord.termStart(ay, semester);
      final end = RehireRecord.termEnd(ay, semester);
      if (start == null || end == null) continue;
      terms[RehireRecord.termLabelFor(ay, semester)] = (start: start, end: end);
    }
    final found =
        <String, ({PayrollRecord row, PayrollRequirement requirement})>{};
    for (final MapEntry(key: label, value: dates) in terms.entries) {
      final rows = buildPayrollPreview(
        start: dates.start,
        endInclusive: dates.end,
        periodLabel: label,
      );
      for (final row in rows) {
        for (final requirement in row.requirements) {
          if (requirement.kind != PayrollRequirementKind.dtr) continue;
          for (final file in requirement.files) {
            found[file.ref] = (row: row, requirement: requirement);
          }
        }
      }
    }
    return found;
  }

  /// Tells every Admin, once per term and after it ends, when the Head's
  /// checks leave nobody in [termLabel]'s payroll ("1st Semester, AY
  /// 2026-2027") not ready and someone ready to be paid. Built over the term's usual dates, as the
  /// Head's Payroll Requirements page is.
  void _tellAdminsIfPayrollReady(String termLabel) {
    if (role != 'Head') return;
    final match = RegExp(
      r'^(.+), AY (\d{4}-\d{4})$',
    ).firstMatch(termLabel.trim());
    if (match == null) return;
    final start = RehireRecord.termStart(match.group(2)!, match.group(1)!);
    final end = RehireRecord.termEnd(match.group(2)!, match.group(1)!);
    if (start == null || end == null) return;
    // Only once the term is over: mid-term everyone may look ready with the
    // months so far, and this is said once per term.
    final today = philippineClock();
    if (!DateTime(today.year, today.month, today.day).isAfter(end)) return;
    final preview = buildPayrollPreview(
      start: start,
      endInclusive: end,
      periodLabel: termLabel,
    );
    if (preview.any((p) => p.status == 'Incomplete') ||
        !preview.any((p) => p.status == 'Ready')) {
      return;
    }
    final term = termLabel.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    for (final admin in users) {
      if (admin.role != 'Admin' || admin.status == 'Archived') continue;
      final id = 'payroll_ready_${term}_${admin.id}';
      if (!_payrollReadyTold.add(id)) continue;
      _addNotification(
        AppNotification(
          id: '',
          userId: admin.id,
          title: 'Payroll Ready to Approve',
          message:
              'All payroll requirements for $termLabel are checked. The '
              'payroll can be approved.',
          type: 'payroll',
          createdAt: _formattedToday(),
        ),
        id: id,
        // Sent once per term: a later session's second try is refused.
        quiet: true,
      );
    }
  }

  /// Head: undoes a check or a return; [requirement] waits again.
  Future<void> clearPayrollRequirement(
    PayrollRecord row,
    PayrollRequirement requirement,
  ) async {
    await _savePayrollMark(row, requirement.key, null);
    if (requirement.kind == PayrollRequirementKind.dtr) {
      await _markDtrCopiesSeen(requirement, false);
    }
  }

  /// Head: sends [requirement] back with [note] — only this one, the rest
  /// stay checked. The student and their office's supervisors are told
  /// what to correct; for a DTR, so is the supervisor who sent it.
  Future<void> returnPayrollRequirement(
    PayrollRecord row,
    PayrollRequirement requirement,
    String note,
  ) async {
    // The Head makes the Endorsement Letter and the Contract: nobody else
    // can correct them, so they're remade, not returned.
    if (requirement.kind == PayrollRequirementKind.endorsement ||
        requirement.kind == PayrollRequirementKind.contract) {
      throw StateError(
        'Make a new ${requirement.label} on Applications instead.',
      );
    }
    final reason = note.trim();
    await _savePayrollMark(
      row,
      requirement.key,
      _payrollMark(PayrollCheckMark.returned, requirement, note: reason),
    );

    final isDtr = requirement.kind == PayrollRequirementKind.dtr;
    if (!isDtr) {
      // The application requirements are the student's own files: only
      // they can send a corrected copy (My Pay on their dashboard).
      _notifyPayroll(
        row.studentId,
        'Payroll Requirement Returned',
        'The Head returned your ${requirement.label} for the '
            '${row.periodLabel} payroll: "$reason". Upload a corrected copy '
            'from My Pay on your dashboard.',
        studentId: row.studentId,
      );
      _notify();
      return;
    }
    await _markDtrCopiesSeen(requirement, true);
    final supervisors = _payrollSupervisorIds(row.studentId);
    if (isDtr) {
      final sender = headForwards
          .where((f) => f.id == requirement.ref)
          .firstOrNull
          ?.sentById;
      if (sender != null && sender.isNotEmpty) supervisors.add(sender);
    }
    _notifyPayroll(
      row.studentId,
      'Payroll Requirement Returned',
      'The Head returned your ${requirement.label} for the '
          '${row.periodLabel} payroll: "$reason". '
          'Please check it with your supervisor.',
      studentId: row.studentId,
    );
    for (final supervisorId in supervisors) {
      _notifyPayroll(
        supervisorId,
        'Payroll Requirement Returned',
        'The Head returned ${row.studentName}\'s ${requirement.label}: '
            '"$reason". Please correct it and send it to the Head again.',
        studentId: row.studentId,
      );
    }
    _notify();
  }

  /// Student Assistant: sends a corrected copy of their returned
  /// application requirements ([fileName], already uploaded to
  /// [storagePath] under their own `applications/<uid>/` folder). The Heads
  /// are told. Returns why it couldn't, or null when sent.
  Future<String?> sendPayrollCorrection({
    required String fileName,
    required String storagePath,
  }) async {
    final user = currentUser;
    if (user == null || role != 'Student Assistant') {
      return 'Only a Student Assistant can send this.';
    }
    final id = '${user.id}_${DateTime.now().millisecondsSinceEpoch}';
    try {
      _firestoreService ??= FirestoreService();
      await _firestoreService!.addPayrollCorrection(id, {
        'studentId': user.id,
        'studentName': user.name,
        'key': PayrollRequirement.requirementsKey,
        'fileName': fileName,
        'storagePath': storagePath,
      });
    } catch (error) {
      debugPrint('Could not send the corrected copy: $error');
      return error.toString().contains('permission-denied')
          ? 'It can only be sent while the Head has it returned.'
          : 'Could not send it. Check your connection and try again.';
    }
    payrollCorrections = [
      ...payrollCorrections.where((c) => c.id != id),
      PayrollCorrection(
        id: id,
        studentId: user.id,
        studentName: user.name,
        key: PayrollRequirement.requirementsKey,
        fileName: fileName,
        storagePath: storagePath,
        uploadedAt: DateTime.now(),
      ),
    ];
    for (final headId in await _headIds()) {
      _notifyPayroll(
        headId,
        'Corrected Copy Sent',
        '${user.name} sent a corrected copy of their application '
            'requirements.',
        studentId: user.id,
      );
    }
    _notify();
    return null;
  }

  /// The signed-in Student Assistant's corrected copies, newest first.
  List<PayrollCorrection> get myPayrollCorrections {
    final me = currentUser?.id;
    return [
      for (final c in payrollCorrections)
        if (c.studentId == me) c,
    ]..sort((a, b) => b.sentMs.compareTo(a.sentMs));
  }

  /// Whether [copy] can still be taken back: the student's newest one, sent
  /// after the Head returned the requirement, and not decided on yet.
  bool canWithdrawPayrollCorrection(PayrollCorrection copy) {
    final mine = myPayrollCorrections;
    if (mine.isEmpty || mine.first.id != copy.id) return false;
    final mark = payrollChecks
        .where((c) => c.studentId == currentUser?.id)
        .firstOrNull
        ?.items[PayrollRequirement.requirementsKey];
    return mark != null && mark.isReturned && mark.fileRef != copy.id;
  }

  /// Student Assistant: takes back [copy] (a wrong file): the Head sees the
  /// requirement as returned again, and they may send another. Returns why
  /// it couldn't, or null when done.
  Future<String?> withdrawPayrollCorrection(PayrollCorrection copy) async {
    if (!canWithdrawPayrollCorrection(copy)) {
      return 'This copy can no longer be taken back.';
    }
    try {
      _firestoreService ??= FirestoreService();
      await _firestoreService!.deletePayrollCorrection(copy.id);
    } catch (error) {
      debugPrint('Could not take back the corrected copy: $error');
      return error.toString().contains('permission-denied')
          ? 'The Head has already decided on it.'
          : 'Could not take it back. Check your connection and try again.';
    }
    payrollCorrections = [
      for (final c in payrollCorrections)
        if (c.id != copy.id) c,
    ];
    _notify();
    return null;
  }

  /// Head: leaves [row]'s student out of their term's payroll, which then
  /// no longer waits for them. They aren't paid in it.
  Future<void> excludeFromPayroll(PayrollRecord row, String reason) async {
    final exclusion = PayrollExclusion(
      reason: reason.trim(),
      by: currentUser?.name ?? 'Head',
      byId: currentUser?.id,
      at: DateTime.now().toIso8601String(),
    );
    _firestoreService ??= FirestoreService();
    await _firestoreService!.setPayrollExclusion(
      studentId: row.studentId,
      studentName: row.studentName,
      termLabel: row.periodLabel,
      exclusion: exclusion,
    );
    _setLocalPayrollCheck(
      row.studentId,
      row.studentName,
      exclusions: {row.periodLabel: exclusion},
    );
    _notifyPayroll(
      row.studentId,
      'Left Out of Payroll',
      'The Head left you out of the ${row.periodLabel} payroll: '
          '"${exclusion.reason}".',
      studentId: row.studentId,
    );
    _notify();
    _tellAdminsIfPayrollReady(row.periodLabel);
  }

  /// Head: puts [row]'s student back in their term's payroll.
  Future<void> includeInPayroll(PayrollRecord row) async {
    _firestoreService ??= FirestoreService();
    await _firestoreService!.setPayrollExclusion(
      studentId: row.studentId,
      studentName: row.studentName,
      termLabel: row.periodLabel,
      exclusion: null,
    );
    _setLocalPayrollCheck(
      row.studentId,
      row.studentName,
      exclusions: {row.periodLabel: null},
    );
    _notifyPayroll(
      row.studentId,
      'Back in the Payroll',
      'The Head put you back in the ${row.periodLabel} payroll.',
      studentId: row.studentId,
    );
    _notify();
    _tellAdminsIfPayrollReady(row.periodLabel);
  }

  /// Head: tells each student in [rows] still holding up the payroll, and
  /// their office's supervisors, what's needed from them — requirements
  /// not on file yet, or returned. Ones only waiting for the Head's own
  /// check aren't mentioned. Returns how many students were reminded.
  int remindPayrollRequirements(List<PayrollRecord> rows) {
    var reminded = 0;
    for (final row in rows) {
      if (row.status != 'Incomplete') continue;
      // Each is reminded only of what they can supply: the student their
      // DTRs and application requirements, the supervisor the DTRs. The
      // Endorsement Letter and Contract are the Head's to make.
      final needed = row.requirements.where((r) => r.needsAction).toList();
      final forStudent = needed
          .where(
            (r) =>
                r.kind == PayrollRequirementKind.dtr ||
                r.kind == PayrollRequirementKind.requirements,
          )
          .toList();
      final dtrs = needed
          .where((r) => r.kind == PayrollRequirementKind.dtr)
          .toList();
      if (forStudent.isEmpty) continue;
      final list = forStudent.map((r) => r.label).join(', ');
      _notifyPayroll(
        row.studentId,
        'Payroll Requirements Needed',
        'Still needed for the ${row.periodLabel} payroll: $list.',
        studentId: row.studentId,
      );
      if (dtrs.isNotEmpty) {
        final dtrList = dtrs.map((r) => r.label).join(', ');
        for (final supervisorId in _payrollSupervisorIds(row.studentId)) {
          _notifyPayroll(
            supervisorId,
            'Payroll Requirements Needed',
            'Still needed from ${row.studentName} for the '
                '${row.periodLabel} payroll: $dtrList.',
            studentId: row.studentId,
          );
        }
      }
      reminded++;
    }
    _notify();
    return reminded;
  }

  /// This student's saved weekly class schedule rows (used to auto-fill
  /// the DTR/Accomplishment Report's "Class Schedule" grid), scoped the
  /// same way as [filteredStudents] so a supervisor only sees their own
  /// office's data.
  ///
  /// With [studentId], a row saved under another student's id is left out
  /// even when the name is the same: two students can share a name.
  List<ClassScheduleEntry> classScheduleForStudent(
    String studentName, {
    String studentId = '',
  }) {
    final officeNames = role == 'Supervisor'
        ? _officeStudentNamesForSupervisor.toSet()
        : null;
    return classSchedules
        .where(
          (c) =>
              FirestoreService.isClassScheduleOf(
                rowStudentId: c.studentId,
                rowStudentName: c.studentName,
                studentId: studentId,
                studentName: studentName,
              ) &&
              (officeNames == null || officeNames.contains(c.studentName)),
        )
        .toList();
  }

  /// Replaces this student's saved weekly class schedule with [rows] —
  /// called when a supervisor edits and generates a DTR/Accomplishment
  /// Report, so the schedule is remembered for next time instead of having
  /// to be re-typed every month.
  ///
  /// Returns whether it was saved. When it wasn't, the rows are still kept
  /// for the rest of this session, so the grid stays filled in, and the
  /// caller says they won't be there next time.
  ///
  /// One save at a time per student: a second one asked for meanwhile waits
  /// for the first, so their rows can't both be left behind.
  Future<bool> saveClassScheduleForStudent(
    String studentId,
    String studentName,
    List<ClassScheduleEntry> rows,
  ) {
    final key = studentId.isNotEmpty ? studentId : studentName;
    final before = _classScheduleSaves[key] ?? Future<bool>.value(true);
    late final Future<bool> save;
    save = before
        .then((_) => _replaceClassSchedule(studentId, studentName, rows))
        .whenComplete(() {
          if (identical(_classScheduleSaves[key], save)) {
            _classScheduleSaves.remove(key);
          }
        });
    _classScheduleSaves[key] = save;
    return save;
  }

  Future<bool> _replaceClassSchedule(
    String studentId,
    String studentName,
    List<ClassScheduleEntry> rows,
  ) async {
    _firestoreService ??= FirestoreService();
    bool others(ClassScheduleEntry c) => !FirestoreService.isClassScheduleOf(
      rowStudentId: c.studentId,
      rowStudentName: c.studentName,
      studentId: studentId,
      studentName: studentName,
    );
    var saved = true;
    var kept = rows;
    try {
      kept = await _firestoreService!.replaceClassSchedule(
        studentId,
        studentName,
        rows,
      );
    } catch (error) {
      debugPrint('Failed to save the class schedule: $error');
      saved = false;
    }
    // By student, not by what was here before: the live query may have
    // delivered the new rows already.
    classSchedules = [...classSchedules.where(others), ...kept];
    _notify();
    return saved;
  }

  /// The most recent evaluation already on file for a student + term
  /// (so a supervisor can see/edit what was already submitted).
  Evaluation? existingEvaluationFor(String studentName, String term) {
    final matches = filteredEvaluations
        .where((e) => e.studentName == studentName && e.term == term)
        .toList();
    if (matches.isEmpty) return null;
    matches.sort((a, b) => (b.createdAt ?? '').compareTo(a.createdAt ?? ''));
    return matches.first;
  }

  /// Create or update a performance evaluation.
  Future<bool> saveEvaluation(Evaluation evaluation) async {
    _firestoreService ??= FirestoreService();
    final nowIso = DateTime.now().toIso8601String();
    try {
      Evaluation savedEvaluation;
      if (evaluation.id.isEmpty) {
        // New evaluation: stamp createdAt/academicYear, then persist. It
        // gets its id here, not from Firestore, so the copy kept in memory
        // is the saved one: saving or sending it again updates that record
        // instead of making a second.
        final withCreated = Evaluation(
          id: _newDocId(),
          studentId: evaluation.studentId,
          studentName: evaluation.studentName,
          office: evaluation.office,
          term: evaluation.term,
          periodCovered: evaluation.periodCovered,
          dateOfRating: evaluation.dateOfRating,
          eligibleForRehire: evaluation.eligibleForRehire,
          ratings: evaluation.ratings,
          overallRating: evaluation.overallRating,
          departmentHeadComments: evaluation.departmentHeadComments,
          supervisorId: evaluation.supervisorId,
          supervisorName: evaluation.supervisorName,
          verifiedDtrHours: evaluation.verifiedDtrHours,
          approvedReportCount: evaluation.approvedReportCount,
          status: evaluation.status,
          academicYear: academicYear,
          createdAt: nowIso,
          updatedAt: nowIso,
        );
        await _firestoreService!.setEvaluation(withCreated);
        // The live query usually has it already.
        evaluations = AppState._withAdded(
          evaluations,
          withCreated,
          (e) => e.id,
        );
        savedEvaluation = withCreated;
      } else {
        final updated = evaluation.copyWith(updatedAt: nowIso);
        await _firestoreService!.setEvaluation(updated);
        evaluations = evaluations
            .map((e) => e.id == updated.id ? updated : e)
            .toList();
        savedEvaluation = updated;
      }

      // Notify the student assistant that their evaluation result is ready.
      if (savedEvaluation.status == 'Submitted') {
        String? recipientUserId;
        try {
          final student = students.firstWhere(
            (s) => s.id == savedEvaluation.studentId,
          );
          recipientUserId = student.userId;
        } catch (_) {
          recipientUserId = null;
        }
        // Fall back to matching by name if the student record lookup
        // didn't resolve a linked user account.
        if (recipientUserId == null || recipientUserId.isEmpty) {
          try {
            final matchedUser = users.firstWhere(
              (u) =>
                  u.role == 'Student Assistant' &&
                  u.name == savedEvaluation.studentName,
            );
            recipientUserId = matchedUser.id;
          } catch (_) {
            recipientUserId = null;
          }
        }

        if (recipientUserId != null && recipientUserId.isNotEmpty) {
          final band = EvaluationCriteria.bandLabel(
            savedEvaluation.overallRating,
          );
          _addNotification(
            AppNotification(
              id: 'n_${DateTime.now().millisecondsSinceEpoch}_$recipientUserId',
              userId: recipientUserId,
              title: 'Performance Evaluation Available',
              message:
                  'Your performance evaluation for ${savedEvaluation.term} '
                  '(${savedEvaluation.periodCovered}) is ready. Overall '
                  'rating: ${savedEvaluation.overallRating} — $band.',
              type: 'evaluation',
              createdAt: _formattedToday(),
            ),
          );
        }
      }

      _notify();
      return true;
    } catch (e) {
      debugPrint('Failed to save evaluation in Firestore: $e');
      return false;
    }
  }
}
