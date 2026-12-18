import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// What every PDF form shares: page sizes, fonts, pictures and saving.
///
/// The forms use the PDF standard fonts (Times and Helvetica), which every
/// PDF reader has, so a form stays small. They cover Western European
/// letters (ñ, é, ü …). A value with any other character (₱, Č, Greek …)
/// makes the form carry the Liberation Sans font as well, loaded only then.
class PdfKit {
  const PdfKit._();

  static const double inch = PdfPageFormat.inch;

  /// Long bond paper, 8.5 × 13 in: the Contract, the DTR, the Endorsement
  /// Letter, the Interview form and the Performance Evaluation.
  static const longBond = PdfPageFormat(8.5 * inch, 13 * inch);

  /// A4: the Application Form and the Endorsement Summary.
  static const a4 = PdfPageFormat.a4;

  /// A4 turned sideways: the payroll.
  static const a4Landscape = PdfPageFormat(
    29.7 * PdfPageFormat.cm,
    21.0 * PdfPageFormat.cm,
  );

  /// Tests set this to false so the made file's text can be searched as is.
  @visibleForTesting
  static bool compress = true;

  static const _fallbackAsset = 'assets/pdf/fonts/LiberationSans-Regular.ttf';
  static Future<pw.Font>? _fallback;

  /// A new, empty form.
  static pw.Document document({required String title, pw.ThemeData? theme}) =>
      pw.Document(
        compress: compress,
        title: title,
        author: 'Marinduque State University',
        creator: 'SAIS (Student Assistant Information System)',
        theme: theme,
      );

  /// The form's fonts: Times when [serif], else Helvetica. [texts] are the
  /// values going into the form; when one has a character the standard fonts
  /// don't have, the fallback font is loaded and added.
  static Future<pw.ThemeData> theme({
    required bool serif,
    required Iterable<String> texts,
  }) async {
    final needsFallback = texts.any(needsFallbackFont);
    final fallback = needsFallback ? await _loadFallback() : null;
    return pw.ThemeData.withFont(
      base: serif ? pw.Font.times() : pw.Font.helvetica(),
      bold: serif ? pw.Font.timesBold() : pw.Font.helveticaBold(),
      italic: serif ? pw.Font.timesItalic() : pw.Font.helveticaOblique(),
      boldItalic: serif
          ? pw.Font.timesBoldItalic()
          : pw.Font.helveticaBoldOblique(),
      fontFallback: [?fallback],
    );
  }

  static Future<pw.Font> _loadFallback() => _fallback ??= () async {
    try {
      final data = await rootBundle.load(_fallbackAsset);
      return pw.Font.ttf(data);
    } catch (_) {
      _fallback = null;
      rethrow;
    }
  }();

  /// Whether [text] (after [clean]) has a character outside Latin-1, which
  /// the standard fonts can't draw.
  static bool needsFallbackFont(String text) =>
      clean(text).runes.any((rune) => rune > 0xFF);

  /// [text] with the typographic marks phones type (’ “ ” – — … and odd
  /// spaces) turned into their plain forms, which the standard fonts have.
  static String clean(String text) {
    if (text.isEmpty) return text;
    final out = StringBuffer();
    for (final rune in text.runes) {
      out.write(switch (rune) {
        0x2018 || 0x2019 || 0x201A || 0x2032 || 0x02BC => "'",
        0x201C || 0x201D || 0x201E || 0x2033 => '"',
        0x2010 || 0x2011 || 0x2012 || 0x2013 || 0x2212 => '-',
        0x2014 || 0x2015 => '-',
        0x2026 => '...',
        0x2022 || 0x2023 || 0x25CF => '·',
        0x00A0 ||
        0x2002 ||
        0x2003 ||
        0x2009 ||
        0x200A ||
        0x202F ||
        0x2007 ||
        0x2008 => ' ',
        0x200B || 0x200C || 0x200D || 0xFEFF => '',
        0x09 => ' ',
        _ => String.fromCharCode(rune),
      });
    }
    return out.toString();
  }

  static final _assets = <String, Future<Uint8List>>{};

  /// A picture from the app's assets (letterheads, footers), read once.
  static Future<pw.ImageProvider> image(String asset) async {
    final future = _assets[asset] ??= rootBundle
        .load(asset)
        .then((data) => data.buffer.asUint8List());
    try {
      return pw.MemoryImage(await future);
    } catch (_) {
      _assets.remove(asset);
      rethrow;
    }
  }

  /// The finished file.
  static Future<Uint8List> save(pw.Document document) => document.save();
}
