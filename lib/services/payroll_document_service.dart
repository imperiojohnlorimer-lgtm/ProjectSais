import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../documents/document_format.dart';
import '../documents/fields/payroll_pages.dart';
import '../documents/pdf/payroll_pdf.dart';
import '../models/models.dart';

/// Generates the university's "Hourly Wage Payroll": a PDF drawn by
/// [PayrollPdf], or (the Admin's Word copy) a Word file made by filling in
/// assets/templates/payroll_template.docx, which was built from the sample
/// "Payroll Summary.docx" so the letterhead, column widths, and signatory
/// block stay exactly as designed in Word.
///
/// It prints a [PayrollSheet] — the Admin's edited copy of the payroll — so
/// every header field, row and signatory comes out exactly as reviewed.
///
/// Unlike the fixed-size forms (see [DtrAccomplishmentReportDocumentService]),
/// a payroll has any number of rows, so the template holds one `{{TOKEN}}` row
/// of each kind — a summary row, a campus heading row, and a student row —
/// that are cloned as needed. Students are grouped by campus and split into
/// sheets of [rowsPerSheet] rows. As on the paper form, each sheet closes with
/// TOTAL CARRIED FORWARD and its own signatory block, the next one opens with
/// TOTAL BROUGHT FORWARD, and the last one ends with the grand TOTAL.
class PayrollDocumentService {
  const PayrollDocumentService();

  static const String _templateAssetPath =
      'assets/templates/payroll_template.docx';

  /// Campus heading plus student rows on one sheet.
  static const int rowsPerSheet = payrollRowsPerSheet;

  Future<ApplicationDocument> generatePayroll({
    required PayrollSheet sheet,
    DocumentFormat format = kGeneratedFormat,
  }) async {
    final Uint8List docBytes;
    if (format == DocumentFormat.pdf) {
      docBytes = await PayrollPdf.build(sheet);
    } else {
      final templateBytes = (await rootBundle.load(
        _templateAssetPath,
      )).buffer.asUint8List();
      docBytes = _rewriteDocument(
        templateBytes,
        (xml) => _buildPayroll(xml, sheet, paginatePayroll(sheet.entries)),
      );
    }

    final timestamp = DateTime.now().toUtc().toIso8601String();
    final safePeriod = sheet.periodLabel
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')
        .toLowerCase();
    return ApplicationDocument(
      id: 'doc_${DateTime.now().microsecondsSinceEpoch}',
      applicationId: 'payroll',
      requirementName: 'Hourly Wage Payroll',
      fileName:
          'hourly-wage-payroll-$safePeriod-${timestamp.replaceAll(RegExp(r'[^0-9]'), '')}.${format.extension}',
      uploadedAt: DateTime.now().toIso8601String(),
      description:
          'System-generated Hourly Wage Payroll (${sheet.periodLabel})',
      fileSize: docBytes.lengthInBytes / (1024 * 1024),
      bytes: docBytes,
      storagePath: null,
      downloadUrl: null,
    );
  }

