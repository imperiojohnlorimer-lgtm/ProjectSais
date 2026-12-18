import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../theme/app_snackbar.dart';
import 'document_kind.dart';
import 'web_download_stub.dart'
    if (dart.library.html) 'web_download.dart'
    as web_download;

/// How a made or stored file reached the person.
enum SaveOutcome {
  /// The browser downloaded it.
  downloaded,

  /// The phone's share sheet opened (save to Files, Drive, send …).
  shared,

  /// This build can't save this kind of file; the person was told.
  unsupported,
}

/// Saves [bytes] as [fileName] on this device, the one way every page uses:
///
/// - the website downloads it;
/// - the Android (and iPhone) app opens the share sheet for a PDF, so it can
///   be saved to Files, Drive or sent on;
/// - any other file on the app says to use the website (Word files, pictures
///   and spreadsheets can't be handed over there yet).
///
/// A [context] still mounted gets a message when nothing was saved.
Future<SaveOutcome> saveGeneratedFile(
  BuildContext? context, {
  required String fileName,
  required Uint8List bytes,
}) async {
  final saver = debugFileSaver;
  if (saver != null) return saver(fileName, bytes);
  if (kIsWeb) {
    web_download.WebDownloadUtils.downloadBytes(fileName, bytes);
    return SaveOutcome.downloaded;
  }
  final phone =
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  if (phone && documentKindForName(fileName) == DocumentKind.pdf) {
    await Printing.sharePdf(bytes: bytes, filename: fileName);
    return SaveOutcome.shared;
  }
  if (context != null && context.mounted) {
    AppSnackBar.info(
      context,
      'This file can be downloaded from the SAIS website '
      '(sais-6168b.web.app).',
    );
  }
  return SaveOutcome.unsupported;
}

/// Tests replace the saving step with this.
@visibleForTesting
Future<SaveOutcome> Function(String fileName, Uint8List bytes)? debugFileSaver;

/// Opens a PDF in the phone's own viewer (Android's print preview, which
/// also offers "Save as PDF"). The app can't draw a PDF itself.
Future<void> openPdfOnDevice(Uint8List bytes, String fileName) =>
    Printing.layoutPdf(onLayout: (_) async => bytes, name: fileName);
