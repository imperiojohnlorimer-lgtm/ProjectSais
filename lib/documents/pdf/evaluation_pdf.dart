import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import '../../models/models.dart';
import 'letterheads.dart';
import 'pdf_kit.dart';
import 'pdf_widgets.dart';

/// The Performance Evaluation for Student Assistants as a PDF, laid out like
/// assets/templates/performance_evaluation_template.docx (long bond paper,
/// the maroon letterhead, the contact footer).
class EvaluationPdf {
  const EvaluationPdf._();

  static const layout = PdfPageLayout(
    format: PdfKit.longBond,
    marginTop: 1.12,
    marginBottom: 1.0,
    marginLeft: 0.75,
    marginRight: 0.75,
    header: PdfStrip(PdfStrip.maroon, left: 0.743, top: 0.253, width: 6.42),
    footer: PdfStrip(PdfStrip.contact, left: 0.71, bottom: 0.5, width: 6.28),
  );

  /// The rating bands, left to right, as the form heads its columns.
  static const bands = ['10-9', '8-7', '6-5', '4-3', '2-1'];

  /// The column (0 to 4) a score of 1 to 10 is written in; anything else
  /// goes in the last one, as the Word form does.
  static int bandOf(int score) => switch (score) {
    >= 9 && <= 10 => 0,
    >= 7 && <= 8 => 1,
    >= 5 && <= 6 => 2,
    >= 3 && <= 4 => 3,
    _ => 4,
  };

  static const _definitions = [
    (
      '10-9 Exceptional',
      'Student assistant demonstrates an in-depth understanding of the '
          'importance of the job aspect and consistently exhibits exceptional '
          'performance well beyond what is required.',
    ),
    (
      '8-7 Exceeds Expectations',
      'Student assistant seeks a more in-depth understanding of the '
          'importance of the job aspect and exhibits a higher level of '
          'performance than is required',
    ),
    (
      '6-5 Meets Expectations',
      'Student assistant understands the importance of the job aspect and '
          'performs related tasks well.',
    ),
    (
      '4-3 Improvement Needed',
      'Student assistant does not consistently meet our high expectations in '
          'one or more areas. A performance improvement plan should be '
          'included with this rating.',
    ),
    (
      '2-1 Consistently Below Expectations',
      'Student assistant consistently demonstrates lack of understanding or a '
          'disregard for the importance of the job aspect and needs to improve '
          'performance of the related tasks to meet the requirements.',
    ),
  ];

  /// The criteria rows: the key in [Evaluation.ratings], the bold name and
  /// the italic description.
  static const criteria = [
    (
      'schedule',
      'Schedule',
      'punctuality, dependability, coverage as needed, accountability',
    ),
    (
      'assignedWork',
      'Assigned work',
      'willingness, dependability, completeness, sense of responsibility',
    ),
    ('initiative', 'Initiative', 'seeking work, asking questions, big picture'),
    (
      'quality',
      'Quality',
      'accuracy, neatness, order, consideration, alertness, attentiveness',
    ),
    (
      'cooperation',
      'Cooperation & Respect',
      'teamwork, relations with staff/peers, communication',
    ),
    (
      'attitude',
      'Attitude',
      'helpfulness, professionalism, relations with patrons, prioritizing '
          'service, approachability',
    ),
    (
      'workLifeBalance',
      'Work/Life Balance',
      'separation of personal interests from job, no inappropriate use of '
          'phone/texting/ chatting, professionalism/ representative of library',
    ),
  ];

