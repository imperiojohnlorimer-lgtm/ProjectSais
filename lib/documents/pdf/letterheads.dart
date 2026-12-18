import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_kit.dart';

/// A picture strip from the university's Word templates (a letterhead or a
/// footer), cut from Word's own print of the template, so it reads exactly
/// as the Word form does. Sizes and places are in inches, as measured on
/// that print.
class PdfStrip {
  final String asset;
  final double left;
  final double width;

  /// From the top of the page (a letterhead) …
  final double? top;

  /// … or from the bottom (a footer).
  final double? bottom;

  const PdfStrip(
    this.asset, {
    required this.left,
    required this.width,
    this.top,
    this.bottom,
  });

  /// The Office of Student Affairs and Services letterhead: the seal, the
  /// university's address block, the ISO and quality award marks, a rule
  /// and "Office of the Vice President for Student Affairs and Services".
  static const studentServices = 'assets/pdf/header_student_services.jpg';

  /// The same letterhead as the A4 Application Form has it (its rule and
  /// office line sit for the narrower page).
  static const studentServicesA4 = 'assets/pdf/header_student_services_a4.jpg';

  /// The maroon letterhead: Bagong Pilipinas, the seal, the university's
  /// name and the gold and maroon band.
  static const maroon = 'assets/pdf/header_maroon.jpg';

  /// The same, drawn for a landscape page (the payroll).
  static const maroonWide = 'assets/pdf/header_maroon_wide.jpg';

  /// The Endorsement Summary's own letterhead (larger seals).
  static const summary = 'assets/pdf/header_summary.jpg';

  /// The Interview form's letterhead (quality award and seal).
  static const interview = 'assets/pdf/header_interview.jpg';

  /// The vision and mission footer in a sans-serif face (the DTR).
  static const visionSans = 'assets/pdf/footer_vision_sans.jpg';

  /// The vision and mission footer in Times (Endorsement Letter, Interview).
  static const visionSerif = 'assets/pdf/footer_vision_serif.jpg';

  /// The Application Form's justified vision and mission footer.
  static const visionSerifWide = 'assets/pdf/footer_vision_serif_wide.jpg';

  /// The address, website, e-mail and telephone footer with the motto.
  static const contact = 'assets/pdf/footer_contact.jpg';
}

/// A form's page: size, margins (inches) and the strips drawn on every page.
class PdfPageLayout {
  final PdfPageFormat format;
  final double marginTop;
  final double marginBottom;
  final double marginLeft;
  final double marginRight;
  final PdfStrip? header;
  final PdfStrip? footer;

  const PdfPageLayout({
    required this.format,
    required this.marginTop,
    required this.marginBottom,
    required this.marginLeft,
    required this.marginRight,
    this.header,
    this.footer,
  });

  /// The width text can take, in points.
  double get contentWidth =>
      format.width - (marginLeft + marginRight) * PdfKit.inch;

  /// The page theme, with the letterhead and footer drawn behind the text.
  Future<pw.PageTheme> pageTheme(pw.ThemeData theme) async {
    final headerImage = header == null
        ? null
        : await PdfKit.image(header!.asset);
    final footerImage = footer == null
        ? null
        : await PdfKit.image(footer!.asset);
    const inch = PdfKit.inch;
    return pw.PageTheme(
      pageFormat: format.copyWith(
        marginTop: marginTop * inch,
        marginBottom: marginBottom * inch,
        marginLeft: marginLeft * inch,
        marginRight: marginRight * inch,
      ),
      theme: theme,
      buildBackground: (context) => pw.FullPage(
        ignoreMargins: true,
        child: pw.Stack(
          children: [
            if (headerImage != null)
              pw.Positioned(
                left: header!.left * inch,
                top: (header!.top ?? 0) * inch,
                child: pw.Image(headerImage, width: header!.width * inch),
              ),
            if (footerImage != null)
              pw.Positioned(
                left: footer!.left * inch,
                bottom: (footer!.bottom ?? 0) * inch,
                child: pw.Image(footerImage, width: footer!.width * inch),
              ),
          ],
        ),
      ),
    );
  }
}
