import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../documents/document_format.dart';
import '../models/models.dart';
import '../services/application_form_document_service.dart';
import '../services/supabase_storage_service.dart';
import '../theme/app_snackbar.dart';
import '../utils/document_kind.dart';
import '../utils/save_file.dart';
import 'document_preview.dart';
import 'word_copy_menu.dart';

/// File name to use when previewing or downloading [app]'s filled Application
/// Form: the stored file's name (a PDF, or a Word file for a form sent before
/// the forms became PDFs), else a PDF's.
String applicationFormFileName(Application app) {
  final saved = app.applicationFormDoc?.fileName.trim() ?? '';
  if (saved.isNotEmpty) return saved;
  final rawName = app.applicantName.trim().isEmpty
      ? 'applicant'
      : app.applicantName.trim();
  final safe = rawName
      .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '')
      .toLowerCase();
  return 'application-form-${safe.isEmpty ? 'applicant' : safe}'
      '.${kGeneratedFormat.extension}';
}

/// The format [app]'s Application Form is in, from its file name.
DocumentFormat _formatOf(Application app) =>
    documentKindForName(applicationFormFileName(app)) == DocumentKind.docx
    ? DocumentFormat.word
    : DocumentFormat.pdf;

/// A Word form saved before the template was fixed is repaired; anything
/// else is returned as it is.
Uint8List _repaired(Application app, Uint8List bytes) =>
    _formatOf(app) == DocumentFormat.word
    ? ApplicationFormDocumentService.repairDocument(bytes)
    : bytes;

/// Loads the bytes of [app]'s filled Application Form, in the format its
/// [applicationFormFileName] says. Prefers the stored file when present,
/// falling back to making it again from [app.applicationForm] (in that same
/// format) when offline/unavailable or when only structured data was saved.
Future<Uint8List> loadFilledApplicationFormBytes(Application app) async {
  final doc = app.applicationFormDoc;
  if (doc != null) {
    if (doc.bytes != null && doc.bytes!.isNotEmpty) {
      return _repaired(app, doc.bytes!);
    }
    final hasPath = doc.storagePath?.trim().isNotEmpty == true;
    final hasUrl = doc.downloadUrl?.trim().isNotEmpty == true;
    if (hasPath || hasUrl) {
      try {
        return _repaired(
          app,
          await SupabaseStorageService.instance.fetchDocumentBytes(
            path: doc.storagePath,
            storedUrl: doc.downloadUrl,
          ),
        );
      } catch (_) {
        if (app.applicationForm == null) rethrow;
      }
    }
  }
  final form = app.applicationForm;
  if (form != null) {
    final generated = await const ApplicationFormDocumentService()
        .generateApplicationForm(
          data: form,
          applicationId: app.id,
          format: _formatOf(app),
        );
    if (generated.bytes != null && generated.bytes!.isNotEmpty) {
      return generated.bytes!;
    }
  }
  throw StateError('No filled Application Form is available for this applicant.');
}

/// Opens the filled Application Form in the in-app document viewer (which
/// also includes a Download button). [wordCopy] adds the Head's and the
/// Admin's "Word copy (for corrections)".
Future<void> previewFilledApplicationForm(
  BuildContext context,
  Application app, {
  DocumentBytesLoader? loader,
  WordCopy? wordCopy,
}) => showDialog<void>(
  context: context,
  builder: (_) => DocumentPreviewDialog(
    fileName: applicationFormFileName(app),
    loader: loader ?? () => loadFilledApplicationFormBytes(app),
    wordCopy: wordCopy,
  ),
);

/// Saves the filled Application Form on this device.
Future<void> downloadFilledApplicationForm(
  BuildContext context,
  Application app, {
  DocumentBytesLoader? loader,
}) async {
  final fileName = applicationFormFileName(app);
  try {
    final bytes = await (loader?.call() ?? loadFilledApplicationFormBytes(app));
    if (!context.mounted) return;
    final outcome = await saveGeneratedFile(
      context,
      fileName: fileName,
      bytes: bytes,
    );
    if (outcome != SaveOutcome.unsupported && context.mounted) {
      AppSnackBar.success(context, 'Downloaded $fileName');
    }
  } catch (e) {
    if (context.mounted) {
      AppSnackBar.error(context, 'Could not download Application Form: $e');
    }
  }
}
