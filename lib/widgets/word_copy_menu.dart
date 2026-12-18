import 'package:flutter/material.dart';

import '../documents/word_copy.dart';
import '../theme/app_snackbar.dart';
import '../theme/app_theme.dart';
import '../utils/save_file.dart';

export '../documents/word_copy.dart';

/// The small ⋮ menu with "Word copy (for corrections)".
class WordCopyMenu extends StatefulWidget {
  final WordCopy copy;
  final Color? color;
  final double iconSize;

  const WordCopyMenu({
    super.key,
    required this.copy,
    this.color,
    this.iconSize = 19,
  });

  /// The menu item's text.
  static const label = 'Word copy (for corrections)';

  @override
  State<WordCopyMenu> createState() => _WordCopyMenuState();
}

class _WordCopyMenuState extends State<WordCopyMenu> {
  bool _busy = false;

  Future<void> _make() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final doc = await widget.copy.build();
      final bytes = doc.bytes;
      if (bytes == null || bytes.isEmpty) {
        throw StateError('it came out empty.');
      }
      if (!mounted) return;
      final outcome = await saveGeneratedFile(
        context,
        fileName: doc.fileName,
        bytes: bytes,
      );
      if (mounted && outcome == SaveOutcome.downloaded) {
        AppSnackBar.success(context, 'Downloaded ${doc.fileName}');
      }
    } catch (e) {
      if (mounted) {
        final why = e is StateError ? e.message : '$e';
        AppSnackBar.error(context, 'Could not make the Word copy: $why');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_busy) {
      return const Padding(
        padding: EdgeInsets.all(10),
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    final note = widget.copy.note;
    return PopupMenuButton<String>(
      tooltip: 'More',
      icon: Icon(
        Icons.more_vert_rounded,
        size: widget.iconSize,
        color: widget.color ?? AppTheme.slate600,
      ),
      onSelected: (_) => _make(),
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          value: 'word',
          child: ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.description_outlined, size: 20),
            title: const Text(WordCopyMenu.label),
            subtitle: note == null ? null : Text(note),
          ),
        ),
      ],
    );
  }
}
