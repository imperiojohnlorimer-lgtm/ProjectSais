import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import '../../models/models.dart';
import 'letterheads.dart';
import 'pdf_kit.dart';
import 'pdf_widgets.dart';

/// The batch "Endorsement of Student Assistants for Deployment" letter as a
/// PDF, laid out like assets/templates/endorsement_template.docx (A4, the
/// Student Affairs letterhead, no footer). The list of students runs on to
/// further pages as needed, its heading row repeated.
class EndorsementSummaryPdf {
  const EndorsementSummaryPdf._();

  static const layout = PdfPageLayout(
    format: PdfKit.a4,
    marginTop: 1.42,
    marginBottom: 1,
    marginLeft: 1,
    marginRight: 1,
    header: PdfStrip(PdfStrip.summary, left: 0.773, top: 0.37, width: 7.143),
  );

  /// The template's table columns in points; the table runs past the right
  /// margin as it does in Word.
  static const _columns = [183.65, 161.85, 150.4];

  /// [vpSurname] is the surname the greeting uses.
  static Future<Uint8List> build(
    EndorsementData data, {
    required String vpSurname,
  }) async {
    final theme = await PdfKit.theme(
      serif: false,
      texts: [
        data.date,
        data.vpName,
        data.campusDirectorName,
        data.headSwsName,
        data.preparedByName,
        data.preparedByTitle,
        data.semesterLabel,
        data.semesterLabelLong,
        data.effectivePeriod,
        data.batchLabel,
        for (final e in data.entries) ...[e.name, e.office, e.supervisor],
      ],
    );
    final doc = PdfKit.document(
      title: 'Endorsement of Student Assistants for Deployment',
    );
    // Helvetica runs wider than the template's Aptos: half a point smaller
    // keeps the lines as the template has them.
    const body = pw.TextStyle(fontSize: 10.5, lineSpacing: 2.2);
    final bold = body.copyWith(fontWeight: pw.FontWeight.bold);
    final italic = body.copyWith(fontStyle: pw.FontStyle.italic);
    final boldItalic = bold.copyWith(fontStyle: pw.FontStyle.italic);
    String v(String s) => PdfBits.v(s);
    final gap = pw.SizedBox(height: 8);
    final line = pw.SizedBox(height: 14.3);

    pw.Widget para(List<pw.InlineSpan> spans) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 8),
      child: pw.RichText(
        textAlign: pw.TextAlign.justify,
        text: pw.TextSpan(style: body, children: spans),
      ),
    );
    pw.TextSpan t(String text, [pw.TextStyle? style]) =>
        pw.TextSpan(text: text, style: style);

    pw.Widget cell(String text, pw.TextStyle style) => pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(5, 1, 5, 1),
      child: pw.Text(text, style: style.copyWith(lineSpacing: 0)),
    );

    doc.addPage(
      pw.MultiPage(
        pageTheme: await layout.pageTheme(theme),
        build: (_) => [
          pw.Text(v(data.date), style: body),
          line,
          gap,
          pw.Text(v(data.vpName), style: bold),
          gap,
          pw.Text(
            'Vice President for Student Affairs and Services',
            style: body,
          ),
          pw.Text('Marinduque State University', style: body),
          line,
          line,
          pw.Text('THRU:', style: boldItalic),
          pw.Text(v(data.campusDirectorName), style: bold),
          pw.Text('Campus Director', style: body),
          line,
          pw.Text(v(data.headSwsName), style: bold),
          pw.Text('Head, Student Welfare Services', style: body),
          line,
          para([
            t('Subject: ', bold),
            t(
              'Endorsement of Student Assistants for Deployment - '
              '${v(data.semesterLabel)}',
              italic,
            ),
          ]),
          para([t('Dear VP ${v(vpSurname)}:')]),
          para([
            t(
              'In line with the implementation of the Student Assistantship '
              'and Economic Support Program for the ',
            ),
            t(v(data.semesterLabelLong), bold),
            t(', may I respectfully endorse the deployment of the '),
            t('Student Assistants', bold),
            t(
              ' assigned to various MarSU campuses and offices. Their '
              'official engagement period will be ',
            ),
            t('effective ${v(data.effectivePeriod)}', bold),
            t('.'),
          ]),
          para([
            t(
              'These student assistants have complied with the required '
              'documents and orientation under the Student Affairs and '
              'Services Office. They are recommended for deployment based on '
              'their qualifications, availability, and the manpower needs of '
              'the respective offices.',
            ),
          ]),
          para([
            t('Attached herewith are the '),
            t(
              'List of Student Assistants and their Assigned '
              'Campuses/Offices',
              bold,
            ),
            t(' for your review and approval.'),
          ]),
          para([t(v(data.batchLabel), bold)]),
          pw.Table(
            border: PdfBits.cellBorder,
            tableWidth: pw.TableWidth.min,
            columnWidths: {
              for (final (i, w) in _columns.indexed) i: pw.FixedColumnWidth(w),
            },
            children: [
              pw.TableRow(
                repeat: true,
                children: [
                  cell('Name of Student Assistant', bold),
                  cell('Assigned Office/Department', bold),
                  cell('Immediate Supervisor', bold),
                ],
              ),
              for (final e in data.entries)
                pw.TableRow(
                  children: [
                    cell('${v(e.saNumber)} ${v(e.name)}'.trim(), body),
                    cell(v(e.office), body),
                    cell(v(e.supervisor), body),
                  ],
                ),
            ],
          ),
          line,
          gap,
          para([
            t(
              'We respectfully request the Office of the VPSAS to facilitate '
              'the issuance of their official deployment order and to endorse '
              'the same to the concerned offices for proper monitoring and '
              'supervision.',
            ),
          ]),
          para([
            t(
              'Thank you very much for your continued support in providing '
              'meaningful student engagement and service-learning '
              'opportunities to our learners.',
            ),
          ]),
          pw.Text('Respectfully yours,', style: body),
          line,
          line,
          gap,
          pw.Text(v(data.preparedByName), style: bold),
          pw.Text(v(data.preparedByTitle), style: body),
        ],
      ),
    );
    return PdfKit.save(doc);
  }
}
