import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:projectsais/documents/document_format.dart';
import 'package:projectsais/models/dtr_accomplishment_report.dart';
import 'package:projectsais/services/dtr_accomplishment_report_document_service.dart';

import 'support/pdf_text.dart';

const _data = DtrAccomplishmentReportData(
  studentId: 'student_1',
  studentName: 'Charlie A. Sample',
  department: 'Registrar',
  studentSignatureName: 'EDITED STUDENT NAME',
  supervisorName: 'EDITED SUPERVISOR NAME',
  approverName: 'EDITED APPROVER NAME',
  monthYearLabel: 'September 01–30, 2026',
  days: [
    DtrDayEntry(
      day: 1,
      amIn: '7:58 AM',
      amOut: '12:00 PM',
      totalHours: 4,
      note: 'Filed the enrollment forms',
    ),
  ],
  classSchedule: [
    DtrClassScheduleEntry(
      course: 'IT 101',
      units: '3',
      monday: '8:00-9:30 AM',
    ),
  ],
);

/// Reads the generated .docx back out as the text Word would render, so a
/// test can assert on what actually lands on the page rather than on the
/// bytes we happened to pass in.
String _documentXml(List<int> bytes) {
  final archive = ZipDecoder().decodeBytes(bytes);
  final part = archive.firstWhere((f) => f.name == 'word/document.xml');
  return utf8.decode(part.content as List<int>);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // loads the template asset

  test('the DTR is a PDF with the times, tasks and sign-off names', () async {
    uncompressedPdfs(addTearDown);
    final doc = await const DtrAccomplishmentReportDocumentService()
        .generateDtrAccomplishmentReport(data: _data);
    expect(doc.fileName, endsWith('.pdf'));
    final text = pdfText(doc.bytes!);
    expect(text, contains('September 01-30, 2026'));
    expect(text, contains('7:58 AM'));
    expect(text, contains('4.0'));
    expect(text, contains('Filed the enrollment forms'));
    expect(text, contains('IT 101'));
    expect(text, contains('Total No. of Hours'));
    expect(text, contains('EDITED STUDENT NAME'));
    expect(text, contains('EDITED SUPERVISOR NAME'));
    expect(text, contains('EDITED APPROVER NAME'));
    // Day 31 is always on the form.
    expect(text, contains(' 31 '));
  });

  test('sign-off names reach the Word layout too', () async {
    final doc = await const DtrAccomplishmentReportDocumentService()
        .generateDtrAccomplishmentReport(
          data: _data,
          format: DocumentFormat.word,
        );

    final xml = _documentXml(doc.bytes!);

    // The three sign-off names the supervisor types must be substituted.
    expect(xml, contains('EDITED STUDENT NAME'));
    expect(xml, contains('EDITED SUPERVISOR NAME'));
    expect(xml, contains('EDITED APPROVER NAME'));

    // And no placeholder may survive into the finished document — a
    // leftover {{TOKEN}} is exactly what an edit "not changing" looks like.
    final leftovers = RegExp(r'\{\{[A-Z0-9_]+\}\}')
        .allMatches(xml)
        .map((m) => m.group(0)!)
        .toSet();
    expect(leftovers, isEmpty, reason: 'unreplaced tokens: $leftovers');
  });
}
