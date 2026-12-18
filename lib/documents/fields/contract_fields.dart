/// What goes into a Contract of Appointment, whichever format it is made in.
class ContractFields {
  final String studentName;

  /// "Registrar's Office (College of Information and Computing Sciences)".
  final String officeCollege;
  final String startDate;
  final String endDate;
  final String studentSignedName;
  final String supervisorSignedName;

  /// The signing dates stay blank: written by hand when the contract is
  /// signed.
  static const signingDateBlank = '____________';

  const ContractFields({
    required this.studentName,
    required this.officeCollege,
    required this.startDate,
    required this.endDate,
    required this.studentSignedName,
    required this.supervisorSignedName,
  });

  /// Every value, for the fallback-font check.
  List<String> get texts => [
    studentName,
    officeCollege,
    startDate,
    endDate,
    studentSignedName,
    supervisorSignedName,
  ];

  /// The Word template's placeholders.
  Map<String, String> get wordReplacements => {
    '{{STUDENT_NAME}}': studentName,
    '{{OFFICE_COLLEGE}}': officeCollege,
    '{{START_DATE}}': startDate,
    '{{END_DATE}}': endDate,
    '{{STUDENT_SIGNED_NAME}}': studentSignedName,
    '{{STUDENT_SIGNED_DATE}}': signingDateBlank,
    '{{SUPERVISOR_SIGNED_NAME}}': supervisorSignedName,
    '{{SUPERVISOR_SIGNED_DATE}}': signingDateBlank,
  };
}
