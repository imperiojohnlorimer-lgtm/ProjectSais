import 'dart:convert';
import 'dart:typed_data';

import 'package:projectsais/documents/pdf/pdf_kit.dart';

/// Makes PDFs without compression for the rest of the test, so their text
/// can be searched with [pdfText].
void uncompressedPdfs(void Function(void Function()) addTearDown) {
  PdfKit.compress = false;
  addTearDown(() => PdfKit.compress = true);
}

/// The text written with the standard fonts in an uncompressed PDF, each
/// piece separated by one space: good enough to look for a name or a date.
/// Text in the fallback font (hex glyph ids) is left out.
String pdfText(Uint8List bytes) {
  final raw = latin1.decode(bytes, allowInvalid: true);
  final out = StringBuffer();
  final strings = RegExp(r'\(((?:\\.|[^\\)])*)\)');
  for (final block in RegExp(r'\bBT\b(.*?)\bET\b', dotAll: true)
      .allMatches(raw)) {
    for (final m in strings.allMatches(block.group(1)!)) {
      out
        ..write(_unescape(m.group(1)!))
        ..write(' ');
    }
  }
  return out.toString().replaceAll(RegExp(r'\s+'), ' ');
}

String _unescape(String s) => s.replaceAllMapped(
  RegExp(r'\\([0-7]{1,3}|.)'),
  (m) {
    final c = m.group(1)!;
    if (RegExp(r'^[0-7]+$').hasMatch(c)) {
      return String.fromCharCode(int.parse(c, radix: 8));
    }
    return switch (c) {
      'n' => '\n',
      'r' => '\r',
      't' => '\t',
      'b' => '\b',
      'f' => '\f',
      _ => c,
    };
  },
);
