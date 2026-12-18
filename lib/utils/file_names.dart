import 'dart:math';

final _random = Random.secure();
const _letters = 'abcdefghijklmnopqrstuvwxyz0123456789';

/// Where an office's location picture is stored. The upload function takes
/// pictures under `announcements/uid/digits/name`, which any signed-in
/// user can open: the Student Assistants need to see it. The name is random,
/// so it says nothing about the file.
String officePicturePath(
  String uid,
  String originalName, {
  DateTime? now,
  Random? random,
}) =>
    'announcements/$uid/${(now ?? DateTime.now()).millisecondsSinceEpoch}/'
    '${randomObjectName(originalName, random: random)}';

/// Where a Student Assistant's corrected copy of returned application
/// requirements is stored: their own `applications/uid/digits/name` folder,
/// the shape both the upload check and the payrollCorrections rule take.
String payrollCorrectionPath(
  String uid,
  String originalName, {
  DateTime? now,
  Random? random,
}) =>
    'applications/$uid/${(now ?? DateTime.now()).millisecondsSinceEpoch}/'
    '${randomObjectName(originalName, random: random)}';

/// The name a file is stored under: random letters and digits, plus the
/// file's own extension ("x7k2q9m4t1b8w3zc.pdf"). The person's own file name
/// ("Juan-Dela-Cruz-contract.pdf") stays on their record for display and is
/// never part of the storage path, where it would show up in links, function
/// logs and the storage dashboard.
String randomObjectName(String originalName, {Random? random}) {
  final source = random ?? _random;
  final dot = originalName.lastIndexOf('.');
  final raw = dot < 0 ? '' : originalName.substring(dot + 1).toLowerCase();
  // Only an ordinary extension survives (letters and digits, short).
  final extension = RegExp(r'^[a-z0-9]{1,5}$').hasMatch(raw) ? '.$raw' : '';
  final name = String.fromCharCodes([
    for (var i = 0; i < 16; i++)
      _letters.codeUnitAt(source.nextInt(_letters.length)),
  ]);
  return '$name$extension';
}

/// [fileName]'s extension in lower case, without the dot ("pdf"), or
/// empty when it has none.
String fileExtensionOf(String fileName) {
  final dot = fileName.lastIndexOf('.');
  final slash = fileName.lastIndexOf('/');
  if (dot < 0 || dot < slash) return '';
  return fileName.substring(dot + 1).toLowerCase();
}
