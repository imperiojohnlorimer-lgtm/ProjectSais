import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:projectsais/documents/document_format.dart';
import 'package:projectsais/models/application_form.dart';
import 'package:projectsais/services/application_form_document_service.dart';

/// Word refuses a .docx whose XML binds a prefix other than `xml` to the XML
/// namespace (`d8p1:space="preserve" xmlns:d8p1="…/XML/1998/namespace"`),
/// and so did the in-app preview. The Application Form template had 85 of
/// them, so every filled form came out unreadable.
const _xmlNs = 'http://www.w3.org/XML/1998/namespace';

String _part(Uint8List docx, String name) => utf8.decode(
  ZipDecoder().decodeBytes(docx).findFile(name)!.content as List<int>,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the template binds no other prefix to the XML namespace', () async {
    final bytes = (await rootBundle.load(
      ApplicationFormDocumentService.templateAssetPath,
    )).buffer.asUint8List();
    for (final file in ZipDecoder().decodeBytes(bytes)) {
      if (!file.isFile || !file.name.endsWith('.xml')) continue;
      final xml = utf8.decode(file.content as List<int>);
      expect(xml, isNot(contains('="$_xmlNs"')), reason: file.name);
      // ...and every space="preserve" is the plain xml: one.
      final prefixes = {
        for (final m in RegExp(r'\s([\w.-]+):space="preserve"').allMatches(xml))
          m.group(1),
      };
      expect(prefixes.difference({'xml'}), isEmpty, reason: file.name);
    }
  });

  test('a filled form carries no such binding', () async {
    final doc = await const ApplicationFormDocumentService()
        .generateApplicationForm(
          data: const ApplicationFormData(
            surname: 'Tes',
            firstName: 'Lor',
            academicYear: '2026-2027',
            reasonsForAvailing: 'To help my family.\nTo gain experience.',
          ),
          applicationId: 'app_1',
          photoBytes: Uint8List.fromList(List.filled(64, 1)),
          photoExtension: 'jpeg',
          format: DocumentFormat.word,
        );
    final xml = _part(doc.bytes!, 'word/document.xml');
    expect(xml, isNot(contains(_xmlNs)));
    expect(xml, contains('xml:space="preserve"'));
    expect(xml, isNot(contains('{{')));
  });

  test('repairs the prefixes and drops their declarations', () {
    const broken =
        '<w:t d8p1:space="preserve" xmlns:d8p1="$_xmlNs">A</w:t>'
        '<w:t d5p1:space="preserve" xmlns:d5p1="$_xmlNs">B</w:t>'
        '<w:t xml:space="preserve">C</w:t>';
    expect(
      ApplicationFormDocumentService.repairXmlPrefixes(broken),
      '<w:t xml:space="preserve">A</w:t>'
      '<w:t xml:space="preserve">B</w:t>'
      '<w:t xml:space="preserve">C</w:t>',
    );
  });

  test('repairs a form saved with the old template', () {
    final archive = Archive();
    final broken = utf8.encode(
      '<w:document><w:body><w:p><w:r>'
      '<w:t d8p1:space="preserve" xmlns:d8p1="$_xmlNs">Lor Tes</w:t>'
      '</w:r></w:p></w:body></w:document>',
    );
    archive.addFile(ArchiveFile('word/document.xml', broken.length, broken));
    final image = List<int>.filled(10, 7);
    archive.addFile(ArchiveFile('word/media/image1.png', image.length, image));
    final docx = Uint8List.fromList(ZipEncoder().encode(archive));

    final fixed = ApplicationFormDocumentService.repairDocument(docx);
    expect(
      _part(fixed, 'word/document.xml'),
      contains('<w:t xml:space="preserve">Lor Tes</w:t>'),
    );
    expect(
      ZipDecoder().decodeBytes(fixed).findFile('word/media/image1.png')!.content,
      image,
    );
  });

  test('leaves a sound file, or something that is not a zip, as it is', () {
    final archive = Archive();
    final ok = utf8.encode('<w:t xml:space="preserve">A</w:t>');
    archive.addFile(ArchiveFile('word/document.xml', ok.length, ok));
    final docx = Uint8List.fromList(ZipEncoder().encode(archive));
    expect(identical(ApplicationFormDocumentService.repairDocument(docx), docx),
        isTrue);
    final junk = Uint8List.fromList([1, 2, 3]);
    expect(identical(ApplicationFormDocumentService.repairDocument(junk), junk),
        isTrue);
  });
}
