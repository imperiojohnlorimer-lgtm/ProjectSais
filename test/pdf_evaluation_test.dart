import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:projectsais/documents/document_format.dart';
import 'package:projectsais/documents/pdf/evaluation_pdf.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/services/performance_evaluation_document_service.dart';

import 'support/pdf_text.dart';

Evaluation _evaluation({String comments = ''}) => Evaluation(
  id: 'e1',
  studentId: 's1',
  studentName: 'Applicant Sample',
  office: 'Registrar',
  term: 'Midyear Term',
  periodCovered: 'August to December 2026',
  dateOfRating: '2026-12-01',
  eligibleForRehire: false,
  ratings: const {'schedule': 10, 'quality': 3},
  overallRating: 7,
  departmentHeadComments: comments,
  supervisorId: 'sup1',
  supervisorName: 'Supervisor Sample',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Performance Evaluation is a one-page PDF', () async {
    uncompressedPdfs(addTearDown);
    final doc = await const PerformanceEvaluationDocumentService()
        .generatePerformanceEvaluation(
          evaluation: _evaluation(comments: 'Good work.\nKeeps time.'),
        );
    expect(doc.fileName, startsWith('performance-evaluation-applicant-sample-'));
    expect(doc.fileName, endsWith('.pdf'));
    final raw = latin1.decode(doc.bytes!);
    expect(RegExp(r'/Type\s*/Page\b').allMatches(raw).length, 1);
    final text = pdfText(doc.bytes!);
    expect(text, contains('PERFORMANCE EVALUATION FOR STUDENT ASSISTANTS'));
    expect(text, contains('Applicant Sample'));
    expect(text, contains('Date of Rating: December 01, 2026'));
    expect(text, contains('Good work.'));
    expect(text, contains('Keeps time.'));
    expect(text, contains('Supervisor Sample December 01, 2026'));
  });

  test('a score goes in its band', () {
    expect(EvaluationPdf.bandOf(10), 0);
    expect(EvaluationPdf.bandOf(9), 0);
    expect(EvaluationPdf.bandOf(8), 1);
    expect(EvaluationPdf.bandOf(5), 2);
    expect(EvaluationPdf.bandOf(3), 3);
    expect(EvaluationPdf.bandOf(1), 4);
    expect(EvaluationPdf.bandOf(0), 4);
  });

  test('a comment of several lines no longer repeats the Word form', () async {
    final doc = await const PerformanceEvaluationDocumentService()
        .generatePerformanceEvaluation(
          evaluation: _evaluation(comments: 'Line one\nLine two\nLine three'),
          format: DocumentFormat.word,
        );
    final xml = utf8.decode(
      ZipDecoder().decodeBytes(doc.bytes!).findFile('word/document.xml')!.content
          as List<int>,
    );
    expect(
      'PERFORMANCE EVALUATION FOR STUDENT ASSISTANTS'.allMatches(xml).length,
      1,
    );
    expect(xml, contains('Line three'));
    expect(xml, isNot(contains('{{')));
  });
}
