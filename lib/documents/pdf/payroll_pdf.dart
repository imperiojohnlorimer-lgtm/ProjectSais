import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../models/models.dart';
import '../fields/payroll_pages.dart';
import 'letterheads.dart';
import 'pdf_kit.dart';
import 'pdf_widgets.dart';

/// The Hourly Wage Payroll as a PDF, laid out like
/// assets/templates/payroll_template.docx: A4 landscape, the wide maroon
/// letterhead, the contact footer, one sheet of [payrollRowsPerSheet] rows
/// per page with its totals and signatory block (the block goes on to the
/// next page when the rows fill the first, as in Word).
class PayrollPdf {
  const PayrollPdf._();

  static const layout = PdfPageLayout(
    format: PdfKit.a4Landscape,
    marginTop: 1.42,
    marginBottom: 0.95,
    marginLeft: 1,
    marginRight: 1,
    header: PdfStrip(PdfStrip.maroonWide, left: 0.89, top: 0.48, width: 9.81),
    footer: PdfStrip(PdfStrip.contact, left: 0.96, bottom: 0.48, width: 6.28),
  );

  /// The template's column widths in points (twips / 20), left to right:
  /// No., Name, Designation, Hours, Rate, Total, Undertime Hrs., Mins.,
  /// Amount, Gross, Taxes, SSS, Net Pay, Signature, Remarks.
  static const _widths = <double>[
    19.5,
    80.85,
    54.1,
    31.2,
    27.95,
    38.7,
    21.45,
    22.9,
    31.05,
    38.7,
    38.7,
    23.4,
    129.65,
    56.85,
    61,
  ];

  static double _span(int from, int to) =>
      _widths.sublist(from, to).fold(0.0, (a, b) => a + b);

