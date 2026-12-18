import 'package:flutter_test/flutter_test.dart';
import 'package:projectsais/documents/document_format.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/services/appointment_document_service.dart';

import 'support/pdf_text.dart';

final _applicant = User(
  id: 'u1',
  name: 'Applicant Sample',
  email: 'maria@example.com',
  role: 'Student',
  department: '',
  courseProgram: '',
  phone: '',
);

final _application = Application(
  id: 'app_u1',
  announcementId: 'ann1',
  announcementTitle: 'Hiring',
  applicantId: 'u1',
  applicantName: 'Applicant Sample',
  appliedAt: '2026-08-15',
  status: 'Approved',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Contract of Appointment is a one-page PDF with the details', () async {
    uncompressedPdfs(addTearDown);
    final doc = await const AppointmentDocumentService()
        .generateContractOfAppointment(
          application: _application,
          applicant: _applicant,
          officeName: 'Registrar',
          supervisorName: 'Supervisor Sample',
          supervisorRole: 'Supervisor',
          startDate: 'December 01, 2026',
          endDate: 'December 31, 2026',
        );
    expect(doc.fileName, endsWith('.pdf'));
    expect(doc.fileName, contains('contract-of-appointment'));
    final text = pdfText(doc.bytes!);
    expect(String.fromCharCodes(doc.bytes!.sublist(0, 5)), '%PDF-');
    expect(text, contains('CONTRACT OF APPOINTMENT'));
    expect(text, contains('Applicant Sample'));
    expect(text, contains('Registrar'));
    expect(text, contains('December 31, 2026'));
    expect(text, isNot(contains('{{')));
    final pages = RegExp(r'/Type\s*/Page\b').allMatches(
      String.fromCharCodes(doc.bytes!),
    );
    expect(pages.length, 1);
  });

  test('the Endorsement Letter PDF prints the term and the validity', () async {
    uncompressedPdfs(addTearDown);
    final doc = await const AppointmentDocumentService()
        .generateEndorsementLetter(
          application: _application,
          applicant: _applicant,
          supervisorName: 'Supervisor Sample',
          officeName: 'Registrar',
          campusName: 'Main Campus',
          studentId: '23B0626',
          courseProgram: 'BS Information Technology',
          termLabel: '1st Semester/ A.Y. 2026-2027',
          validityStart: 'December 01, 2026',
          validityEnd: 'December 31, 2026',
          endorsedByName: 'Head Sample',
        );
    expect(doc.fileName, endsWith('.pdf'));
    final text = pdfText(doc.bytes!);
    expect(text, contains('Applicant Sample'));
    expect(text, contains('23B0626'));
    expect(text, contains('1st Semester/ A.Y. 2026-2027'));
    expect(text, contains('December 01, 2026'));
    expect(text, contains('BS Information Technology'));
    expect(text, isNot(contains('{{')));
  });

  test('a blank Endorsement Letter field gets a line to write on', () async {
    uncompressedPdfs(addTearDown);
    final doc = await const AppointmentDocumentService()
        .generateEndorsementLetter(
          application: _application,
          applicant: _applicant,
          supervisorName: 'Supervisor Sample',
          officeName: 'Registrar',
          campusName: 'Main Campus',
          courseProgram: '  ',
        );
    expect(
      '____________'.allMatches(pdfText(doc.bytes!)).length,
      greaterThanOrEqualTo(6),
    );
  });

  test('the Word copy is still a Word file', () async {
    final doc = await const AppointmentDocumentService()
        .generateContractOfAppointment(
          application: _application,
          applicant: _applicant,
          officeName: 'Registrar',
          supervisorName: 'Supervisor Sample',
          supervisorRole: 'Supervisor',
          startDate: 'December 01, 2026',
          endDate: 'December 31, 2026',
          format: DocumentFormat.word,
        );
    expect(doc.fileName, endsWith('.docx'));
    expect(doc.bytes!.sublist(0, 4), [0x50, 0x4b, 0x03, 0x04]);
  });
}
