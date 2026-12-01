import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// The XML namespace (the one `xml:space` belongs to). XML allows only the
/// prefix `xml` for it. A Word part that binds another prefix to it
/// (`<w:t d8p1:space="preserve" xmlns:d8p1="…">`, as the Application Form
/// template did until December 2026) makes Word refuse the whole file, and
/// the in-app preview fail.
const _xmlNamespace = 'http://www.w3.org/XML/1998/namespace';

final _binding = RegExp(
  '\\s+xmlns:([A-Za-z_][\\w.-]*)="${RegExp.escape(_xmlNamespace)}"',
);

/// [xml] with every other prefix bound to the XML namespace turned back into
/// `xml:`, and those bindings removed. Unchanged when there are none.
String repairXmlNamespacePrefixes(String xml) {
  final prefixes = {for (final m in _binding.allMatches(xml)) m.group(1)!}
    ..remove('xml');
  if (prefixes.isEmpty) return xml;
  var fixed = xml.replaceAll(_binding, '');
  for (final prefix in prefixes) {
    fixed = fixed.replaceAllMapped(
      RegExp('(\\s)${RegExp.escape(prefix)}:([\\w.-]+=)'),
      (m) => '${m.group(1)}xml:${m.group(2)}',
    );
  }
  return fixed;
}

/// [docx] with [repairXmlNamespacePrefixes] applied to its XML parts. Returns
/// [docx] itself when nothing needs fixing or it can't be read, so it is
/// safe on any file. Only the XML parts are unpacked; pictures are copied.
Uint8List repairDocx(Uint8List docx) {
  try {
    final archive = ZipDecoder().decodeBytes(docx);
    final fixedParts = <String, List<int>>{};
    for (final file in archive) {
      if (!file.isFile) continue;
      if (!file.name.endsWith('.xml') && !file.name.endsWith('.rels')) {
        continue;
      }
      final xml = utf8.decode(file.content as List<int>);
      final fixed = repairXmlNamespacePrefixes(xml);
      if (fixed != xml) fixedParts[file.name] = utf8.encode(fixed);
    }
    if (fixedParts.isEmpty) return docx;
    final out = Archive();
    for (final file in archive) {
      if (!file.isFile) continue;
      final fixed = fixedParts[file.name];
      out.addFile(
        fixed == null ? file : ArchiveFile(file.name, fixed.length, fixed),
      );
    }
    return Uint8List.fromList(ZipEncoder().encode(out));
  } catch (_) {
    return docx;
  }
}
