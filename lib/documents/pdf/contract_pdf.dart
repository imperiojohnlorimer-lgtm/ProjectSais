import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import '../fields/contract_fields.dart';
import 'letterheads.dart';
import 'pdf_kit.dart';
import 'pdf_widgets.dart';

/// The Student Assistant Contract of Appointment as a PDF, laid out like
/// assets/templates/contract_of_appointment_template.docx (long bond paper,
/// the maroon letterhead and the contact footer).
class ContractPdf {
  const ContractPdf._();

  static const layout = PdfPageLayout(
    format: PdfKit.longBond,
    marginTop: 1.07,
    marginBottom: 1.08,
    marginLeft: 1,
    marginRight: 1,
    header: PdfStrip(PdfStrip.maroon, left: 0.89, top: 0.30, width: 6.513),
    footer: PdfStrip(PdfStrip.contact, left: 0.963, bottom: 0.597, width: 6.28),
  );

  static Future<Uint8List> build(ContractFields f) async {
    final theme = await PdfKit.theme(serif: true, texts: f.texts);
    final doc = PdfKit.document(title: 'Student Assistant Contract of Appointment');
    const body = pw.TextStyle(fontSize: 11.6, lineSpacing: 0.3);
    final bold = body.copyWith(fontWeight: pw.FontWeight.bold);
    final italic = body.copyWith(fontStyle: pw.FontStyle.italic);
    final boldUnderline = bold.copyWith(
      decoration: pw.TextDecoration.underline,
    );
    final blank = pw.SizedBox(height: 13.2);
    const inch = PdfKit.inch;
    String v(String s) => PdfBits.v(s);

    pw.Widget para(List<pw.InlineSpan> spans) => pw.RichText(
      textAlign: pw.TextAlign.justify,
      text: pw.TextSpan(style: body, children: spans),
    );

    // A section heading: the numeral at [numberAt], the words at [textAt]
    // (inches from the margin), as the template's tab stops place them.
    pw.Widget heading(
      String numeral,
      List<pw.InlineSpan> spans, {
      double numberAt = 0.3,
      double textAt = 0.75,
    }) => pw.Padding(
      padding: pw.EdgeInsets.only(left: numberAt * inch),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: (textAt - numberAt) * inch,
            child: pw.Text(numeral, style: bold),
          ),
          pw.Expanded(
            child: pw.RichText(
              textAlign: pw.TextAlign.justify,
              text: pw.TextSpan(style: body, children: spans),
            ),
          ),
        ],
      ),
    );

    pw.Widget numbered(String number, String title, String text) => pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(width: 0.25 * inch, child: pw.Text(number, style: body)),
        pw.Expanded(
          child: para([
            pw.TextSpan(text: title, style: bold),
            pw.TextSpan(text: text),
          ]),
        ),
      ],
    );

    pw.Widget signature(String name) => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.ConstrainedBox(
              constraints: const pw.BoxConstraints(minWidth: 2.45 * inch),
              child: pw.Text(v(name), style: body.copyWith(
                decoration: pw.TextDecoration.underline,
              )),
            ),
            pw.SizedBox(width: 0.3 * inch),
            pw.Text('Date: ${ContractFields.signingDateBlank}', style: body),
          ],
        ),
        pw.Text('Signature over Printed Name', style: body),
      ],
    );

    doc.addPage(
      pw.MultiPage(
        pageTheme: await layout.pageTheme(theme),
        build: (_) => [
          pw.Center(
            child: pw.Text(
              'STUDENT ASSISTANT CONTRACT OF APPOINTMENT',
              style: bold,
            ),
          ),
          blank,
          heading('I.', [
            pw.TextSpan(text: 'PARTIES AND PURPOSE', style: bold),
            const pw.TextSpan(text: ' This Agreement is entered into between '),
            pw.TextSpan(
              text: 'Marinduque State University',
              style: boldUnderline,
            ),
            const pw.TextSpan(text: ' (the University) and the '),
            pw.TextSpan(text: 'Student Assistant', style: boldUnderline),
            const pw.TextSpan(text: ' named below:'),
          ]),
          blank,
          para([
            pw.TextSpan(text: 'Student Name', style: italic),
            pw.TextSpan(text: ': ${v(f.studentName)}'),
          ]),
          para([
            pw.TextSpan(text: 'Assigned Office/College:', style: italic),
            pw.TextSpan(text: ' ${v(f.officeCollege)}'),
          ]),
          para([
            pw.TextSpan(text: 'Purpose: ', style: italic),
            const pw.TextSpan(
              text:
                  'To provide essential support and assistance to the '
                  'assigned office while allowing the student to gain work '
                  'experience under university supervision.',
            ),
          ]),
          blank,
          heading('II.', [pw.TextSpan(text: 'TERMS OF SERVICE', style: bold)],
              textAt: 0.8),
          para([
            pw.TextSpan(text: 'Duration:', style: italic),
            pw.TextSpan(
              text:
                  ' This assistantship begins on ${v(f.startDate)} and ends on '
                  '${v(f.endDate)}, unless terminated earlier by either party.',
            ),
          ]),
          para([
            pw.TextSpan(text: 'Work Schedule', style: italic),
            const pw.TextSpan(text: ': The student shall work a minimum of '),
            pw.TextSpan(text: '25.0 hours', style: boldUnderline),
            const pw.TextSpan(text: ' and a maximum of '),
            pw.TextSpan(text: '40.0 hours', style: boldUnderline),
            const pw.TextSpan(text: ' per month.'),
          ]),
          para([
            pw.TextSpan(text: 'Compensation', style: italic),
            const pw.TextSpan(
              text: ': The University shall compensate the student at a rate of ',
            ),
            pw.TextSpan(text: '25.00 pesos', style: boldUnderline),
            pw.TextSpan(
              text: ' per hour',
              style: body.copyWith(decoration: pw.TextDecoration.underline),
            ),
            const pw.TextSpan(
              text: ', calculated based on actual hours worked during the pay '
                  'period.',
            ),
          ]),
          blank,
          heading('III.', [
            pw.TextSpan(text: 'DUTIES AND RESPONSIBILITIES', style: bold),
          ]),
          para([
            const pw.TextSpan(
              text:
                  'The Student Assistant agrees to perform the following '
                  'tasks diligently and to the best of their ability:',
            ),
          ]),
          numbered(
            '1.',
            'Clerical Support:',
            ' Assist with filing, photocopying, and organizing office '
                'documents.',
          ),
          numbered(
            '2.',
            'Customer Service',
            ': Provide polite and helpful assistance to students, faculty, '
                'and visitors.',
          ),
          numbered(
            '3.',
            'Operational Assistance',
            ': Perform specific tasks as directed by the Immediate '
                'Supervisor to support the daily operations of the assigned '
                'College or Office.',
          ),
          numbered(
            '4.',
            'Policy Compliance',
            ': Adhere strictly to all University rules, regulations, and '
                'specific instructions provided by the supervisor.',
          ),
          blank,
          heading('IV.', [
            pw.TextSpan(text: 'GUIDELINES AND LIMITATIONS', style: bold),
          ], textAt: 1.0),
          para([
            const pw.TextSpan(
              text:
                  'To ensure professional conduct and safety, the following '
                  'limitations apply to all Student Assistants:',
            ),
          ]),
          for (final (i, item) in const [
            (
              'Confidentiality',
              ': The student must maintain absolute confidentiality '
                  'regarding any sensitive or proprietary information '
                  'encountered during their work.',
            ),
            (
              'Intellectual Property',
              ': Any work products or intellectual property created during '
                  'the scope of these duties belong exclusively to the '
                  'University.',
            ),
            (
              'Safety and Liability',
              ': The student is responsible for their own personal safety; '
                  'the University is not liable for injuries or accidents '
                  'occurring during work hours and does not provide insurance '
                  'coverage.',
            ),
            (
              'Task Limitations',
              ': Students should not be assigned tasks that involve handling '
                  'large sums of cash, access to high-level administrative '
                  'passwords, or unsupervised access to sensitive student '
                  'academic records.',
            ),
          ].indexed)
            para([
              pw.TextSpan(text: '${i + 1}. '),
              pw.TextSpan(text: item.$1, style: bold),
              pw.TextSpan(text: item.$2),
            ]),
          blank,
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 0.5 * inch),
            child: pw.Text('V. SIGNATORIES AND APPROVAL', style: bold),
          ),
          para([
            pw.TextSpan(text: 'Student Assistant', style: bold),
            const pw.TextSpan(
              text: ' I accept the terms and conditions set forth in this '
                  'agreement.',
            ),
          ]),
          blank,
          signature(f.studentSignedName),
          blank,
          para([
            pw.TextSpan(text: 'Immediate Supervisor', style: bold),
            const pw.TextSpan(
              text:
                  ' I certify that the student is assigned to my office and I '
                  'will oversee their duties and work schedule.',
            ),
          ]),
          blank,
          signature(f.supervisorSignedName),
          blank,
          para([
            pw.TextSpan(text: 'Office of the President', style: bold),
            const pw.TextSpan(text: ' Approved by:'),
          ]),
          blank,
          blank,
          pw.Text(
            '---------------------------------------------------------',
            style: body,
          ),
          pw.Text('University President / Representative / Date', style: body),
        ],
      ),
    );
    return PdfKit.save(doc);
  }
}
