import 'dart:typed_data';

import 'package:pdf/widgets.dart' as pw;

import '../../models/models.dart';
import 'letterheads.dart';
import 'pdf_kit.dart';
import 'pdf_widgets.dart';

/// The Student Assistant's DTR/Accomplishment Report/Class Schedule as a
/// PDF, laid out like assets/templates/dtr_accomplishment_report_template.docx
/// (long bond paper, the Student Affairs letterhead and the vision and
/// mission footer on every page). Day 1 to 31 are always listed, the days a
/// month doesn't have left blank, as on the paper form.
class DtrPdf {
  const DtrPdf._();

  static const layout = PdfPageLayout(
    format: PdfKit.longBond,
    marginTop: 1.33,
    marginBottom: 1.25,
    // The tables run from half an inch left of the text almost to the
    // paper's right edge, as in the template; the text keeps its 1-inch
    // margins through [_text].
    marginLeft: 0.51,
    marginRight: 0.09,
    header: PdfStrip(
      PdfStrip.studentServices,
      left: 0.62,
      top: 0.17,
      width: 7.023,
    ),
    footer: PdfStrip(
      PdfStrip.visionSans,
      left: 0.973,
      bottom: 0.26,
      width: 6.553,
    ),
  );

  /// Brings text in to the template's 1-inch margins.
  static const _text = pw.EdgeInsets.only(
    left: 0.49 * PdfKit.inch,
    right: 0.91 * PdfKit.inch,
  );

  /// Daily Time Record columns in points: Date, AM In, AM Out, PM In,
  /// PM Out, Total Hours, Accomplishment/s.
  ///
  /// The template's own widths left the tasks a narrow column and Word
  /// resizes it to fit; these are the widths Word ends up with, so a time
  /// stays on one line and the tasks get the room.
  static const _dayColumns = [40.0, 56.0, 56.0, 56.0, 56.0, 50.0, 225.0];

  /// Class Schedule columns: Course / Subject, Units, Monday … Saturday
  /// (Wednesday a little wider than the template's so its name fits).
  static const _scheduleColumns = [
    110.0,
    42.0,
    66.0,
    64.0,
    64.0,
    62.0,
    60.0,
    72.0,
  ];

  /// The form's class schedule has twelve rows.
  static const scheduleRows = 12;

  static Future<Uint8List> build(DtrAccomplishmentReportData data) async {
    final theme = await PdfKit.theme(
      serif: false,
      texts: [
        data.studentName,
        data.department,
        data.monthYearLabel,
        data.studentSignatureName,
        data.supervisorName,
        data.approverName,
        for (final d in data.days) d.note ?? '',
        for (final c in data.classSchedule) ...[
          c.course,
          c.monday,
          c.tuesday,
          c.wednesday,
          c.thursday,
          c.friday,
          c.saturday,
        ],
      ],
    );
    final doc = PdfKit.document(
      title: "Student Assistant's DTR/Accomplishment Report/Class Schedule",
    );
    const inch = PdfKit.inch;
    // Helvetica runs wider than the template's Aptos: half a point smaller
    // keeps the cells' lines as the template has them.
    const body = pw.TextStyle(fontSize: 10.5);
    final bold = body.copyWith(fontWeight: pw.FontWeight.bold);
    final underlinedBold = bold.copyWith(
      decoration: pw.TextDecoration.underline,
    );
    String v(String? s) => PdfBits.v(s ?? '');

    pw.Widget cell(
      String text, {
      pw.TextStyle? style,
      pw.TextAlign align = pw.TextAlign.center,
    }) => pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(4, 1.5, 4, 1.5),
      child: pw.Text(text, style: style ?? body, textAlign: align),
    );

    pw.Widget text(pw.Widget child) => pw.Padding(padding: _text, child: child);

