import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;

/// A Student Assistant's own answer to "do you want to continue next term?".
/// The Head reads it on the Rehiring page next to the supervisor's
/// evaluation; a student who said no can't be rehired for that term. One
/// answer per student per term (see [idFor]), so changing it overwrites it.
///
/// It lives apart from the Head's `rehireRecords` because students can't
/// read those.
class RehireAnswer {
  final String id;
  final String studentId;
  final String studentName;
  final String academicYear; // the term asked about
  final String semester;
  final bool wantsToContinue;
  final String note;

  /// When it was saved, by the server's clock; null while the save is still
  /// on its way.
  final DateTime? answeredAt;

  const RehireAnswer({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.academicYear,
    required this.semester,
    required this.wantsToContinue,
    this.note = '',
    this.answeredAt,
  });

  /// The three terms the rules accept, with the form each takes in an id.
  /// Keep in step with `firestore.rules` (`rehireAnswers`).
  static const Map<String, String> semesterSlugs = {
    '1st Semester': '1st-Semester',
    '2nd Semester': '2nd-Semester',
    'Summer': 'Summer',
  };

  static const int maxNoteLength = 300;

  static String idFor(String studentId, String academicYear, String semester) =>
      'answer_${studentId}_${academicYear}_'
      '${semesterSlugs[semester] ?? semester.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')}';

  bool get declined => !wantsToContinue;

  factory RehireAnswer.fromJson(Map<String, dynamic> json) {
    final at = json['answeredAt'];
    return RehireAnswer(
      id: json['id']?.toString() ?? '',
      studentId: json['studentId']?.toString() ?? '',
      studentName: json['studentName']?.toString() ?? '',
      academicYear: json['academicYear']?.toString() ?? '',
      semester: json['semester']?.toString() ?? '',
      wantsToContinue: json['wantsToContinue'] == true,
      note: json['note']?.toString() ?? '',
      // Null while the server's stamp is pending, a Timestamp once saved.
      answeredAt: at is Timestamp
          ? at.toDate()
          : at is DateTime
          ? at
          : DateTime.tryParse(at?.toString() ?? ''),
    );
  }

  /// What a student saves; `answeredAt` is added as the server's time.
  Map<String, dynamic> toNewJson() => {
    'studentId': studentId,
    'studentName': studentName,
    'academicYear': academicYear,
    'semester': semester,
    'wantsToContinue': wantsToContinue,
    'note': note,
  };
}
