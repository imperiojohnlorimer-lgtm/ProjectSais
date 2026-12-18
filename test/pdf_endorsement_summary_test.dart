import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/services/endorsement_document_service.dart';

import 'support/pdf_text.dart';

EndorsementData _data(int students) => EndorsementData(
  date: 'December 1, 2026',
  semester: '1st Semester',
  academicYear: '2026-2027',
  effectivePeriod: 'December 1, 2026, to December 31, 2026',
  batchLabel: 'BATCH 1',
  vpName: 'VICE P. EXAMPLE, PhD',
  campusDirectorName: 'Campus Director Name',
  headSwsName: 'Head of Welfare Name',
  preparedByName: 'Prepared By Name',
  preparedByTitle: 'Head, Student Assistantship',
  entries: [
    for (var i = 1; i <= students; i++)
      EndorsementEntry(
        saNumber: 'SA ${i.toString().padLeft(3, '0')}',
        name: 'Student $i',
        office: 'Registrar',
        supervisor: 'Supervisor $i',
      ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Endorsement Summary is a PDF greeting the VP by surname', () async {
    uncompressedPdfs(addTearDown);
    final doc = await const EndorsementDocumentService().generateEndorsement(
      data: _data(2),
    );
    expect(doc.fileName, startsWith('endorsement-summary-'));
    expect(doc.fileName, endsWith('.pdf'));
    final text = pdfText(doc.bytes!);
    expect(text, contains('Dear VP Example:'));
    expect(text, contains('SA 002 Student 2'));
    expect(text, contains('Supervisor 1'));
    expect(text, contains('BATCH 1'));
  });

  test('a long list runs on with its heading repeated', () async {
    uncompressedPdfs(addTearDown);
    final doc = await const EndorsementDocumentService().generateEndorsement(
      data: _data(60),
    );
    final raw = latin1.decode(doc.bytes!);
    expect(RegExp(r'/Type\s*/Page\b').allMatches(raw).length, greaterThan(1));
    final text = pdfText(doc.bytes!);
    expect(
      'Name of Student Assistant'.allMatches(text).length,
      greaterThan(1),
    );
    expect(text, contains('SA 060 Student 60'));
  });
}