  /// [dateOfRating] is the date as it is printed (in words).
  static Future<Uint8List> build(
    Evaluation e, {
    required String dateOfRating,
  }) async {
    final theme = await PdfKit.theme(
      serif: false,
      texts: [
        e.studentName,
        e.office,
        e.periodCovered,
        dateOfRating,
        e.departmentHeadComments,
        e.supervisorName,
      ],
    );
    final doc = PdfKit.document(
      title: 'Performance Evaluation for Student Assistants',
    );
    const inch = PdfKit.inch;
    const body = pw.TextStyle(fontSize: 10);
    final bold = body.copyWith(fontWeight: pw.FontWeight.bold);
    final italic = body.copyWith(fontStyle: pw.FontStyle.italic);
    final boldItalic = bold.copyWith(fontStyle: pw.FontStyle.italic);
    final underlinedBoldItalic = boldItalic.copyWith(
      decoration: pw.TextDecoration.underline,
    );
    // Helvetica runs wider than the template's Aptos: the boxed text is half
    // a point smaller so it wraps where the form's does.
    final small = body.copyWith(fontSize: 9.5);
    final smallBold = small.copyWith(fontWeight: pw.FontWeight.bold);
    final smallItalic = small.copyWith(fontStyle: pw.FontStyle.italic);
    final smallBoldItalic = smallBold.copyWith(fontStyle: pw.FontStyle.italic);
    String v(String s) => PdfBits.v(s);
    final scoreStyle = pw.TextStyle(font: pw.Font.times(), fontSize: 11);

    // The fields under the term box, 1.5 lines apart as on the form.
    pw.Widget field(List<pw.Widget> children) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 5.5),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: children,
      ),
    );

    pw.Widget term(String label, String value) =>
        PdfBits.checkItem(e.term == value, label, style: bold);

    final gridHeader = pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          child: pw.Center(child: pw.Text('Basis for Rating', style: bold)),
        ),
        for (final band in bands)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 1),
            child: pw.Center(child: pw.Text(band, style: underlinedBoldItalic)),
          ),
      ],
    );

    pw.TableRow scoreRow(pw.Widget label, int score) {
      final column = bandOf(score);
      return pw.TableRow(
        children: [
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(4, 1.5, 4, 2.5),
            child: label,
          ),
          for (var i = 0; i < bands.length; i++)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 2),
              child: pw.Center(
                child: pw.Text(
                  i == column && score > 0 ? '$score' : '',
                  style: scoreStyle,
                ),
              ),
            ),
        ],
      );
    }

    final comments = e.departmentHeadComments.trim();

    doc.addPage(
      pw.MultiPage(
        pageTheme: await layout.pageTheme(theme),
        build: (_) => [
          pw.Center(
            child: pw.Text(
              'PERFORMANCE EVALUATION FOR STUDENT ASSISTANTS',
              style: bold.copyWith(fontSize: 12),
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Padding(
            padding: const pw.EdgeInsets.only(
              left: 0.72 * inch,
              right: 0.6 * inch,
            ),
            child: pw.Container(
              padding: const pw.EdgeInsets.fromLTRB(4, 2, 4, 2),
              decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.7)),
              child: pw.Row(
                children: [
                  pw.SizedBox(
                    width: 1.63 * inch,
                    child: term('First Semester', 'First Semester'),
                  ),
                  pw.SizedBox(
                    width: 1.71 * inch,
                    child: term('Midyear Term', 'Midyear Term'),
                  ),
                  term('Second Semester', 'Second Semester'),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 4),
          field([
            pw.Expanded(
              child: pw.Text(
                'Name of Student Assistant: ${v(e.studentName)}',
                style: bold,
              ),
            ),
          ]),
          field([
            pw.Expanded(
              child: pw.Text(
                'Office/College/Department Assigned: ${v(e.office)}',
                style: bold,
              ),
            ),
          ]),
          field([
            pw.SizedBox(
              width: 4.0 * inch,
              child: pw.Text(
                'Period Covered: ${v(e.periodCovered)}',
                style: bold,
              ),
            ),
            pw.Expanded(
              child: pw.Text('Date of Rating: ${v(dateOfRating)}', style: bold),
            ),
          ]),
          field([
            pw.Text('Eligible for Rehire:  Yes ', style: bold),
            PdfBits.checkBox(checked: e.eligibleForRehire),
            pw.SizedBox(width: 14),
            pw.Text('No ', style: bold),
            PdfBits.checkBox(checked: !e.eligibleForRehire),
          ]),
          pw.SizedBox(height: 8),
          pw.RichText(
            textAlign: pw.TextAlign.justify,
            text: pw.TextSpan(
              style: italic,
              children: [
                const pw.TextSpan(
                  text:
                      'In order to standardize the application of the rating '
                      'levels, supervisors and other reviewers should use the '
                      'following definitions. Specific behaviors observed '
                      'during the evaluation period that inform selecting the '
                      'rating ',
                ),
                pw.TextSpan(text: 'must', style: boldItalic),
                const pw.TextSpan(
                  text: ' be included on the form for each evaluation area.',
                ),
              ],
            ),
          ),
          pw.Table(
            border: PdfBits.cellBorder,
            children: [
              for (final (heading, text) in _definitions)
                pw.TableRow(
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.fromLTRB(6, 1, 6, 2),
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text(heading, style: smallBoldItalic),
                          pw.Text(
                            text,
                            style: smallItalic,
                            textAlign: pw.TextAlign.justify,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            ' Put your rate and have adequate basis for making a judgment.',
            style: underlinedBoldItalic,
          ),
          pw.Table(
            border: PdfBits.cellBorder,
            columnWidths: const {
              0: pw.FlexColumnWidth(3114),
              1: pw.FlexColumnWidth(1417),
              2: pw.FlexColumnWidth(1276),
              3: pw.FlexColumnWidth(1276),
              4: pw.FlexColumnWidth(1417),
              5: pw.FlexColumnWidth(1560),
            },
            children: [
              gridHeader,
              for (final (key, name, about) in criteria)
                scoreRow(
                  pw.RichText(
                    text: pw.TextSpan(
                      style: smallItalic,
                      children: [
                        pw.TextSpan(text: name, style: smallBold),
                        pw.TextSpan(text: ': $about'),
                      ],
                    ),
                  ),
                  e.ratings[key] ?? 0,
                ),
              scoreRow(
                pw.RichText(
                  text: pw.TextSpan(
                    style: smallBold,
                    children: [
                      const pw.TextSpan(text: 'Overall Evaluation: '),
                      pw.TextSpan(
                        text: 'based on individual ratings above',
                        style: smallBoldItalic,
                      ),
                    ],
                  ),
                ),
                e.overallRating,
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Text("Department Head's Comments:", style: bold),
          pw.SizedBox(height: 2),
          if (comments.isEmpty)
            pw.SizedBox(height: 12)
          else
            for (final line in comments.split(RegExp(r'\r?\n')))
              pw.Text(
                v(line),
                style: body.copyWith(decoration: pw.TextDecoration.underline),
              ),
          pw.SizedBox(height: 10),
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 3.3 * inch),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('Signed:', style: bold),
                    pw.SizedBox(width: 6),
                    pw.Container(
                      width: 1.5 * inch,
                      decoration: const pw.BoxDecoration(
                        border: pw.Border(bottom: pw.BorderSide(width: 0.7)),
                      ),
                      child: pw.SizedBox(height: 11),
                    ),
                  ],
                ),
                pw.SizedBox(height: 3),
                pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 0.3 * inch),
                  child: pw.Text(
                    '${v(e.supervisorName)} ${v(dateOfRating)}',
                    style: body,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  '(Signature Over Printed Name of Supervisor/Date)',
                  style: smallItalic,
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return PdfKit.save(doc);
  }
}
