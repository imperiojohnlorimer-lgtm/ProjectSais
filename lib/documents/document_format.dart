/// Which kind of file SAIS makes when it fills in one of the university's
/// forms.
///
/// Every form is made as a PDF: a finished copy nobody edits outside SAIS
/// (the record is corrected in SAIS and the form made again). The Head and
/// the Admin can still get a Word copy on the website, made on the spot from
/// the same record, for a correction the form itself needs ("Word copy (for
/// corrections)", see `WordCopyMenu`). Nothing stores a Word copy.
enum DocumentFormat {
  pdf,
  word;

  /// The file name extension, without the dot.
  String get extension => this == pdf ? 'pdf' : 'docx';
}

/// The format a form is made in unless a Word copy is asked for. Setting it
/// to [DocumentFormat.word] brings back the old Word files everywhere.
const kGeneratedFormat = DocumentFormat.pdf;
