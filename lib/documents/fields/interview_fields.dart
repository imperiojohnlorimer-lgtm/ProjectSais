import '../../models/models.dart';
import '../../services/appointment_document_service.dart';

/// One rated line of the Interview form: what is rated, the rating (1 to 5,
/// 0 when not rated) and the interviewer's note ("-" when none).
class InterviewRating {
  final String label;
  final String rating;
  final String note;

  const InterviewRating(this.label, this.rating, this.note);
}

/// What goes into the Interview and Assessment Form and its request letter.
class InterviewFields {
  /// The skills as the form lists them, by their key in
  /// [ScreeningRecord.skills].
  static const skills = [
    ('Communication Skills', 'Communication Skills'),
    ('Time Management', 'Time Management'),
    (
      'Technical Proficiency',
      'Technical Proficiency (e.g., MS Office, equipment)',
    ),
    ('Initiative & Problem-Solving', 'Initiative & Problem-Solving'),
    ('Professionalism & Work Ethic', 'Professionalism & Work Ethic'),
    ('Adaptability & Learning Ability', 'Adaptability & Learning Ability'),
    ('Teamwork & Collaboration', 'Teamwork & Collaboration'),
  ];

  /// The overall criteria, by their key in [ScreeningRecord.overall].
  static const criteria = [
    'Suitability for the Role',
    'Enthusiasm & Motivation',
    'Potential for Growth',
    'Overall Impression',
  ];

  /// The four recommendations, top to bottom.
  static const recommendations = [
    'Highly Recommended',
    'Recommended',
    'Recommended with Reservations',
    'Not Recommended',
  ];

  final String academicYear;
  final String fullName;
  final String studentNumber;
  final String academicProgram;
  final String yearLevel;
  final String address;
  final String contact;
  final String targetOffice;
  final List<InterviewRating> skillRatings;
  final List<InterviewRating> overallRatings;

  /// The average of every rating, one decimal ("4.2").
  final String overallScore;
  final String recommendation;
  final String interviewDate;
  final String notedByName;
  final String notedByTitle;
  final String generatedDate;
  final String vpName;
  final String vpSurname;
  final String headSwsName;

  const InterviewFields({
    required this.academicYear,
    required this.fullName,
    required this.studentNumber,
    required this.academicProgram,
    required this.yearLevel,
    required this.address,
    required this.contact,
    required this.targetOffice,
    required this.skillRatings,
    required this.overallRatings,
    required this.overallScore,
    required this.recommendation,
    required this.interviewDate,
    required this.notedByName,
    required this.notedByTitle,
    required this.generatedDate,
    required this.vpName,
    required this.vpSurname,
    required this.headSwsName,
  });

  /// The form for [record], as the Word form fills it.
  factory InterviewFields.of(
    ScreeningRecord record, {
    required String academicYear,
    required EndorsementSignatories signatories,
    required String generatedDate,
  }) {
    String note(String text) => text.trim().isEmpty ? '-' : text;
    final values = [...record.skills.values, ...record.overall.values];
    final score = values.isEmpty
        ? 0.0
        : values.reduce((a, b) => a + b) / values.length;
    return InterviewFields(
      academicYear: academicYear,
      fullName: record.fullName,
      studentNumber: record.studentNumber,
      academicProgram: record.academicProgram,
      yearLevel: record.yearLevel,
      address: record.presentAddress.isNotEmpty
          ? record.presentAddress
          : record.permanentAddress,
      contact: record.contactInformation,
      targetOffice: record.targetOfficeName.isEmpty
          ? '____________'
          : record.targetOfficeName,
      skillRatings: [
        for (final (key, label) in skills)
          InterviewRating(
            label,
            '${record.skills[key] ?? 0}',
            note(record.skillNotes[key] ?? ''),
          ),
      ],
      overallRatings: [
        for (final key in criteria)
          InterviewRating(
            key,
            '${record.overall[key] ?? 0}',
            note(record.overallNotes[key] ?? ''),
          ),
      ],
      overallScore: score.toStringAsFixed(1),
      recommendation: record.recommendation,
      interviewDate: AppointmentDocumentService.formatSavedDate(
        record.interviewerDate,
      ),
      notedByName: record.notedByName,
      notedByTitle: record.notedByTitle,
      generatedDate: generatedDate,
      vpName: signatories.vpName,
      vpSurname: signatories.vpSurname,
      headSwsName: signatories.headSwsName,
    );
  }

  /// Every value, for the fallback-font check.
  List<String> get texts => [
    academicYear,
    fullName,
    studentNumber,
    academicProgram,
    yearLevel,
    address,
    contact,
    targetOffice,
    for (final r in [...skillRatings, ...overallRatings]) r.note,
    interviewDate,
    notedByName,
    notedByTitle,
    generatedDate,
    vpName,
    vpSurname,
    headSwsName,
  ];
}
