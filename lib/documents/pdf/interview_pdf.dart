import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../fields/interview_fields.dart';
import 'letterheads.dart';
import 'pdf_kit.dart';
import 'pdf_widgets.dart';

/// The Interview and Assessment Form for Student Assistants and its request
/// letter as a PDF, laid out like
/// assets/templates/interview_assessment_form_template.docx (long bond
/// paper, the form's own letterhead, the vision and mission footer).
///
/// The template mixes Times New Roman (headings, the rated lines) with
/// Aptos (the rest): Times stays Times, Helvetica stands in for Aptos.
class InterviewPdf {
  const InterviewPdf._();

  // The candidate table starts left of the text, as on the form: the page
  // margin is the table's and the text is pushed in by [_textIndent].
  static const layout = PdfPageLayout(
    format: PdfKit.longBond,
    marginTop: 1.0,
    marginBottom: 1.62,
    marginLeft: 0.81,
    marginRight: 0.91,
    header: PdfStrip(PdfStrip.interview, left: 0.85, top: 0.203, width: 6.677),
    footer: PdfStrip(
      PdfStrip.visionSerif,
      left: 0.787,
      bottom: 0.86,
      width: 6.277,
    ),
  );

  static const _textIndent = 0.19;

  /// [photoBytes] is the applicant's 2x2 picture; without one (or one that
  /// can't be read) the box says "Paste your 2x2 pic here" as the blank form
  /// does.
  static Future<Uint8List> build(
    InterviewFields f, {
    Uint8List? photoBytes,
  }) async {
    final theme = await PdfKit.theme(serif: false, texts: f.texts);
    final doc = PdfKit.document(
      title: 'Interview and Assessment Form for Student Assistants',
    );
    pw.ImageProvider? photo;
    if (photoBytes != null && photoBytes.isNotEmpty) {
      try {
        photo = pw.MemoryImage(photoBytes);
      } catch (_) {
        photo = null;
      }
    }

    const inch = PdfKit.inch;
    String v(String s) => PdfBits.v(s);
    // Helvetica (the theme's) stands in for Aptos; Times stays Times.
    const sans = pw.TextStyle(fontSize: 10.5);
    final sansBold = sans.copyWith(fontWeight: pw.FontWeight.bold);
    final sansItalic = sans.copyWith(fontStyle: pw.FontStyle.italic);
    final serif = pw.TextStyle(
      fontNormal: pw.Font.times(),
      fontBold: pw.Font.timesBold(),
      fontItalic: pw.Font.timesItalic(),
      fontBoldItalic: pw.Font.timesBoldItalic(),
      fontSize: 11.5,
    );
    final serifBold = serif.copyWith(fontWeight: pw.FontWeight.bold);
    const tableStyle = sans;

    pw.Widget indented(pw.Widget child, [double extra = 0]) => pw.Padding(
      padding: pw.EdgeInsets.only(left: (_textIndent + extra) * inch),
      child: child,
    );

    // ── Title and photo ─────────────────────────
    final photoBox = pw.Container(
      width: 0.93 * inch,
      height: 0.86 * inch,
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: const PdfColor.fromInt(0xFF70AD47)),
      ),
      alignment: pw.Alignment.center,
      child: photo == null
          ? pw.Text(
              'Paste your\n2x2\n\npic here',
              style: sans.copyWith(fontSize: 9.5),
              textAlign: pw.TextAlign.center,
            )
          : pw.ClipRect(
              child: pw.Image(
                photo,
                width: 0.93 * inch,
                height: 0.86 * inch,
                fit: pw.BoxFit.cover,
              ),
            ),
    );

    final titleStyle = sansBold.copyWith(fontSize: 12.5);
    final titleBlock = pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(
                width: 4.38 * inch,
                child: pw.Column(
                  children: [
                    pw.Text('Interview and Assessment Form', style: titleStyle),
                    pw.SizedBox(height: 2),
                    pw.Text('for Student Assistants', style: titleStyle),
                  ],
                ),
              ),
              pw.SizedBox(height: 4),
              indented(
                pw.Text(
                  'Academic Year ${v(f.academicYear)}',
                  style: sansItalic.copyWith(fontSize: 11),
                ),
              ),
            ],
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 0.0),
          child: photoBox,
        ),
      ],
    );

    // ── Candidate information ─────────────────
    const labelW = 2.068, valueW = 4.725;
    final candidates = [
      ('Full Name:', f.fullName),
      ('Student ID / Applicant #:', f.studentNumber),
      ('Academic Program:', f.academicProgram),
      ('Year Level:', f.yearLevel),
      ('Present / Permanent Address:', f.address),
      ('Contact Information:', f.contact),
      ('Applying / Recommended Office:', f.targetOffice),
    ];
    final candidateTable = pw.Table(
      tableWidth: pw.TableWidth.min,
      border: PdfBits.cellBorder,
      columnWidths: const {
        0: pw.FixedColumnWidth(labelW * inch),
        1: pw.FixedColumnWidth(valueW * inch),
      },
      children: [
        for (var i = 0; i < candidates.length; i++)
          pw.TableRow(
            children: [
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(4, 1.5, 4, 1.5),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.SizedBox(
                      width: 0.31 * inch,
                      child: pw.Text(
                        '${i + 1}.',
                        style: tableStyle,
                        textAlign: pw.TextAlign.right,
                      ),
                    ),
                    pw.SizedBox(width: 0.1 * inch),
                    pw.Expanded(
                      child: pw.Text(candidates[i].$1, style: tableStyle),
                    ),
                  ],
                ),
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.fromLTRB(5, 1.5, 4, 1.5),
                child: pw.Text(v(candidates[i].$2), style: tableStyle),
              ),
            ],
          ),
      ],
    );

    // ── Rated lines ───────────────────────────
    pw.Widget ratings({
      required List<double> widths,
      required List<String> heads,
      required List<InterviewRating> rows,
      bool centreLastHead = false,
    }) => pw.Padding(
      padding: const pw.EdgeInsets.only(left: 0.65 * inch),
      child: pw.Table(
        tableWidth: pw.TableWidth.min,
        columnWidths: {
          for (var i = 0; i < widths.length; i++)
            i: pw.FixedColumnWidth(widths[i] * inch),
        },
        children: [
          pw.TableRow(
            children: [
              for (var i = 0; i < heads.length; i++)
                pw.Padding(
                  padding: const pw.EdgeInsets.fromLTRB(4, 0, 4, 6.5),
                  child: pw.Text(
                    heads[i],
                    style: serifBold,
                    textAlign: centreLastHead && i == heads.length - 1
                        ? pw.TextAlign.center
                        : pw.TextAlign.left,
                  ),
                ),
            ],
          ),
          for (final r in rows)
            pw.TableRow(
              verticalAlignment: pw.TableCellVerticalAlignment.middle,
              children: [
                pw.Padding(
                  padding: const pw.EdgeInsets.fromLTRB(4, 0, 8, 6.5),
                  child: pw.Text(r.label, style: serif),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.fromLTRB(4, 0, 4, 6.5),
                  child: pw.Text(v(r.rating), style: sansBold),
                ),
                pw.Padding(
                  padding: const pw.EdgeInsets.fromLTRB(4, 0, 4, 6.5),
                  child: pw.Text(v(r.note), style: sans),
                ),
              ],
            ),
        ],
      ),
    );

    // ── Recommendation ────────────────────────
    final recommendation = pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        for (final option in InterviewFields.recommendations)
          pw.Padding(
            padding: pw.EdgeInsets.only(
              left: (_textIndent + 0.27) * inch,
              top: 2.5,
            ),
            child: pw.Row(
              children: [
                pw.Container(
                  width: 4,
                  height: 4,
                  decoration: const pw.BoxDecoration(
                    color: PdfColors.black,
                    shape: pw.BoxShape.circle,
                  ),
                ),
                pw.SizedBox(width: 0.2 * inch),
                PdfBits.checkBox(checked: f.recommendation == option, size: 9),
                pw.SizedBox(width: 6),
                pw.Text(option, style: sans),
              ],
            ),
          ),
      ],
    );

    final formPage = <pw.Widget>[
      titleBlock,
      pw.SizedBox(height: 0.08 * inch),
      indented(pw.Text('Candidate Information', style: serifBold)),
      candidateTable,
      pw.SizedBox(height: 0.14 * inch),
      indented(
        pw.Text(
          'Skills & Competency Assessment\n'
          'Rate each skill from 1 (Poor) to 5 (Excellent)',
          style: serif,
        ),
      ),
      pw.SizedBox(height: 8),
      ratings(
        widths: const [2.27, 1.8, 2.07],
        heads: const ['Skill/Attribute', 'Rating (1-5)', 'Comments'],
        rows: f.skillRatings,
        centreLastHead: true,
      ),
      pw.SizedBox(height: 0.1 * inch),
      indented(pw.Text('Overall Evaluation', style: serifBold), 0.04),
      pw.SizedBox(height: 6),
      ratings(
        widths: const [2.28, 2.05, 1.8],
        heads: const ['Criteria', 'Rating (1-5)', 'Notes'],
        rows: f.overallRatings,
      ),
      indented(
        pw.Text('Overall Score: ${v(f.overallScore)} / 5.0', style: sansBold),
        0.5,
      ),
      pw.SizedBox(height: 2),
      indented(pw.Text('Final Recommendation', style: serifBold)),
      recommendation,
      pw.SizedBox(height: 0.14 * inch),
      indented(
        pw.Text(
          'Interviewer Signature: _______________________ '
          'Date: ${v(f.interviewDate)}',
          style: sansBold,
        ),
        0.5,
      ),
      pw.SizedBox(height: 0.14 * inch),
      indented(
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text('Noted by:', style: sans),
            pw.SizedBox(height: 3),
            pw.Text(v(f.notedByName), style: sansBold),
            pw.SizedBox(height: 2),
            pw.Text(v(f.notedByTitle), style: sans),
            pw.SizedBox(height: 2),
            pw.Text(
              'Generated on ${v(f.generatedDate)} via the Student '
              'Assistantship Information System.',
              style: sansItalic.copyWith(fontSize: 8.5),
            ),
          ],
        ),
      ),
    ];

    // ── The request letter ────────────────────
    final body = sans.copyWith(lineSpacing: 9);
    pw.Widget line(String text, [pw.TextStyle? style]) =>
        pw.Text(text, style: style ?? sans);
    final gap = pw.SizedBox(height: 13);
    final letterPage = indented(
      pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          line(v(f.generatedDate), sansBold),
          gap,
          line(v(f.vpName), sansBold),
          line('VP for Student Affairs and Services'),
          line('This University'),
          gap,
          line('Thru: ${v(f.headSwsName)}', sansBold),
          line('Head, Student Welfare Services'),
          line('Office of Student Welfare Services'),
          gap,
          line(
            'Subject: Request for Approval of Student Assistant Applicant - '
            '${v(f.fullName)}',
            sansBold,
          ),
          gap,
          line('Dear VP ${v(f.vpSurname)},'),
          gap,
          line('Greetings!'),
          gap,
          pw.Text(
            'This is to respectfully request the approval of '
            '${v(f.fullName)} as a Student Assistant who will be directly '
            'reporting to the ${v(f.targetOffice)} for Academic Year '
            '${v(f.academicYear)}.',
            style: body,
            textAlign: pw.TextAlign.justify,
          ),
          pw.SizedBox(height: 22),
          pw.Text(
            'The candidate has expressed willingness to assist in various '
            'administrative and academic support tasks within the office. '
            'Their engagement will help ensure smooth operations and provide '
            'valuable assistance to faculty and staff during the semester.',
            style: body,
            textAlign: pw.TextAlign.justify,
          ),
          pw.SizedBox(height: 22),
          pw.Text(
            "We trust that this request aligns with the university's "
            'guidelines on student assistantship. Should you require any '
            'additional documents or information, please let us know.',
            style: body,
            textAlign: pw.TextAlign.justify,
          ),
          pw.SizedBox(height: 9),
          pw.Text(
            'Thank you for your kind consideration and support.',
            style: body,
          ),
          pw.SizedBox(height: 26),
          line('Respectfully yours,'),
          gap,
          line(v(f.notedByName), sansBold),
          line(v(f.notedByTitle)),
        ],
      ),
    );

    doc.addPage(
      pw.MultiPage(
        pageTheme: await layout.pageTheme(theme),
        build: (_) => [...formPage, pw.NewPage(), letterPage],
      ),
    );
    return PdfKit.save(doc);
  }
}
