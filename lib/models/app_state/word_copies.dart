part of '../app_state.dart';

/// Whether this build counts as the website for Word copies; tests set it.
@visibleForTesting
bool? debugWordCopiesOnWeb;

/// Said under "Word copy (for corrections)" where the copy is made from the
/// records as they are now, which may have changed since the PDF was made.
const wordCopyFromCurrentRecords = 'Made now from the current records';

// ─── Word copies of the forms ─────────────────────
//
// Every form is made as a PDF. The Head and the Admin may still get a Word
// copy on the website, made on the spot from the current records, for a
// correction the form itself needs. Nothing stores a Word copy.
extension AppStateWordCopies on AppState {
  /// Whether "Word copy (for corrections)" is offered: the Head and the
  /// Admin, on the website only.
  bool get canUseWordCopies {
    final role = currentUser?.role;
    return (debugWordCopiesOnWeb ?? kIsWeb) &&
        (role == 'Head' || role == 'Admin');
  }

  /// The Word copy offered for an approved application's Contract of
  /// Appointment or Endorsement Letter that SAIS made ([doc]), or null when
  /// none is (not the Head/Admin on the website, another document, a file
  /// the student uploaded under that name, or the application is no longer
  /// approved). SAIS's own files are named "contract-of-appointment-..." and
  /// "endorsement-letter-...".
  WordCopy? wordCopyForApplicationDocument(
    Application app,
    ApplicationDocument doc,
  ) {
    if (!canUseWordCopies || !app.isApproved) return null;
    final name = doc.fileName.split('/').last.toLowerCase();
    final contract =
        doc.requirementName == 'Contract of Appointment' &&
        name.startsWith('contract-of-appointment-');
    final letter =
        doc.requirementName == 'Endorsement Letter' &&
        name.startsWith('endorsement-letter-');
    if (!contract && !letter) return null;
    return WordCopy(
      () => _approvalDocument(
        app,
        contract: contract,
        format: DocumentFormat.word,
      ),
      note: wordCopyFromCurrentRecords,
    );
  }

  /// The Word copy of a rehire's Contract of Appointment, dated as the
  /// stored one was made; null when none is offered or the student or the
  /// office can't be found.
  WordCopy? wordCopyForRehireContract(RehireRecord record) {
    if (!canUseWordCopies) return null;
    final user = users.where((u) => u.id == record.studentId).firstOrNull;
    final office = offices
        .where((o) => o.id == record.officeIds.firstOrNull)
        .firstOrNull;
    if (user == null || office == null) return null;
    final stored = documents
        .where((d) => d.id == record.contractDocumentId)
        .firstOrNull;
    final madeAt =
        DateTime.tryParse(stored?.uploadedAt ?? '')?.toLocal() ??
        DateTime.tryParse(record.decidedAt)?.toLocal() ??
        DateTime.now();
    return WordCopy(
      () => _rehireContractDocument(
        record,
        user,
        office,
        madeAt,
        format: DocumentFormat.word,
      ),
      note: wordCopyFromCurrentRecords,
    );
  }

  /// The Word copy for a payroll requirement's file ([ref], as
  /// `PayrollRequirementFile.ref`) when it's a Contract of Appointment or an
  /// Endorsement Letter SAIS made; null for anything else.
  WordCopy? wordCopyForFileRef(String ref) {
    if (!canUseWordCopies || ref.isEmpty) return null;
    for (final r in rehireRecords) {
      if (r.hasContract && (r.contractDocumentId == ref || r.id == ref)) {
        return wordCopyForRehireContract(r);
      }
    }
    for (final app in applications) {
      for (final doc in app.submittedDocuments) {
        final docRef = doc.id.isNotEmpty ? doc.id : doc.fileName;
        if (docRef == ref) {
          return wordCopyForApplicationDocument(app, doc);
        }
      }
    }
    return null;
  }

  /// The Word copy of a forwarded item the Head opens: a Performance
  /// Evaluation, made again from the evaluation it was sent from. Null for
  /// reports and DTRs (a DTR is fixed by returning it), or when the
  /// evaluation can't be found.
  WordCopy? wordCopyForForward(HeadForward forward) {
    if (!canUseWordCopies || forward.type != 'evaluation') return null;
    // The forward's id names the evaluation it came from; older forwards are
    // found by the stored file. Never another of the student's evaluations:
    // it could be another term's.
    final path = forward.storagePath ?? '';
    final evaluation =
        evaluations
            .where((e) => e.id.isNotEmpty && forward.id == 'evaluation_${e.id}')
            .firstOrNull ??
        evaluations
            .where((e) => path.isNotEmpty && e.headAttachmentPath == path)
            .firstOrNull;
    if (evaluation == null) return null;
    return WordCopy(
      () => const PerformanceEvaluationDocumentService()
          .generatePerformanceEvaluation(
            evaluation: evaluation,
            format: DocumentFormat.word,
          ),
      note: wordCopyFromCurrentRecords,
    );
  }

  /// The Word copy of [app]'s Application Form, made again from the answers
  /// the student sent. The 2x2 photo in it is the applicant's profile
  /// picture as it is now (the form keeps no copy of the one sent). Null
  /// when none is offered or the application has no saved answers.
  WordCopy? wordCopyForApplicationForm(Application app) {
    final form = app.applicationForm;
    if (!canUseWordCopies || form == null) return null;
    final avatar = users
        .where((u) => u.id == app.applicantId)
        .firstOrNull
        ?.avatar;
    // This runs on every card build: only look at the start of the picture
    // here, and decode it when the copy is made.
    final hasPhoto = _avatarPrefix.matchAsPrefix(avatar?.trim() ?? '') != null;
    return WordCopy(
      () {
        final photo = ApplicationFormDocumentService.decodeAvatarDataUri(
          avatar,
        );
        return const ApplicationFormDocumentService().generateApplicationForm(
          data: form,
          applicationId: app.id,
          photoBytes: photo?.bytes,
          photoExtension: photo?.ext,
          format: DocumentFormat.word,
        );
      },
      note: !hasPhoto
          ? 'Made from the answers sent; no 2x2 photo'
          : "Made from the answers sent; the photo is the applicant's "
                'profile picture now',
    );
  }
}

/// The start of a profile picture saved as a data URI that the Application
/// Form can use (see `ApplicationFormDocumentService.decodeAvatarDataUri`).
final _avatarPrefix = RegExp(
  r'data:image/(png|jpe?g|webp|gif);base64,',
  caseSensitive: false,
);