  static Future<Uint8List> build(PayrollSheet payroll) async {
    final texts = <String>[
      payroll.entityName,
      payroll.payrollNo,
      payroll.fundCluster,
      for (final s in payroll.signatories) ...[s.name, s.title],
      for (final e in payroll.entries) ...[
        e.name,
        e.designation,
        e.campus,
        e.remarks,
      ],
    ];
    final theme = await PdfKit.theme(serif: true, texts: texts);
    final doc = PdfKit.document(title: 'Hourly Wage Payroll');
    const cell7 = pw.TextStyle(fontSize: 7);
    final cell7b = cell7.copyWith(fontWeight: pw.FontWeight.bold);
    const text8 = pw.TextStyle(fontSize: 8);
    final text8b = text8.copyWith(fontWeight: pw.FontWeight.bold);
    final caption = cell7.copyWith(fontStyle: pw.FontStyle.italic);
    String v(String s) => PdfBits.v(s);

    pw.Widget cellText(
      String text,
      pw.TextStyle style, {
      pw.TextAlign align = pw.TextAlign.center,
      double vertical = 1.5,
    }) => pw.Padding(
      padding: pw.EdgeInsets.symmetric(horizontal: 2, vertical: vertical),
      child: pw.Text(text, style: style, textAlign: align),
    );

    // One table row as its own table, so rows of different shapes (a
    // campus across the whole width, totals under several columns) stack
    // into one grid. [cells] pairs each cell's width with its content.
    pw.Widget gridRow(
      List<(double, pw.Widget)> cells, {
      PdfColor? fill,
      pw.TableCellVerticalAlignment align = pw.TableCellVerticalAlignment.top,
    }) => pw.Table(
      border: PdfBits.cellBorder,
      tableWidth: pw.TableWidth.min,
      columnWidths: {
        for (final (i, (w, _)) in cells.indexed) i: pw.FixedColumnWidth(w),
      },
      children: [
        pw.TableRow(
          verticalAlignment: align,
          decoration: fill == null ? null : pw.BoxDecoration(color: fill),
          children: [for (final (_, c) in cells) c],
        ),
      ],
    );

    // The heading row is a fixed height: the tallest label ("Number of
    // Hours Worked") takes three lines.
    const headingHeight = 30.0;
    const undertimeLabelHeight = 11.0;
    pw.Widget headerCell(String text) => pw.SizedBox(
      height: headingHeight,
      child: pw.Center(child: cellText(text, cell7b)),
    );

    // The heading row; Undertime sits over its Hrs. / Mins. / Amount.
    final undertime = pw.Column(
      children: [
        pw.SizedBox(
          height: undertimeLabelHeight,
          child: pw.Center(child: pw.Text('Undertime', style: cell7b)),
        ),
        pw.SizedBox(
          height: headingHeight - undertimeLabelHeight,
          child: pw.Container(
            decoration: const pw.BoxDecoration(
              border: pw.Border(top: pw.BorderSide(width: 0.6)),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.stretch,
              children: [
                for (final (i, label) in const [
                  'Hrs.',
                  'Mins.',
                  'Amount',
                ].indexed)
                  pw.Container(
                    width: _widths[6 + i],
                    decoration: i == 0
                        ? null
                        : const pw.BoxDecoration(
                            border: pw.Border(left: pw.BorderSide(width: 0.6)),
                          ),
                    alignment: pw.Alignment.topCenter,
                    child: cellText(label, cell7b),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
    final heading = gridRow([
      (_widths[0], headerCell('No.')),
      (_widths[1], headerCell('Name')),
      (_widths[2], headerCell('Designation')),
      (_widths[3], headerCell('Number of Hours Worked')),
      (_widths[4], headerCell('Rate per Hour')),
      (_widths[5], headerCell('Total Amount')),
      (_span(6, 9), undertime),
      (_widths[9], headerCell('Gross Amount Earned')),
      (_widths[10], headerCell('Taxes Withheld')),
      (_widths[11], headerCell('SSS')),
      (_widths[12], headerCell('Net Pay')),
      (_widths[13], headerCell('Signature or Thumbmark')),
      (_widths[14], headerCell('Remarks')),
    ]);

    pw.Widget summary(String label, PayrollTotals t) {
      pw.Widget money(double value) => cellText(
        payrollMoney(value),
        cell7b,
        align: pw.TextAlign.right,
        vertical: 4,
      );
      final empty = pw.SizedBox();
      return gridRow([
        (
          _span(0, 3),
          cellText(label, cell7b, align: pw.TextAlign.left, vertical: 4),
        ),
        (_widths[3], empty),
        (_widths[4], empty),
        (_widths[5], money(t.total)),
        (_widths[6], empty),
        (_widths[7], empty),
        (_widths[8], money(t.undertime)),
        (_widths[9], money(t.gross)),
        (_widths[10], money(t.taxes)),
        (_widths[11], money(t.sss)),
        (_widths[12], money(t.net)),
        (_widths[13], empty),
        (_widths[14], empty),
      ]);
    }

    pw.Widget campusRow(String campus) =>
        gridRow(fill: const PdfColor.fromInt(0xFFD9D9D9), [
          (
            _span(0, _widths.length),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 3),
              child: pw.Center(child: pw.Text(v(campus), style: cell7b)),
            ),
          ),
        ]);

    pw.Widget studentRow(int number, PayrollSheetEntry e) {
      pw.Widget c(String text, [pw.TextAlign align = pw.TextAlign.center]) =>
          // Room to sign in the Signature column, as on the form.
          cellText(text, cell7, align: align, vertical: 4);
      const right = pw.TextAlign.right;
      return gridRow([
        (_widths[0], c('$number')),
        (_widths[1], c(v(e.name), pw.TextAlign.left)),
        (_widths[2], c(v(e.designation))),
        (_widths[3], c(payrollHours(e.hoursWorked))),
        (_widths[4], c(payrollMoney(e.ratePerHour))),
        (_widths[5], c(payrollMoney(e.totalAmount), right)),
        // Blank rather than zero where the sample leaves the cell empty.
        (_widths[6], c(e.undertimeHours == 0 ? '' : '${e.undertimeHours}')),
        (_widths[7], c('${e.undertimeMinutes}')),
        (_widths[8], c(payrollMoney(e.undertimeAmount), right)),
        (_widths[9], c(payrollMoney(e.grossAmount), right)),
        (
          _widths[10],
          c(e.taxesWithheld == 0 ? '' : payrollMoney(e.taxesWithheld)),
        ),
        (_widths[11], c(e.sss == 0 ? '' : payrollMoney(e.sss))),
        (_widths[12], c(payrollMoney(e.netPay), right)),
        (_widths[13], pw.SizedBox()),
        (_widths[14], c(v(e.remarks))),
      ]);
    }

    // A signatory box: its heading, then the name, title and captions.
    pw.Widget box(
      String heading,
      PayrollSignatory signatory,
      String signatureCaption, {
      String? office,
      double gap = 10,
    }) => pw.Padding(
      padding: const pw.EdgeInsets.only(right: 12),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(heading, style: text8b),
          pw.SizedBox(height: gap),
          pw.Center(child: pw.Text(v(signatory.name), style: text8b)),
          pw.SizedBox(height: 1),
          pw.Center(child: pw.Text(v(signatory.title), style: text8)),
          pw.SizedBox(height: 1),
          pw.Row(
            children: [
              pw.Expanded(
                child: pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Text(signatureCaption, style: caption),
                ),
              ),
              pw.SizedBox(width: 52),
              pw.SizedBox(width: 70, child: pw.Text('Date', style: cell7)),
            ],
          ),
          if (office != null) ...[
            pw.SizedBox(height: 1),
            pw.Center(child: pw.Text(office, style: cell7)),
          ],
        ],
      ),
    );

    final signatories = payroll.signatories;
    // Kept on one page: MultiPage would split a Column.
    final signatureBlock = pw.Inseparable(
      child: pw.Padding(
        padding: const pw.EdgeInsets.only(top: 18),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: 338,
                  child: box(
                    'A   CERTIFIED: Services duly rendered as stated.',
                    signatories[0],
                    'Signature over Printed Name of Authorized Official',
                    gap: 12,
                  ),
                ),
                pw.SizedBox(
                  width: 338,
                  child: box(
                    'C   APPROVED FOR PAYMENT:',
                    signatories[2],
                    '(Signature over Printed Name)',
                    office: 'Head of Agency/Authorized Representative',
                    gap: 12,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 8),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.SizedBox(
                  width: 338,
                  child: box(
                    'B   CERTIFIED: Supporting documents complete and proper, '
                        'and cash available in the amount of P __________________',
                    signatories[1],
                    '(Signature over Printed Name)',
                    office: 'Head of Accounting Division/Unit',
                  ),
                ),
                pw.SizedBox(
                  width: 338,
                  child: box(
                    'D   CERTIFIED: Each employee whose name appears on the '
                        'payroll has been paid the amount as indicated opposite '
                        'his/her name',
                    signatories[3],
                    '(Signature over Printed Name)',
                    office: 'Disbursing Officer',
                  ),
                ),
              ],
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 345, top: 10),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('E', style: text8b),
                  pw.Text('ORS/BURS No. : __________________', style: cell7),
                  pw.Text('JEV No. : ________________________', style: cell7),
                  pw.Text('Date : __________________________', style: cell7),
                ],
              ),
            ),
          ],
        ),
      ),
    );

    pw.Widget headerLines() => pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Center(
          child: pw.Text(
            'HOURLY WAGE PAYROLL',
            style: const pw.TextStyle(
              fontSize: 12,
            ).copyWith(fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.SizedBox(height: 15),
        pw.Row(
          children: [
            pw.SizedBox(
              width: 4.53 * PdfKit.inch,
              child: pw.Text(
                'Entity Name : ${v(payroll.entityName)}',
                style: const pw.TextStyle(fontSize: 9),
              ),
            ),
            pw.Expanded(
              child: pw.Text(
                'Payroll No. : ${payroll.payrollNo.trim().isEmpty ? payrollNoBlank : v(payroll.payrollNo)}',
                style: const pw.TextStyle(fontSize: 9),
              ),
            ),
          ],
        ),
        pw.Text(
          'Fund Cluster : ${payroll.fundCluster.trim().isEmpty ? payrollFundClusterBlank : v(payroll.fundCluster)}',
          style: const pw.TextStyle(fontSize: 9),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.only(top: 4, bottom: 6),
          child: pw.Text(
            'We acknowledge receipt of cash shown opposite our name as full '
            'compensation for services rendered for the period covered.',
            style: text8.copyWith(fontStyle: pw.FontStyle.italic),
          ),
        ),
      ],
    );

    final sheets = paginatePayroll(payroll.entries);
    var totals = const PayrollTotals();
    final content = <pw.Widget>[];
    for (var s = 0; s < sheets.length; s++) {
      if (s > 0) content.add(pw.NewPage());
      final rows = <pw.Widget>[
        if (s > 0) summary('TOTAL BROUGHT FORWARD', totals),
      ];
      for (final row in sheets[s]) {
        final entry = row.entry;
        if (entry == null) {
          rows.add(campusRow(row.campus!));
          continue;
        }
        rows.add(studentRow(row.number, entry));
        totals = totals.add(entry);
      }
      final isLast = s == sheets.length - 1;
      rows.add(summary(isLast ? 'TOTAL' : 'TOTAL CARRIED FORWARD', totals));
      content
        ..add(headerLines())
        // One row per grid row, the heading first: when the rows run on to
        // the next page the heading is drawn again there, as Word does.
        ..add(
          pw.Table(
            tableWidth: pw.TableWidth.min,
            columnWidths: {0: pw.FixedColumnWidth(_span(0, _widths.length))},
            children: [
              pw.TableRow(repeat: true, children: [heading]),
              for (final r in rows) pw.TableRow(children: [r]),
            ],
          ),
        )
        ..add(signatureBlock);
    }

    doc.addPage(
      pw.MultiPage(
        pageTheme: await layout.pageTheme(theme),
        maxPages: 200,
        build: (_) => content,
      ),
    );
    return PdfKit.save(doc);
  }
}
