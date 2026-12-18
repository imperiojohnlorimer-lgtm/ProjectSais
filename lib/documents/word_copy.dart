import '../models/models.dart';

/// Makes a Word copy of a form, on the spot, from the record it came from.
/// It may throw a [StateError] whose message says why no copy can be made
/// (shown to the person as it is).
typedef WordCopyBuilder = Future<ApplicationDocument> Function();

/// A Word copy the Head or the Admin may ask for, to correct something the
/// form itself needs. Offered only where `AppState.canUseWordCopies` says so
/// (the website, Head and Admin); everyone else gets the PDF only. Shown by
/// `WordCopyMenu` (lib/widgets/word_copy_menu.dart).
class WordCopy {
  /// Makes the copy.
  final WordCopyBuilder build;

  /// Said under the menu item, e.g. "Made now from the current records".
  final String? note;

  const WordCopy(this.build, {this.note});
}
