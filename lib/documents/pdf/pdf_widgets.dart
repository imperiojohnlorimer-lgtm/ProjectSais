import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_kit.dart';

/// Small pieces the PDF forms share.
class PdfBits {
  const PdfBits._();

  /// A value made safe for the standard fonts (see [PdfKit.clean]).
  static String v(String? text) => PdfKit.clean(text ?? '');

  /// A drawn check box ([checked] puts an X in it), the size of the text
  /// beside it. Drawn rather than typed: the standard fonts have no ☐ or ☒.
  static pw.Widget checkBox({required bool checked, double size = 9}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 0.5),
        child: pw.CustomPaint(
          size: PdfPoint(size, size),
          painter: (canvas, box) {
            const inset = 0.5;
            canvas
              ..setStrokeColor(PdfColors.black)
              ..setLineWidth(0.7)
              ..drawRect(inset, inset, box.x - 2 * inset, box.y - 2 * inset)
              ..strokePath();
            if (checked) {
              final pad = box.x * 0.22;
              canvas
                ..setLineWidth(0.9)
                ..moveTo(pad, pad)
                ..lineTo(box.x - pad, box.y - pad)
                ..moveTo(pad, box.y - pad)
                ..lineTo(box.x - pad, pad)
                ..strokePath();
            }
          },
        ),
      );

  /// A check box followed by its label, on one line.
  static pw.Widget checkItem(
    bool checked,
    String label, {
    pw.TextStyle? style,
    double size = 9,
  }) => pw.Row(
    mainAxisSize: pw.MainAxisSize.min,
    crossAxisAlignment: pw.CrossAxisAlignment.center,
    children: [
      checkBox(checked: checked, size: size),
      pw.SizedBox(width: 4),
      pw.Text(label, style: style),
    ],
  );

  /// [text] in [style], underlined.
  static pw.TextSpan underlined(String text, [pw.TextStyle? style]) =>
      pw.TextSpan(
        text: text,
        style: (style ?? const pw.TextStyle()).copyWith(
          decoration: pw.TextDecoration.underline,
        ),
      );

  /// A line to sign or write on, [width] points long, with [below] under it.
  static pw.Widget signatureLine({
    required double width,
    String? above,
    String? below,
    pw.TextStyle? aboveStyle,
    pw.TextStyle? belowStyle,
    pw.CrossAxisAlignment align = pw.CrossAxisAlignment.center,
  }) => pw.Column(
    crossAxisAlignment: align,
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      if (above != null) pw.Text(above, style: aboveStyle),
      pw.Container(
        width: width,
        margin: const pw.EdgeInsets.only(top: 1, bottom: 2),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(width: 0.7)),
        ),
      ),
      if (below != null) pw.Text(below, style: belowStyle),
    ],
  );

  /// A thin black border for table cells.
  static const cellBorder = pw.TableBorder(
    left: pw.BorderSide(width: 0.6),
    right: pw.BorderSide(width: 0.6),
    top: pw.BorderSide(width: 0.6),
    bottom: pw.BorderSide(width: 0.6),
    horizontalInside: pw.BorderSide(width: 0.6),
    verticalInside: pw.BorderSide(width: 0.6),
  );
}