  String _buildPayroll(
    String xml,
    PayrollSheet payroll,
    List<List<PayrollPageRow>> sheets,
  ) {
    final bodyStart = xml.indexOf('<w:body>') + '<w:body>'.length;
    final sectStart = xml.lastIndexOf('<w:sectPr');
    // One sheet runs from the heading to the end of the signatory table; the
    // closing paragraph after it (which Word requires before the section
    // properties) is written once, after the last sheet.
    final sheetEnd = xml.lastIndexOf('</w:tbl>', sectStart) + '</w:tbl>'.length;

    // Header fields and signatories read the same on every sheet, so they're
    // filled in once, before the rows are located.
    final signatories = payroll.signatories;
    final sheetTemplate = _fill(xml.substring(bodyStart, sheetEnd), {
      '{{ENTITY_NAME}}': payroll.entityName,
      '{{PAYROLL_NO}}': payroll.payrollNo.trim().isEmpty
          ? payrollNoBlank
          : payroll.payrollNo,
      '{{FUND_CLUSTER}}': payroll.fundCluster.trim().isEmpty
          ? payrollFundClusterBlank
          : payroll.fundCluster,
      for (final (i, box) in const ['A', 'B', 'C', 'D'].indexed) ...{
        '{{SIG_${box}_NAME}}': signatories[i].name,
        '{{SIG_${box}_TITLE}}': signatories[i].title,
      },
    });

    final summary = _rowAround(sheetTemplate, '{{SUM_LABEL}}');
    final campus = _rowAround(sheetTemplate, '{{CAMPUS}}');
    final student = _rowAround(sheetTemplate, '{{NAME}}');
    if (summary.end != campus.start || campus.end != student.start) {
      throw StateError(
        'payroll_template.docx must keep its summary, campus and student '
        'rows together, in that order.',
      );
    }
    final summaryRow = sheetTemplate.substring(summary.start, summary.end);
    final campusRow = sheetTemplate.substring(campus.start, campus.end);
    final studentRow = sheetTemplate.substring(student.start, student.end);

    final out = StringBuffer(xml.substring(0, bodyStart));
    var totals = const PayrollTotals();
    for (var s = 0; s < sheets.length; s++) {
      final rows = StringBuffer();
      if (s > 0) {
        rows.write(_fillSummary(summaryRow, 'TOTAL BROUGHT FORWARD', totals));
      }
      for (final row in sheets[s]) {
        final entry = row.entry;
        if (entry == null) {
          rows.write(_fill(campusRow, {'{{CAMPUS}}': row.campus!}));
          continue;
        }
        rows.write(
          _fill(studentRow, {
            '{{NO}}': '${row.number}',
            '{{NAME}}': entry.name,
            '{{DESIGNATION}}': entry.designation,
            '{{HOURS}}': payrollHours(entry.hoursWorked),
            '{{RATE}}': payrollMoney(entry.ratePerHour),
            '{{TOTAL}}': payrollMoney(entry.totalAmount),
            // Blank rather than zero where the sample leaves the cell empty.
            '{{UT_HRS}}': entry.undertimeHours == 0
                ? ''
                : '${entry.undertimeHours}',
            '{{UT_MINS}}': '${entry.undertimeMinutes}',
            '{{UT_AMOUNT}}': payrollMoney(entry.undertimeAmount),
            '{{GROSS}}': payrollMoney(entry.grossAmount),
            '{{TAX}}': entry.taxesWithheld == 0
                ? ''
                : payrollMoney(entry.taxesWithheld),
            '{{SSS}}': entry.sss == 0 ? '' : payrollMoney(entry.sss),
            '{{NET}}': payrollMoney(entry.netPay),
            '{{REMARKS}}': entry.remarks,
          }),
        );
        totals = totals.add(entry);
      }
      final isLast = s == sheets.length - 1;
      rows.write(
        _fillSummary(
          summaryRow,
          isLast ? 'TOTAL' : 'TOTAL CARRIED FORWARD',
          totals,
        ),
      );

      final sheet = sheetTemplate.replaceRange(
        summary.start,
        student.end,
        rows.toString(),
      );
      out.write(s == 0 ? sheet : _startOnNewPage(sheet));
    }
    out.write(xml.substring(sheetEnd));
    return out.toString();
  }

  String _fillSummary(String row, String label, PayrollTotals totals) => _fill(row, {
    '{{SUM_LABEL}}': label,
    '{{SUM_TOTAL}}': payrollMoney(totals.total),
    '{{SUM_UT_AMOUNT}}': payrollMoney(totals.undertime),
    '{{SUM_GROSS}}': payrollMoney(totals.gross),
    '{{SUM_TAX}}': payrollMoney(totals.taxes),
    '{{SUM_SSS}}': payrollMoney(totals.sss),
    '{{SUM_NET}}': payrollMoney(totals.net),
  });

