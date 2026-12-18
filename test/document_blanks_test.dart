import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/documents/document_format.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/services/appointment_document_service.dart';
import 'package:projectsais/services/endorsement_document_service.dart';
import 'package:projectsais/services/firestore_service.dart';
import 'package:projectsais/services/performance_evaluation_document_service.dart';
import 'package:projectsais/services/screening_document_service.dart';

import 'support/account_writes.dart';

/// The generated documents leave no blank the system can fill: dates, the
/// term and the officials are printed, and no template token is left.
class _Store extends FirestoreService with AccountWrites {}

String _xml(ApplicationDocument doc) {
  final archive = ZipDecoder().decodeBytes(doc.bytes!);
  return utf8.decode(
    archive.findFile('word/document.xml')!.content as List<int>,
  );
}

final _applicant = User(
  id: 'u1',
  name: 'Maria Santos',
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
  applicantName: 'Maria Santos',
  appliedAt: '2026-08-15',
  status: 'Approved',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Endorsement Letter', () {
    test('prints the term and the validity dates', () async {
      final doc = await const AppointmentDocumentService()
          .generateEndorsementLetter(
            application: _application,
            applicant: _applicant,
            supervisorName: 'Jane Cruz',
            officeName: 'Registrar',
            campusName: 'Main Campus',
            studentId: '23B0626',
            courseProgram: 'BS Information Technology',
            termLabel: '1st Semester/ A.Y. 2026-2027',
            validityStart: 'December 01, 2026',
            validityEnd: 'December 31, 2026',
            endorsedByName: 'John Lori',
            format: DocumentFormat.word,
          );
      final xml = _xml(doc);
      expect(xml, contains('1st Semester/ A.Y. 2026-2027'));
      expect(xml, isNot(contains('2025-2026')));
      expect(xml, contains('December 01, 2026'));
      expect(xml, contains('December 31, 2026'));
      expect(xml, contains('BS Information Technology'));
      expect(xml, isNot(contains('{{')));
    });

    test('a field saved empty gets a line to write on, not a gap', () async {
      final doc = await const AppointmentDocumentService()
          .generateEndorsementLetter(
            application: _application,
            applicant: _applicant,
            supervisorName: 'Jane Cruz',
            officeName: 'Registrar',
            campusName: 'Main Campus',
            courseProgram: '  ',
            format: DocumentFormat.word,
          );
      final xml = _xml(doc);
      // Course, year, contact, validity, term, endorser contact and email.
      expect('____________'.allMatches(xml).length, greaterThanOrEqualTo(6));
      expect(xml, isNot(contains('{{')));
    });
  });

  test('the contract names the office alone when there is no department', () async {
    final doc = await const AppointmentDocumentService()
        .generateContractOfAppointment(
          application: _application,
          applicant: _applicant,
          officeName: 'Registrar',
          supervisorName: 'Jane Cruz',
          supervisorRole: 'Supervisor',
          startDate: 'December 01, 2026',
          endDate: 'December 31, 2026',
          format: DocumentFormat.word,
        );
    final xml = _xml(doc);
    expect(xml, contains('Registrar'));
    expect(xml, isNot(contains('Registrar (')));
    expect(xml, contains('December 31, 2026'));
    expect(xml, isNot(contains('{{')));
  });

  test('the Endorsement Summary greets the VP by surname', () async {
    final doc = await const EndorsementDocumentService().generateEndorsement(
      data: const EndorsementData(
        date: 'December 1, 2026',
        semester: '1st Semester',
        academicYear: '2026–2027',
        effectivePeriod: 'December 1, 2026, to December 31, 2026',
        batchLabel: 'BATCH 1',
        vpName: 'MARVIN P. PLATA, MAN, RN, RM',
        campusDirectorName: 'DIRECTOR NAME',
        headSwsName: 'EMELITA R. RODELAS, RGC',
        preparedByName: 'John Lori',
        preparedByTitle: 'Head, Student Assistantship',
        entries: [
          EndorsementEntry(
            saNumber: 'SA 001',
            name: 'Maria Santos',
            office: 'Registrar',
            supervisor: 'Jane Cruz',
          ),
        ],
      ),
      format: DocumentFormat.word,
    );
    final xml = _xml(doc);
    expect(xml, contains('VP Plata:'));
    expect(xml, contains('DIRECTOR NAME'));
    expect(xml, isNot(contains('{{')));
  });

  test('the Interview form prints readable dates and the saved officials', () async {
    final doc = await const ScreeningDocumentService().generateScreeningResult(
      record: const ScreeningRecord(
        id: 's1',
        applicationId: 'app_u1',
        applicantId: 'u1',
        fullName: 'Maria Santos',
        studentNumber: '23B0626',
        academicProgram: 'BSIT',
        yearLevel: '3rd Year',
        permanentAddress: 'Boac',
        presentAddress: '',
        contactInformation: '0917 123 4567',
        targetOfficeId: 'o1',
        targetOfficeName: 'Registrar',
        skills: {},
        skillNotes: {},
        overall: {},
        overallNotes: {},
        recommendation: 'Recommended',
        interviewerName: 'John Lori',
        interviewerDate: '2026-11-30',
        notedByName: 'John Lori',
        notedByTitle: 'Head of Student Assistantship',
        generalNotes: '',
      ),
      academicYear: '2026-2027',
      signatories: const EndorsementSignatories(
        vpName: 'ANA REYES, PHD',
        headSwsName: 'PEDRO CRUZ',
      ),
      format: DocumentFormat.word,
    );
    final xml = _xml(doc);
    expect(xml, contains('November 30, 2026'));
    expect(xml, isNot(contains('2026-11-30')));
    expect(xml, contains('ANA REYES, PHD'));
    expect(xml, contains('VP Reyes,'));
    expect(xml, contains('Thru: PEDRO CRUZ'));
    expect(xml, isNot(contains('PLATA')));
    expect(xml, isNot(contains('{{')));
  });

  test('the Performance Evaluation prints the date of rating in words', () async {
    final doc = await const PerformanceEvaluationDocumentService()
        .generatePerformanceEvaluation(
          evaluation: Evaluation(
            id: 'e1',
            studentId: 's1',
            studentName: 'Maria Santos',
            office: 'Registrar',
            term: 'First Semester',
            periodCovered: 'August to December 2026',
            dateOfRating: '2026-12-01',
            eligibleForRehire: true,
            ratings: const {},
            overallRating: 8,
            departmentHeadComments: '',
            supervisorId: 'sup1',
            supervisorName: 'Jane Cruz',
          ),
          format: DocumentFormat.word,
        );
    final xml = _xml(doc);
    expect(xml, contains('December 01, 2026'));
    expect(xml, isNot(contains('{{')));
  });

  test('saved dates print in words; other text is kept', () {
    expect(
      AppointmentDocumentService.formatSavedDate('2026-12-01'),
      'December 01, 2026',
    );
    expect(
      AppointmentDocumentService.formatSavedDate('2026-12-01T08:00:00.000Z'),
      'December 01, 2026',
    );
    expect(AppointmentDocumentService.formatSavedDate('12/1/2026'), '12/1/2026');
    expect(AppointmentDocumentService.formatSavedDate(''), '');
  });

  group('appointmentPeriod', () {
    AppState state(String year, String semester) =>
        AppState(firestoreService: _Store())
          ..academicYear = year
          ..academicSemester = semester;

    test('runs from today to the end of the current term', () {
      final p = state(
        '2026-2027',
        '1st Semester',
      ).appointmentPeriod(now: DateTime(2026, 12, 1, 9));
      expect(p.start, DateTime(2026, 12, 1));
      expect(p.end, DateTime(2026, 12, 31));
      expect(p.semester, '1st Semester');
      expect(p.academicYear, '2026-2027');
    });

    test('starts on the term\'s first day when that is still ahead', () {
      final p = state(
        '2026-2027',
        '2nd Semester',
      ).appointmentPeriod(now: DateTime(2026, 12, 1));
      expect(p.start, DateTime(2027, 1, 1));
      expect(p.end, DateTime(2027, 5, 31));
    });

    test('moves to the next regular term when the settings are behind', () {
      // 2nd Semester ended May 31; Summer is skipped.
      final p = state(
        '2025-2026',
        '2nd Semester',
      ).appointmentPeriod(now: DateTime(2026, 6, 10));
      expect(p.semester, '1st Semester');
      expect(p.academicYear, '2026-2027');
      expect(p.start, DateTime(2026, 8, 1));
      expect(p.end, DateTime(2026, 12, 31));
    });

    test('catches up over several terms', () {
      final p = state(
        '2024-2025',
        '1st Semester',
      ).appointmentPeriod(now: DateTime(2026, 2, 3));
      expect(p.semester, '2nd Semester');
      expect(p.academicYear, '2025-2026');
      expect(p.start, DateTime(2026, 2, 3));
      expect(p.end, DateTime(2026, 5, 31));
    });

    test('a Summer term set in the settings and still running is used', () {
      final p = state(
        '2025-2026',
        'Summer',
      ).appointmentPeriod(now: DateTime(2026, 6, 15));
      expect(p.semester, 'Summer');
      expect(p.end, DateTime(2026, 7, 31));
    });
  });
}
