import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import '../fields/endorsement_letter_fields.dart';
import 'letterheads.dart';
import 'pdf_kit.dart';
import 'pdf_widgets.dart';

/// The Student Assistant Endorsement letter as a PDF, laid out like
/// assets/templates/endorsement_letter_template.docx (long bond paper, the
/// Student Affairs and Services letterhead, the vision and mission footer).
class EndorsementLetterPdf {
  const EndorsementLetterPdf._();

  static const layout = PdfPageLayout(
    format: PdfKit.longBond,
    marginTop: 1.82,
    marginBottom: 1.2,
    marginLeft: 1,
    marginRight: 1,
    header: PdfStrip(
      PdfStrip.studentServices,
      left: 0.62,
      top: 0.35,
      width: 7.023,
    ),
    footer: PdfStrip(
      PdfStrip.visionSerif,
      left: 0.787,
      bottom: 0.25,
      width: 6.277,
    ),
  );

  static Future<Uint8List> build(EndorsementLetterFields f) async {
    final theme = await PdfKit.theme(serif: false, texts: f.texts);
    final doc = PdfKit.document(title: 'Student Assistant Endorsement');
    const inch = PdfKit.inch;
    // Helvetica runs wider than the template's Aptos: a point smaller keeps
    // the lines as the template has them.
    const body = pw.TextStyle(fontSize: 11);
    final bold = body.copyWith(fontWeight: pw.FontWeight.bold);
    final italic = body.copyWith(fontStyle: pw.FontStyle.italic);
    final title = bold.copyWith(fontSize: 13);
    String v(String s) => PdfBits.v(s);

    pw.TableRow row(String label, pw.Widget value) => pw.TableRow(
      children: [
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(2, 6, 0, 8.5),
          child: pw.Text(label, style: italic),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.fromLTRB(2, 6, 2, 8.5),
          child: value,
        ),
      ],
    );

    pw.Widget acceptLine(String label) => pw.Padding(
      padding: const pw.EdgeInsets.only(bottom: 9),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.SizedBox(width: 1.53 * inch, child: pw.Text(label, style: body)),
          pw.Container(
            width: 2.07 * inch,
            decoration: const pw.BoxDecoration(
              border: pw.Border(bottom: pw.BorderSide(width: 0.7)),
            ),
            child: pw.SizedBox(height: 12),
          ),
        ],
      ),
    );

    doc.addPage(
      pw.MultiPage(
        pageTheme: await layout.pageTheme(theme),
        build: (_) => [
          pw.Center(
            child: pw.Text('STUDENT ASSISTANT ENDORSEMENT', style: title),
          ),
          pw.SizedBox(height: 4),
          pw.Center(child: pw.Text(v(f.termLabel), style: title)),
          pw.SizedBox(height: 2),
          pw.Table(
            columnWidths: const {
              0: pw.FixedColumnWidth(2.17 * inch),
              1: pw.FlexColumnWidth(),
            },
            children: [
              row('Date of Endorsement',
                  pw.Text(v(f.dateOfEndorsement), style: bold)),
              row(
                'Validity of Contract',
                pw.Text(
                  '${v(f.validityStart)} - ${v(f.validityEnd)}',
                  style: bold,
                ),
              ),
              row('Office/Department Assigned',
                  pw.Text(v(f.officeDept), style: bold)),
              row('Immediate Supervisor',
                  pw.Text(v(f.immediateSupervisor), style: bold)),
              row('Student Full Name',
                  pw.Text(v(f.studentFullName), style: bold)),
              row('Student ID Number', pw.Text(v(f.studentId), style: bold)),
              row('Course/Program', pw.Text(v(f.courseProgram), style: bold)),
              row('Year Level', pw.Text(v(f.yearLevel), style: bold)),
              row('Contact Number', pw.Text(v(f.contactNumber), style: bold)),
              row('Email Address', pw.Text(v(f.emailAddress), style: bold)),
              row(
                'Schedule Availability',
                pw.Text(v(f.scheduleAvailability), style: bold),
              ),
              pw.TableRow(
                verticalAlignment: pw.TableCellVerticalAlignment.middle,
                children: [
                  pw.Padding(
                    padding: const pw.EdgeInsets.fromLTRB(2, 6, 0, 8.5),
                    child: pw.Text('Endorsed By (Name & Position)',
                        style: italic),
                  ),
                  pw.Padding(
                    padding: const pw.EdgeInsets.fromLTRB(2, 6, 2, 8.5),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(v(f.endorsedByName), style: bold),
                        pw.Text(v(f.endorsedByPosition), style: body),
                        pw.Text(v(f.endorsedByContact), style: body),
                        pw.Text(v(f.endorsedByEmail), style: body),
                      ],
                    ),
                  ),
                ],
              ),
              row('Signature of Endorser', pw.SizedBox(height: 14)),
            ],
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            'I hereby acknowledge receipt of the endorsement for the Student '
            'Assistant named above. After reviewing the provided details, I '
            'accept the student for assignment in our office and commit to '
            'providing appropriate tasks, guidance, and supervision in '
            'alignment with institutional policies and the Student '
            'Assistantship Program.',
            style: italic.copyWith(lineSpacing: 3.5),
            textAlign: pw.TextAlign.justify,
          ),
          pw.SizedBox(height: 12),
          pw.Text('Accepted by:', style: bold),
          pw.SizedBox(height: 12),
          acceptLine('Name:'),
          acceptLine('Position:'),
          acceptLine('Signature:'),
          acceptLine('Date:'),
        ],
      ),
    );
    return PdfKit.save(doc);
  }
}
