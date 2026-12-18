// Makes every generated form twice, as a PDF and as a Word file, from
// made-up sample data (long names, many rows, odd characters), so the two
// can be compared side by side. See README.md.
//
//     flutter test tool/pdf_forms/pdf_forms_test.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:projectsais/documents/document_format.dart';
import 'package:projectsais/models/models.dart';

import 'samples.dart';

final _out = Directory(
  Platform.environment['PDF_FORMS_OUT'] ?? 'tool/pdf_forms/out',
);

Future<void> _write(String name, ApplicationDocument doc) async {
  final bytes = doc.bytes!;
  final file = File('${_out.path}/$name.${doc.fileName.split('.').last}');
  await file.writeAsBytes(bytes);
  // ignore: avoid_print
  print('${file.path}  ${(bytes.length / 1024).toStringAsFixed(0)} KB');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => _out.createSync(recursive: true));

  final only = Platform.environment['PDF_FORMS_ONLY']?.split(',');
  for (final sample in samples) {
    if (only != null && !only.contains(sample.name)) continue;
    for (final format in DocumentFormat.values) {
      test('${sample.name} (${format.name})', () async {
        await _write(
          '${sample.name}-${format == DocumentFormat.pdf ? 'pdf' : 'word'}',
          await sample.make(format),
        );
      });
    }
  }
}
