import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../models/application_form.dart';
import 'letterheads.dart';
import 'pdf_kit.dart';
import 'pdf_widgets.dart';

/// The Application Form for Student Assistantship as a PDF, laid out like
/// assets/templates/application_form_template.docx (A4, the Office of
/// Student Affairs and Services letterhead, the vision and mission footer).
///
/// Like the Word form, its boxes reach past the right margin: the page's
/// right margin is narrow and the text under the boxes keeps the form's own
/// margin.
class ApplicationFormPdf {
  const ApplicationFormPdf._();

  static const layout = PdfPageLayout(
    format: PdfKit.a4,
    marginTop: 1.6,
    marginBottom: 1.57,
    marginLeft: 1.0,
    marginRight: 0.27,
    header: PdfStrip(
      PdfStrip.studentServicesA4,
      left: 0.62,
      top: 0.347,
      width: 7.010,
    ),
    footer: PdfStrip(
      PdfStrip.visionSerifWide,
      left: 0.973,
      bottom: 0.483,
      width: 6.323,
    ),
  );

  /// The other requirements listed at the foot of the form.
  static const otherRequirements = [
    '2x2 ID Picture',
    'Photocopy of Latest Certificate of Registration (COR)',
    'Photocopy of Latest Final Grades Reports (FRG)',
    'Photocopy of Class Schedule',
    'Certificate of Good Moral',
    "Parents' Letter of Consent (Notarized)",
  ];

  /// [photoBytes] is the applicant's 2x2 picture (JPEG, PNG, WEBP or GIF);
  /// without one, or when it can't be read, the box says "2 x 2" as the
  /// blank form does.
  static Future<Uint8List> build(
    ApplicationFormData data, {
    Uint8List? photoBytes,
  }) async {
    final siblings = data.siblings.where((s) => !s.isEmpty).toList();
    final organizations = data.organizations.where((o) => !o.isEmpty).toList();
    final theme = await PdfKit.theme(
      serif: true,
      texts: [
        ...data.toJson().values.whereType<String>(),
        for (final s in siblings) ...[
          s.name,
          s.age,
          s.schoolOrOccupation,
          s.program,
        ],
        for (final o in organizations) ...[o.name, o.position],
      ],
    );
    final doc = PdfKit.document(
      title: 'Application Form for Student Assistantship',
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
    const body = pw.TextStyle(fontSize: 9, lineSpacing: 1);
    final bold = body.copyWith(fontWeight: pw.FontWeight.bold);
    final italic = body.copyWith(fontStyle: pw.FontStyle.italic);
    String v(String s) => PdfBits.v(s.trim());

    // A bold label followed by its value, wrapping like the form's text.
    pw.Widget labelled(String label, String value) => pw.RichText(
      text: pw.TextSpan(
        children: [
          pw.TextSpan(text: label, style: bold),
          pw.TextSpan(text: ' ${v(value)}', style: body),
        ],
      ),
    );

    pw.Widget cellBox(pw.Widget child, {double minHeight = 0}) => pw.Container(
      constraints: pw.BoxConstraints(minHeight: minHeight),
      padding: const pw.EdgeInsets.fromLTRB(1.5, 1.5, 2, 2),
      child: child,
    );

    // One row of boxes, [cells] given as (width in inches, content).
    pw.Widget row(
      List<(double, pw.Widget)> cells, {
      double minHeight = 0,
      double indent = 0.08,
    }) => pw.Padding(
      padding: pw.EdgeInsets.only(left: indent * inch),
      child: pw.Table(
        tableWidth: pw.TableWidth.min,
        border: PdfBits.cellBorder,
        defaultVerticalAlignment: pw.TableCellVerticalAlignment.full,
        columnWidths: {
          for (var i = 0; i < cells.length; i++)
            i: pw.FixedColumnWidth(cells[i].$1 * inch),
        },
        children: [
          pw.TableRow(
            children: [
              for (final cell in cells)
                cellBox(cell.$2, minHeight: minHeight * inch),
            ],
          ),
        ],
      ),
    );

    pw.Widget band(String text) => pw.Container(
      width: 1.74 * inch,
      color: PdfColors.black,
      padding: const pw.EdgeInsets.fromLTRB(3, 2.5, 3, 2.5),
      child: pw.Text(
        text,
        style: bold.copyWith(color: PdfColors.white, fontSize: 9.5),
      ),
    );

    final semester = ApplicationFormData.normalizeSemester(data.semester);
    final residing = data.residingAt.trim();
    final withGuardian = residing == 'With Guardian';

    pw.Widget term(String label, String value) => pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Text(label, style: bold),
        pw.SizedBox(width: 3),
        PdfBits.checkBox(checked: semester == value, size: 8.5),
      ],
    );

