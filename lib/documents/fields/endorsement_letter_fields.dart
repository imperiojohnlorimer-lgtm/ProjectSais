/// What goes into a Student Assistant Endorsement Letter, whichever format
/// it is made in. A value SAIS doesn't have is a line to write on
/// ("____________").
class EndorsementLetterFields {
  final String dateOfEndorsement;
  final String termLabel;
  final String validityStart;
  final String validityEnd;
  final String officeDept;
  final String immediateSupervisor;
  final String studentFullName;
  final String studentId;
  final String courseProgram;
  final String yearLevel;
  final String contactNumber;
  final String emailAddress;
  final String scheduleAvailability;
  final String endorsedByName;
  final String endorsedByPosition;
  final String endorsedByContact;
  final String endorsedByEmail;

  const EndorsementLetterFields({
    required this.dateOfEndorsement,
    required this.termLabel,
    required this.validityStart,
    required this.validityEnd,
    required this.officeDept,
    required this.immediateSupervisor,
    required this.studentFullName,
    required this.studentId,
    required this.courseProgram,
    required this.yearLevel,
    required this.contactNumber,
    required this.emailAddress,
    required this.scheduleAvailability,
    required this.endorsedByName,
    required this.endorsedByPosition,
    required this.endorsedByContact,
    required this.endorsedByEmail,
  });

  Map<String, String> get wordReplacements => {
    '{{DATE_OF_ENDORSEMENT}}': dateOfEndorsement,
    '{{OFFICE_DEPT}}': officeDept,
    '{{IMMEDIATE_SUPERVISOR}}': immediateSupervisor,
    '{{STUDENT_FULL_NAME}}': studentFullName,
    '{{STUDENT_ID}}': studentId,
    '{{COURSE_PROGRAM}}': courseProgram,
    '{{YEAR_LEVEL}}': yearLevel,
    '{{CONTACT_NUMBER}}': contactNumber,
    '{{EMAIL_ADDRESS}}': emailAddress,
    '{{SCHEDULE_AVAILABILITY}}': scheduleAvailability,
    '{{VALIDITY_START}}': validityStart,
    '{{VALIDITY_END}}': validityEnd,
    '{{TERM_LABEL}}': termLabel,
    '{{ENDORSED_BY_NAME}}': endorsedByName,
    '{{ENDORSED_BY_POSITION}}': endorsedByPosition,
    '{{ENDORSED_BY_CONTACT}}': endorsedByContact,
    '{{ENDORSED_BY_EMAIL}}': endorsedByEmail,
  };

  /// Every value, for the fallback-font check.
  Iterable<String> get texts => wordReplacements.values;
}