    pw.Widget field(String label, String value) => text(
      pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.SizedBox(
            width: 2.55 * inch,
            child: pw.Text(label, style: bold),
          ),
          pw.Expanded(child: pw.Text(v(value), style: underlinedBold)),
        ],
      ),
    );

    pw.Widget lettered(String letter, String title) => pw.Padding(
      padding: const pw.EdgeInsets.only(left: 0.74 * inch),
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: 0.25 * inch,
            child: pw.Text(letter, style: bold),
          ),
          pw.Text(title, style: bold),
        ],
      ),
    );

    String hours(double? value) =>
        value == null ? '' : value.toStringAsFixed(1);

    final dayTable = pw.Table(
      border: PdfBits.cellBorder,
      tableWidth: pw.TableWidth.min,
      columnWidths: {
        for (final (i, w) in _dayColumns.indexed) i: pw.FixedColumnWidth(w),
      },
      children: [
        pw.TableRow(
          repeat: true,
          children: [
            for (final label in const [
              'Date',
              'AM In',
              'AM Out',
              'PM IN',
              'PM Out',
              'Total Hours',
              'Accomplishment/s',
            ])
              cell(label, style: bold),
          ],
        ),
        for (var day = 1; day <= 31; day++)
          () {
            final row = data.days.length >= day ? data.days[day - 1] : null;
            return pw.TableRow(
              children: [
                cell('$day', align: pw.TextAlign.right),
                cell(v(row?.amIn)),
                cell(v(row?.amOut)),
                cell(v(row?.pmIn)),
                cell(v(row?.pmOut)),
                cell(hours(row?.totalHours), style: bold),
                cell(v(row?.note), align: pw.TextAlign.left),
              ],
            );
          }(),
      ],
    );
    final totalRow = pw.Table(
      border: PdfBits.cellBorder,
      tableWidth: pw.TableWidth.min,
      columnWidths: {
        0: pw.FixedColumnWidth(
          _dayColumns.sublist(0, 5).fold(0.0, (a, b) => a + b),
        ),
        1: pw.FixedColumnWidth(_dayColumns[5]),
        2: pw.FixedColumnWidth(_dayColumns[6]),
      },
      children: [
        pw.TableRow(
          children: [
            cell('Total No. of Hours', style: bold, align: pw.TextAlign.left),
            cell(data.totalHours.toStringAsFixed(1), style: bold),
            pw.SizedBox(),
          ],
        ),
      ],
    );

    pw.Widget scheduleCell(String text, {pw.TextStyle? style}) => pw.Padding(
      padding: const pw.EdgeInsets.fromLTRB(4, 1.5, 4, 1.5),
      child: pw.ConstrainedBox(
        // Room for two lines, as the form leaves.
        constraints: const pw.BoxConstraints(minHeight: 26),
        child: pw.Text(text, style: style ?? body),
      ),
    );
    final scheduleTable = pw.Table(
      border: PdfBits.cellBorder,
      tableWidth: pw.TableWidth.min,
      columnWidths: {
        for (final (i, w) in _scheduleColumns.indexed)
          i: pw.FixedColumnWidth(w),
      },
      children: [
        pw.TableRow(
          children: [
            for (final label in const [
              'Course / Subject',
              'Units',
              'Monday',
              'Tuesday',
              'Wednesday',
              'Thursday',
              'Friday',
              'Saturday',
            ])
              cell(label, style: bold, align: pw.TextAlign.left),
          ],
        ),
        for (var i = 0; i < scheduleRows; i++)
          () {
            final row = data.classSchedule.length > i
                ? data.classSchedule[i]
                : null;
            return pw.TableRow(
              children: [
                scheduleCell(v(row?.course), style: bold),
                scheduleCell(v(row?.units)),
                scheduleCell(v(row?.monday)),
                scheduleCell(v(row?.tuesday)),
                scheduleCell(v(row?.wednesday)),
                scheduleCell(v(row?.thursday)),
                scheduleCell(v(row?.friday)),
                scheduleCell(v(row?.saturday)),
              ],
            );
          }(),
        pw.TableRow(
          children: [
            cell('Total Units', style: bold, align: pw.TextAlign.left),
            cell(data.totalUnits, style: bold),
            for (var i = 0; i < 6; i++) pw.SizedBox(),
          ],
        ),
      ],
    );

    pw.Widget signer(String heading, String name, List<String> caption) =>
        pw.SizedBox(
          width: 2.6 * inch,
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(heading, style: bold),
              pw.SizedBox(height: 16),
              pw.SizedBox(
                width: 2.24 * inch,
                child: pw.Center(child: pw.Text(v(name), style: body)),
              ),
              pw.Container(
                width: 2.24 * inch,
                margin: const pw.EdgeInsets.only(top: 6, bottom: 3),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(bottom: pw.BorderSide(width: 0.7)),
                ),
              ),
              for (final line in caption)
                pw.SizedBox(
                  width: 2.24 * inch,
                  child: pw.Center(child: pw.Text(line, style: body)),
                ),
            ],
          ),
        );

    final signatures = pw.Inseparable(
      child: pw.Padding(
        padding: const pw.EdgeInsets.only(top: 34),
        child: pw.Column(
          children: [
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                signer('Prepared by:', data.studentSignatureName, const [
                  'Signature Over Printed Name',
                  'of Student Assistant',
                ]),
                pw.SizedBox(width: 0.7 * inch),
                signer('Verified and Checked by:', data.supervisorName, const [
                  'Signature Over Printed Name',
                  'of Immediate Supervisor',
                ]),
              ],
            ),
            pw.SizedBox(height: 40),
            pw.Text('Approved:', style: bold),
            pw.SizedBox(height: 14),
            pw.Text(v(data.approverName), style: body),
            pw.Container(
              width: 2.9 * inch,
              margin: const pw.EdgeInsets.only(top: 6, bottom: 3),
              decoration: const pw.BoxDecoration(
                border: pw.Border(bottom: pw.BorderSide(width: 0.7)),
              ),
            ),
            pw.Text('Head, Student Assistantship', style: body),
          ],
        ),
      ),
    );

    doc.addPage(
      pw.MultiPage(
        pageTheme: await layout.pageTheme(theme),
        build: (_) => [
          text(
            pw.Center(
              child: pw.Text(
                "STUDENT ASSISTANT'S DTR/ACCOMPLISHMENT REPORT/CLASS SCHEDULE",
                style: bold.copyWith(fontSize: 12),
              ),
            ),
          ),
          pw.SizedBox(height: 18),
          field('Name of Student Assistant:', data.studentName),
          field('Assigned College/Department:', data.department),
          field('For the Month/Year:', data.monthYearLabel),
          pw.SizedBox(height: 14),
          lettered('A.', 'Daily Time Record'),
          dayTable,
          totalRow,
          pw.SizedBox(height: 28),
          text(
            pw.Text(
              'Note: Submit this form along with supporting documents if '
              'required. All entries must be truthful and accurate',
              style: body.copyWith(
                fontSize: 9.5,
                fontStyle: pw.FontStyle.italic,
              ),
            ),
          ),
          pw.SizedBox(height: 20),
          // The heading goes with its table.
          pw.Inseparable(
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                lettered('B.', 'Class Schedule'),
                pw.SizedBox(height: 12),
                scheduleTable,
              ],
            ),
          ),
          text(signatures),
        ],
      ),
    );
    return PdfKit.save(doc);
  }
}
