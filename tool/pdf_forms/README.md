# Form comparison

Makes every generated form twice, as the PDF SAIS now makes and as the Word
file it used to make (the "Word copy" the Head and Admin can still get),
from made-up sample data in `samples.dart` (long names, many rows, odd
characters), so the two can be compared page by page.

    flutter test tool/pdf_forms/pdf_forms_test.dart

Files go to `tool/pdf_forms/out/` (git-ignored), or to `PDF_FORMS_OUT`.

To compare, print the Word files to PDF through Word (Microsoft Print to
PDF; Word's own PDF export hangs on the development machine, see the
workspace notes) and look at both PDFs' pages as pictures. The PDF
letterheads and footers are pictures cut from that same print of the
templates (`assets/pdf/`), so if a template's letterhead changes, cut them
again at 300 dpi.

Not part of CI (`tool/` isn't tested).
