// Every form SAIS makes is a PDF now (see lib/documents/document_format.dart).
// A page that writes the Word media type itself, or asks for the "docx"
// type by name, would label a made PDF as a Word file again. Uploads and
// downloads take their type from the file's own name instead
// (SupabaseStorageService.contentTypeForFileName).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Files allowed to name the Word type: the report upload, which takes a
/// student's own Word file.
const _allowed = {'lib/screens/reports/reports_screen.dart'};

void main() {
  test('only the services and the report upload name the Word type', () {
    final offenders = <String>[];
    final patterns = [
      'wordprocessingml',
      RegExp(r'''contentTypeForExtension\(\s*['"]docx['"]'''),
    ];
    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll(r'\', '/');
      if (path.startsWith('lib/services/') || _allowed.contains(path)) {
        continue;
      }
      final text = entity.readAsStringSync();
      for (final pattern in patterns) {
        if (pattern.allMatches(text).isNotEmpty) {
          offenders.add('$path ($pattern)');
        }
      }
    }
    expect(offenders, isEmpty);
  });
}