  String _fill(String xml, Map<String, String> values) {
    var filled = xml;
    values.forEach((token, value) {
      filled = filled.replaceAll(token, _escapeXml(value));
    });
    return filled;
  }

  /// The bounds of the `<w:tr>` that contains [token].
  ({int start, int end}) _rowAround(String xml, String token) {
    final at = xml.indexOf(token);
    if (at < 0) {
      throw StateError('payroll_template.docx is missing $token');
    }
    final start = [
      xml.lastIndexOf('<w:tr>', at),
      xml.lastIndexOf('<w:tr ', at),
    ].reduce((a, b) => a > b ? a : b);
    final end = xml.indexOf('</w:tr>', at) + '</w:tr>'.length;
    return (start: start, end: end);
  }

  /// Makes a sheet's heading paragraph start a new page. The template's
  /// heading has no paragraph style, so pageBreakBefore can lead its pPr.
  String _startOnNewPage(String sheet) {
    final open = RegExp(r'^<w:p(?:\s[^>]*)?>').firstMatch(sheet);
    if (open == null) return sheet;
    final rest = sheet.substring(open.end);
    return rest.startsWith('<w:pPr>')
        ? '${open[0]}<w:pPr><w:pageBreakBefore/>'
              '${rest.substring('<w:pPr>'.length)}'
        : '${open[0]}<w:pPr><w:pageBreakBefore/></w:pPr>$rest';
  }

  /// Removes Word proofing/bookmark markers and merges consecutive runs
  /// that share identical formatting, so a placeholder like {{TOKEN}} that
  /// Word's spell-checker split across two runs still gets matched by a
  /// plain string replace. Same logic as the other document services.
  String _normalizeRuns(String xml) {
    var normalized = xml
        .replaceAll(RegExp(r'<w:proofErr[^>]*/>'), '')
        .replaceAll(RegExp(r'<w:bookmarkStart[^>]*/>'), '')
        .replaceAll(RegExp(r'<w:bookmarkEnd[^>]*/>'), '');

    final pairPattern = RegExp(
      r'<w:r(?: [^>]*)?><w:rPr>(.*?)</w:rPr><w:t([^>]*)>([^<]*)</w:t></w:r>'
      r'<w:r(?: [^>]*)?><w:rPr>(.*?)</w:rPr><w:t([^>]*)>([^<]*)</w:t></w:r>',
    );

    for (var i = 0; i < 10; i++) {
      var changed = false;
      final merged = normalized.replaceAllMapped(pairPattern, (match) {
        final rpr1 = match.group(1)!;
        final text1 = match.group(3)!;
        final rpr2 = match.group(4)!;
        final text2 = match.group(6)!;
        if (rpr1 != rpr2) return match.group(0)!;
        changed = true;
        return '<w:r><w:rPr>$rpr1</w:rPr>'
            '<w:t xml:space="preserve">$text1$text2</w:t></w:r>';
      });
      normalized = merged;
      if (!changed) break;
    }

    return normalized;
  }

  Uint8List _rewriteDocument(
    Uint8List templateBytes,
    String Function(String documentXml) rewrite,
  ) {
    final archive = ZipDecoder().decodeBytes(templateBytes);
    final outArchive = Archive();

    for (final file in archive) {
      if (!file.isFile) continue;

      if (file.name == 'word/document.xml') {
        final xml = rewrite(
          _normalizeRuns(utf8.decode(file.content as List<int>)),
        );
        final bytes = utf8.encode(xml);
        outArchive.addFile(ArchiveFile(file.name, bytes.length, bytes));
      } else {
        outArchive.addFile(
          ArchiveFile(
            file.name,
            file.content.length,
            file.content as List<int>,
          ),
        );
      }
    }

    final encoded = ZipEncoder().encode(outArchive);
    return Uint8List.fromList(encoded);
  }

  static String _escapeXml(String value) {
    return value
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }
}