    // ── The title box ─────────────────────────
    final titleBox = pw.Container(
      decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.7)),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            width: 3.565 * inch,
            height: 1.035 * inch,
            alignment: pw.Alignment.center,
            decoration: const pw.BoxDecoration(
              border: pw.Border(right: pw.BorderSide(width: 0.7)),
            ),
            child: pw.Text(
              'APPLICATION FORM FOR STUDENT\nASSISTANTSHIP\n(NEW APPLICANT)',
              style: bold.copyWith(fontSize: 9.5, lineSpacing: 3),
              textAlign: pw.TextAlign.center,
            ),
          ),
          pw.Expanded(
            child: pw.Column(
              children: [
                pw.Container(
                  height: 0.593 * inch,
                  width: double.infinity,
                  alignment: pw.Alignment.center,
                  decoration: const pw.BoxDecoration(
                    border: pw.Border(bottom: pw.BorderSide(width: 0.7)),
                  ),
                  child: pw.Column(
                    mainAxisAlignment: pw.MainAxisAlignment.center,
                    children: [
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.center,
                        children: [
                          term('1st Sem', '1st Sem'),
                          pw.SizedBox(width: 10),
                          term('2nd Sem', '2nd Sem'),
                          pw.SizedBox(width: 10),
                          term('Midyear', 'Midyear'),
                        ],
                      ),
                      pw.SizedBox(height: 5),
                      pw.Text(
                        'A.Y. ${v(data.academicYear)}',
                        style: bold.copyWith(
                          decoration: pw.TextDecoration.underline,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.Container(
                  height: 0.442 * inch,
                  alignment: pw.Alignment.bottomCenter,
                  padding: const pw.EdgeInsets.only(bottom: 4),
                  child: pw.Text('Effective Date: February 2023', style: bold),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    // ── Personal data ─────────────────────────
    // Columns of the personal data boxes, in inches.
    const c0 = 2.068, c1 = 0.778, c2 = 1.117, c3 = 1.505, cPhoto = 1.431;
    const leftPart = c0 + c1 + c2 + c3;

    // The name, each part above its label.
    const nameColumns = [1.32, 1.62, 2.07];
    pw.Widget nameLine(List<String> parts, pw.TextStyle style) => pw.Row(
      children: [
        pw.SizedBox(width: 0.42 * inch),
        for (var i = 0; i < parts.length; i++)
          pw.SizedBox(
            width: nameColumns[i] * inch,
            child: pw.Text(
              parts[i],
              style: style,
              textAlign: pw.TextAlign.center,
            ),
          ),
      ],
    );

    final nameBox = pw.Container(
      width: leftPart * inch,
      constraints: const pw.BoxConstraints(minHeight: 0.62 * inch),
      padding: const pw.EdgeInsets.fromLTRB(1.5, 12, 2, 4),
      decoration: const pw.BoxDecoration(
        border: pw.Border(
          left: pw.BorderSide(width: 0.6),
          top: pw.BorderSide(width: 0.6),
        ),
      ),
      child: pw.Stack(
        children: [
          pw.Text('Name:', style: bold),
          pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              nameLine([
                v(data.surname).toUpperCase(),
                v(data.firstName),
                v(data.middleName),
              ], body),
              pw.SizedBox(height: 6),
              nameLine(['Surname', 'First Name', 'Middle Name'], body),
            ],
          ),
        ],
      ),
    );

    final scholarships = data.existingScholarships.trim().isEmpty
        ? 'None'
        : data.existingScholarships;

    final idGrid = pw.Table(
      tableWidth: pw.TableWidth.min,
      border: PdfBits.cellBorder,
      defaultVerticalAlignment: pw.TableCellVerticalAlignment.full,
      columnWidths: const {
        0: pw.FixedColumnWidth(c0 * inch),
        1: pw.FixedColumnWidth((c1 + c2) * inch),
        2: pw.FixedColumnWidth(c3 * inch),
      },
      children: [
        pw.TableRow(
          children: [
            cellBox(
              labelled('Student Number:', data.studentNumber),
              minHeight: 0.374 * inch,
            ),
            cellBox(labelled('Program of Study & Year:', data.programAndYear)),
            cellBox(pw.Text('Existing Scholarship/s, if any:', style: bold)),
          ],
        ),
        pw.TableRow(
          children: [
            cellBox(
              labelled(
                'Remaining Units Including This Term:',
                data.remainingUnits,
              ),
              minHeight: 0.374 * inch,
            ),
            cellBox(
              labelled('Remaining Terms to Graduate:', data.remainingTerms),
            ),
            cellBox(
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 6),
                child: pw.Text(v(scholarships), style: body),
              ),
            ),
          ],
        ),
      ],
    );

    final photoBox = pw.Container(
      decoration: pw.BoxDecoration(border: pw.Border.all(width: 0.6)),
      padding: const pw.EdgeInsets.only(top: 4),
      alignment: pw.Alignment.topCenter,
      child: photo == null
          ? pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Text('2 x 2', style: body),
            )
          : pw.SizedBox(
              width: 1.31 * inch,
              height: 1.31 * inch,
              child: pw.ClipRect(child: pw.Image(photo, fit: pw.BoxFit.cover)),
            ),
    );

    final personalTop = pw.Padding(
      padding: const pw.EdgeInsets.only(left: 0.08 * inch),
      child: pw.Table(
        tableWidth: pw.TableWidth.min,
        defaultVerticalAlignment: pw.TableCellVerticalAlignment.full,
        columnWidths: const {
          0: pw.FixedColumnWidth(leftPart * inch),
          1: pw.FixedColumnWidth(cPhoto * inch),
        },
        children: [
          pw.TableRow(
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Row(
                    children: [
                      band('PERSONAL DATA'),
                      pw.Expanded(
                        child: pw.Container(
                          height: 0.2 * inch,
                          decoration: const pw.BoxDecoration(
                            border: pw.Border(
                              bottom: pw.BorderSide(width: 0.6),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  nameBox,
                  idGrid,
                ],
              ),
              photoBox,
            ],
          ),
        ],
      ),
    );

    final residingAt = pw.Wrap(
      spacing: 9,
      runSpacing: 3,
      crossAxisAlignment: pw.WrapCrossAlignment.center,
      children: [
        pw.Text('Residing at:', style: bold),
        PdfBits.checkItem(
          residing == 'Boarding House',
          'Boarding House',
          style: body,
          size: 8.5,
        ),
        PdfBits.checkItem(
          residing == "Parent's House",
          "Parent's House",
          style: body,
          size: 8.5,
        ),
        PdfBits.checkItem(
          withGuardian,
          withGuardian && data.guardianName.trim().isNotEmpty
              ? 'With Guardian: ${v(data.guardianName)}'
              : 'With Guardian:',
          style: body,
          size: 8.5,
        ),
      ],
    );

    final emergency = pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('Contact Person In Case of Emergency:', style: bold),
        pw.Text(v(data.emergencyContactName), style: body),
        pw.SizedBox(height: 8),
        pw.Text('Contact Number:', style: bold),
        pw.Text(v(data.emergencyContactNumber), style: body),
      ],
    );

    // ── Family background ─────────────────────
    const fNameW = 5.74, fAgeW = 1.1;
    const occW = 3.457, incomeW = 3.383;
    const homeW = 3.937, homeContactW = 2.903;
    const sibW = [2.324, 0.645, 2.134, 1.737];
    const familyW = 6.84;

    pw.Widget centred(String text, [pw.TextStyle? style]) =>
        pw.Text(text, style: style ?? bold, textAlign: pw.TextAlign.center);

    final siblingRows = [
      for (var i = 0; i < (siblings.length < 3 ? 3 : siblings.length); i++)
        i < siblings.length ? siblings[i] : const SiblingEntry(),
    ];

    final siblingTable = pw.Padding(
      padding: const pw.EdgeInsets.only(left: 0.08 * inch),
      child: pw.Table(
        tableWidth: pw.TableWidth.min,
        border: PdfBits.cellBorder,
        columnWidths: {
          for (var i = 0; i < sibW.length; i++)
            i: pw.FixedColumnWidth(sibW[i] * inch),
        },
        children: [
          pw.TableRow(
            children: [
              cellBox(
                pw.Column(
                  children: [
                    centred(
                      'Brothers/ Sisters',
                      bold.copyWith(decoration: pw.TextDecoration.underline),
                    ),
                    centred('(use extra sheet of paper if necessary)', italic),
                    centred('Name'),
                  ],
                ),
                minHeight: 0.75 * inch,
              ),
              cellBox(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 10),
                  child: centred('Age'),
                ),
              ),
              cellBox(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 10),
                  child: centred('School/\nLocation or\nOccupation/\nCompany'),
                ),
              ),
              cellBox(
                pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 10),
                  child: centred('Program Presently Taking/\nFinished'),
                ),
              ),
            ],
          ),
          for (final s in siblingRows)
            pw.TableRow(
              children: [
                cellBox(
                  pw.Text(v(s.name), style: body),
                  minHeight: 0.17 * inch,
                ),
                cellBox(
                  pw.Text(
                    v(s.age),
                    style: body,
                    textAlign: pw.TextAlign.center,
                  ),
                ),
                cellBox(pw.Text(v(s.schoolOrOccupation), style: body)),
                cellBox(pw.Text(v(s.program), style: body)),
              ],
            ),
        ],
      ),
    );

    final siblingTotals = row([
      (
        familyW,
        pw.RichText(
          text: pw.TextSpan(
            style: body,
            children: [
              pw.TextSpan(text: 'Total Number of Sibling/s: ', style: bold),
              pw.TextSpan(text: '${v(data.totalSiblings)}     '),
              pw.TextSpan(text: 'Number of Working Sibling/s: ', style: bold),
              pw.TextSpan(text: '${v(data.workingSiblings)}     '),
              pw.TextSpan(text: 'Number of Studying Sibling/s: ', style: bold),
              pw.TextSpan(text: v(data.studyingSiblings)),
            ],
          ),
        ),
      ),
    ], minHeight: 0.34);

    // ── Page two: reasons, organizations, signatures ──
    // The text under the boxes keeps the form's own margins.
    const textIndent = 0.1;
    const textRight = 0.9;
    pw.Widget text(pw.Widget child, {double left = textIndent}) => pw.Padding(
      padding: pw.EdgeInsets.only(left: left * inch, right: textRight * inch),
      child: child,
    );

    const orgNameW = 3.82, orgGapW = 0.21, orgPositionW = 2.23;
    pw.Widget underlinedCell(pw.Widget child, double width) => pw.Container(
      width: width * inch,
      constraints: const pw.BoxConstraints(minHeight: 0.22 * inch),
      padding: const pw.EdgeInsets.fromLTRB(8, 4, 4, 1.5),
      decoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(width: 0.7)),
      ),
      child: child,
    );

    final orgRows = [
      for (
        var i = 0;
        i < (organizations.length < 3 ? 3 : organizations.length);
        i++
      )
        i < organizations.length ? organizations[i] : const OrganizationEntry(),
    ];

    pw.Widget pair(pw.Widget a, pw.Widget b) => pw.Padding(
      padding: const pw.EdgeInsets.only(left: textIndent * inch),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          a,
          pw.SizedBox(width: orgGapW * inch),
          b,
        ],
      ),
    );

    // The signing lines under "Endorsed by:" and "Approved by:".
    pw.Widget signOff(String label, double lineWidth, List<String> below) =>
        pw.Padding(
          padding: const pw.EdgeInsets.only(left: 1.0 * inch),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.SizedBox(
                width: 0.97 * inch,
                child: pw.Text(label, style: bold),
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(
                    width: lineWidth * inch,
                    height: 0.2 * inch,
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(bottom: pw.BorderSide(width: 0.7)),
                    ),
                  ),
                  pw.SizedBox(height: 3),
                  for (final line in below)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(left: 0.08 * inch),
                      child: pw.Text(
                        line,
                        style: body.copyWith(lineSpacing: 3),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );

    final reasons = v(data.reasonsForAvailing);

    doc.addPage(
      pw.MultiPage(
        pageTheme: await layout.pageTheme(theme),
        build: (_) => [
          titleBox,
          pw.SizedBox(height: 0.19 * inch),
          personalTop,
          row([
            (c0, labelled('Date of Birth:', data.dateOfBirth)),
            (c1, labelled('Age:', data.age)),
            (c2, labelled('Place of Birth:', data.placeOfBirth)),
            (c3 + cPhoto, labelled('E-mail Address:', data.email)),
          ], minHeight: 0.374),
          row([
            (c0, labelled('Citizenship:', data.citizenship)),
            (c1, labelled('Gender:', data.gender)),
            (c2, labelled('Civil Status:', data.civilStatus)),
            (c3 + cPhoto, labelled('Religion:', data.religion)),
          ], minHeight: 0.374),
          row([
            (c0 + c1 + c2, residingAt),
            (c3 + cPhoto, emergency),
          ], minHeight: 0.56),
          row([
            (
              c0 + c1 + c2,
              labelled('Permanent Address:', data.permanentAddress),
            ),
            (c3 + cPhoto, labelled('Contact Number:', data.contactNumber)),
          ], minHeight: 0.416),
          row([
            (
              c0 + c1 + c2,
              pw.Text(
                "General Weighted Average for the Last Semester's Attended:",
                style: bold,
              ),
            ),
            (c3 + cPhoto, pw.Text(v(data.gwa), style: body)),
          ], minHeight: 0.416),
          pw.SizedBox(height: 0.17 * inch),
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 0.08 * inch),
            child: band('FAMILY BACKGROUND'),
          ),
          row([
            (fNameW, labelled("Father's Name:", data.fatherName)),
            (fAgeW, labelled('Age:', data.fatherAge)),
          ], minHeight: 0.336),
          row([
            (occW, labelled('Occupation:', data.fatherOccupation)),
            (
              incomeW,
              labelled('Net Annual Income:', data.fatherNetAnnualIncome),
            ),
          ], minHeight: 0.336),
          row([
            (fNameW, labelled("Mother's Name:", data.motherName)),
            (fAgeW, labelled('Age:', data.motherAge)),
          ], minHeight: 0.336),
          row([
            (occW, labelled('Occupation:', data.motherOccupation)),
            (
              incomeW,
              labelled('Net Annual Income:', data.motherNetAnnualIncome),
            ),
          ], minHeight: 0.336),
          row([
            (homeW, labelled('Home Address:', data.familyHomeAddress)),
            (
              homeContactW,
              labelled('Contact Number/s:', data.familyContactNumbers),
            ),
          ], minHeight: 0.336),
          siblingTable,
          siblingTotals,
          pw.SizedBox(height: 0.45 * inch),
          text(
            pw.Text(
              'Reason/s for Availing Student Assistantship:',
              style: bold,
            ),
          ),
          if (reasons.isNotEmpty) text(pw.Text(reasons, style: body), left: 0),
          pw.SizedBox(height: 10),
          text(
            pw.RichText(
              text: pw.TextSpan(
                style: body,
                children: [
                  pw.TextSpan(
                    text: 'Current Membership in Organizations',
                    style: bold,
                  ),
                  const pw.TextSpan(
                    text: ' (in and off-campus)/ Extra - Curricular Activities',
                  ),
                ],
              ),
            ),
          ),
          pw.SizedBox(height: 3),
          pair(
            pw.SizedBox(
              width: orgNameW * inch,
              child: centred('Name of Organization/s'),
            ),
            pw.SizedBox(width: orgPositionW * inch, child: centred('Position')),
          ),
          for (final o in orgRows)
            pair(
              underlinedCell(pw.Text(v(o.name), style: body), orgNameW),
              underlinedCell(pw.Text(v(o.position), style: body), orgPositionW),
            ),
          pw.SizedBox(height: 12),
          text(
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 0.0),
              child: pw.Text(
                '              I hereby certify that the above information is '
                'true and correct. Any misinterpretation of facts will render '
                'this form invalid and will immediately disqualify my '
                'application to this student assistantship.',
                style: italic.copyWith(lineSpacing: 2.5),
              ),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Inseparable(
            child: pair(
              underlinedCell(
                centred(v(data.fullNameDisplay).toUpperCase()),
                3.47,
              ),
              pw.Padding(
                padding: const pw.EdgeInsets.only(left: 0.52 * inch),
                child: underlinedCell(centred(v(data.dateSubmitted)), 2.08),
              ),
            ),
          ),
          pair(
            pw.SizedBox(
              width: 3.47 * inch,
              child: pw.Padding(
                padding: const pw.EdgeInsets.only(top: 3),
                child: centred("Student's Signature Above Printed Name", body),
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 0.52 * inch),
              child: pw.SizedBox(
                width: 2.08 * inch,
                child: pw.Padding(
                  padding: const pw.EdgeInsets.only(top: 3),
                  child: centred('Date Submitted', body),
                ),
              ),
            ),
          ),
          pw.SizedBox(height: 0.55 * inch),
          pw.Inseparable(
            child: signOff('Endorsed by:', 1.81, [
              'Head, Student Assistantship,',
              'Economic Enterprise Development',
            ]),
          ),
          pw.SizedBox(height: 0.7 * inch),
          pw.Inseparable(
            child: signOff('Approved by:', 2.95, [
              'Signature over Printed Name of Immediate Head/Supervisor',
            ]),
          ),
          pw.SizedBox(height: 0.75 * inch),
          // Centred on the page, as the form has it.
          pw.Inseparable(
            child: pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.only(right: 0.73 * inch),
              child: pw.Column(
                children: [
                  centred('Other Requirements:'),
                  for (final item in otherRequirements)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(top: 2.5),
                      child: centred(item, italic),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return PdfKit.save(doc);
  }
}
