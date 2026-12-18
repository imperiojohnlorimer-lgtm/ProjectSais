import '../../models/models.dart';

/// How a payroll is cut into sheets, shared by the PDF and the Word copy so
/// both number, group and total the rows the same way.
///
/// Students are grouped by campus (alphabetical) and split into sheets of
/// [payrollRowsPerSheet] rows. Each sheet closes with TOTAL CARRIED FORWARD
/// and its own signatory block, the next one opens with TOTAL BROUGHT
/// FORWARD, and the last one ends with the grand TOTAL.
const int payrollRowsPerSheet = 24;

/// The sample's blank lines, kept when the Admin leaves a field empty so
/// Accounting can still write it in by hand.
const payrollNoBlank = '_______________________';
const payrollFundClusterBlank = '_______________________________';

/// One table row on a sheet: either a campus heading or a numbered student.
class PayrollPageRow {
  final String? campus;
  final int number;
  final PayrollSheetEntry? entry;

  const PayrollPageRow.campus(String this.campus) : number = 0, entry = null;
  const PayrollPageRow.student(this.number, PayrollSheetEntry this.entry)
    : campus = null;
}

/// Running column totals, carried from sheet to sheet.
class PayrollTotals {
  final double total;
  final double undertime;
  final double gross;
  final double taxes;
  final double sss;
  final double net;

  const PayrollTotals({
    this.total = 0,
    this.undertime = 0,
    this.gross = 0,
    this.taxes = 0,
    this.sss = 0,
    this.net = 0,
  });

  PayrollTotals add(PayrollSheetEntry entry) => PayrollTotals(
    total: total + entry.totalAmount,
    undertime: undertime + entry.undertimeAmount,
    gross: gross + entry.grossAmount,
    taxes: taxes + entry.taxesWithheld,
    sss: sss + entry.sss,
    net: net + entry.netPay,
  );
}

/// Groups the rows campus by campus (alphabetical) and splits them into
/// sheets. Within a campus the rows keep the order the Admin sees in the
/// editor, so the numbers match; students are numbered straight through the
/// whole payroll, as on the paper form.
List<List<PayrollPageRow>> paginatePayroll(List<PayrollSheetEntry> entries) {
  final byCampus = <String, List<PayrollSheetEntry>>{};
  for (final entry in entries) {
    final campus = entry.campus.trim();
    byCampus
        .putIfAbsent(campus.isEmpty ? 'Unspecified Campus' : campus, () => [])
        .add(entry);
  }

  final sheets = <List<PayrollPageRow>>[[]];
  var number = 0;
  for (final campus in byCampus.keys.toList()..sort()) {
    final roster = byCampus[campus]!;
    for (var i = 0; i < roster.length; i++) {
      final opensCampus = i == 0;
      var sheet = sheets.last;
      // A campus heading never sits alone at the foot of a sheet: it moves
      // over together with its first student.
      if (sheet.length + (opensCampus ? 2 : 1) > payrollRowsPerSheet) {
        sheet = <PayrollPageRow>[];
        sheets.add(sheet);
      }
      // Repeat the heading when a campus continues onto a new sheet, so no
      // sheet starts with students of an unnamed campus.
      if (opensCampus || sheet.isEmpty)
        sheet.add(PayrollPageRow.campus(campus));
      sheet.add(PayrollPageRow.student(++number, roster[i]));
    }
  }
  return sheets;
}

/// 2000 → "2,000.00".
String payrollMoney(double value) {
  final fixed = value.toStringAsFixed(2);
  final dot = fixed.indexOf('.');
  final whole = fixed
      .substring(0, dot)
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '$whole${fixed.substring(dot)}';
}

/// 80 → "80", 81.5 → "81.5", 37.666… → "37.67".
String payrollHours(double value) =>
    value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
