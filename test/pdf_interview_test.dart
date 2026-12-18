import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:projectsais/documents/document_format.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/services/screening_document_service.dart';

import 'support/pdf_text.dart';

const _record = ScreeningRecord(
  id: 's1',
  applicationId: 'app_u1',
  applicantId: 'u1',
  fullName: 'Candidate Q. Sample',
  studentNumber: '23B0626',
  academicProgram: 'BSIT',
  yearLevel: '3rd Year',
  permanentAddress: 'Boac, Marinduque',
  presentAddress: '',
  contactInformation: '0917 123 4567',
  targetOfficeId: 'o1',
  targetOfficeName: "Registrar's Office",
  skills: {
    'Communication Skills': 5,
    'Technical Proficiency': 4,
    'Teamwork & Collaboration': 3,
  },
  skillNotes: {'Communication Skills': 'Speaks clearly & calmly'},
  overall: {'Overall Impression': 4},
  overallNotes: {},
  recommendation: 'Recommended with Reservations',
  interviewerName: 'Interviewer Sample',
  interviewerDate: '2026-11-30',
  notedByName: 'Noted C. Sample',
  notedByTitle: 'Head, Student Assistantship',
  generalNotes: '',
);

const _signatories = EndorsementSignatories(
  vpName: 'VICE P. EXAMPLE, PHD',
  headSwsName: 'WELFARE PLACEHOLDER',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Interview form is a PDF with the form and the letter', () async {
    uncompressedPdfs(addTearDown);
    final doc = await const ScreeningDocumentService().generateScreeningResult(
      record: _record,
      academicYear: '2026-2027',
      signatories: _signatories,
    );
    expect(doc.fileName, 'interview-assessment-form-candidate-q-sample.pdf');
    final bytes = doc.bytes!;
    expect(latin1.decode(bytes.sublist(0, 5)), '%PDF-');
    expect(
      RegExp(r'/Type\s*/Page\b').allMatches(latin1.decode(bytes)).length,
      2,
    );
    final text = pdfText(bytes);
    for (final expected in [
      'Interview and Assessment Form',
      'Academic Year 2026-2027',
      'Candidate Q. Sample',
      '23B0626',
      'Boac, Marinduque',
      "Registrar's Office",
      'Technical Proficiency (e.g., MS Office, equipment)',
      'Speaks clearly & calmly',
      'Overall Score: 4.0 / 5.0',
      'Recommended with Reservations',
      'Date: November 30, 2026',
      'VICE P. EXAMPLE, PHD',
      'Thru: WELFARE PLACEHOLDER',
      'Dear VP Example,',
      'Noted C. Sample',
    ]) {
      expect(text, contains(expected), reason: expected);
    }
    expect(text, contains('Paste your'));
    expect(text, isNot(contains('{{')));
  });

  test('the photo goes into the box', () async {
    uncompressedPdfs(addTearDown);
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
    );
    final doc = await const ScreeningDocumentService().generateScreeningResult(
      record: _record,
      academicYear: '2026-2027',
      signatories: _signatories,
      photoBytes: Uint8List.fromList(png),
      photoExtension: 'png',
    );
    expect(pdfText(doc.bytes!), isNot(contains('Paste your')));
  });

  test('a Word copy is still a Word file', () async {
    final doc = await const ScreeningDocumentService().generateScreeningResult(
      record: _record,
      academicYear: '2026-2027',
      signatories: _signatories,
      format: DocumentFormat.word,
    );
    expect(doc.fileName, endsWith('.docx'));
    expect(doc.bytes!.sublist(0, 2), [0x50, 0x4b]);
  });
}
