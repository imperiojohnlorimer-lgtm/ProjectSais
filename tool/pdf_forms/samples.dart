// Made-up sample data for the form comparison tool. Names are invented; never
// put real students' names here (the repository is public).
library;

import 'package:projectsais/documents/document_format.dart';
import 'package:projectsais/models/models.dart';
import 'dart:convert';

import 'package:projectsais/services/application_form_document_service.dart';
import 'package:projectsais/services/appointment_document_service.dart';
import 'package:projectsais/services/dtr_accomplishment_report_document_service.dart';
import 'package:projectsais/services/endorsement_document_service.dart';
import 'package:projectsais/services/payroll_document_service.dart';
import 'package:projectsais/services/performance_evaluation_document_service.dart';
import 'package:projectsais/services/screening_document_service.dart';

class Sample {
  final String name;
  final Future<ApplicationDocument> Function(DocumentFormat format) make;
  const Sample(this.name, this.make);
}

final applicant = User(
  id: 'sample-sa',
  name: 'María Muestra Sampleña-Dela Prueba',
  email: 'maria.delacruz@example.com',
  role: 'Student Assistant',
  department: 'College of Information and Computing Sciences',
  campus: 'Main Campus',
  phone: '0917 123 4567',
  studentId: '23B0626',
  courseProgram: 'Bachelor of Science in Information Technology',
  yearLevel: '3rd Year',
);

final application = Application(
  id: 'app_sample-sa_2026-2027',
  announcementId: 'call1',
  announcementTitle: 'Student Assistant Hiring',
  applicantId: applicant.id,
  applicantName: applicant.name,
  appliedAt: '2026-08-01T08:00:00.000Z',
  status: 'Approved',
);

final samples = <Sample>[
  Sample(
    'contract',
    (format) =>
        const AppointmentDocumentService().generateContractOfAppointment(
          application: application,
          applicant: applicant,
          officeName: "Registrar's Office",
          supervisorName: 'Supervisor R. Sample-Examplewood',
          supervisorRole: 'Supervisor',
          startDate: 'August 15, 2026',
          endDate: 'December 18, 2026',
          format: format,
        ),
  ),
  Sample(
    'endorsement-letter',
    (format) => const AppointmentDocumentService().generateEndorsementLetter(
      application: application,
      applicant: applicant,
      supervisorName: 'Supervisor R. Sample-Examplewood',
      officeName: "Registrar's Office",
      campusName: 'Main Campus',
      termLabel: '1st Semester/ A.Y. 2026-2027',
      validityStart: 'August 15, 2026',
      validityEnd: 'December 18, 2026',
      dateOfEndorsement: DateTime(2026, 8, 12),
      endorsedByName: 'Head A. Placeholder',
      endorsedByContact: '0918 765 4321',
      endorsedByEmail: 'head.sas@example.com',
      format: format,
    ),
  ),
  Sample(
    'evaluation',
    (format) => const PerformanceEvaluationDocumentService()
        .generatePerformanceEvaluation(evaluation: evaluation, format: format),
  ),
  Sample(
    'payroll',
    (format) => const PayrollDocumentService().generatePayroll(
      sheet: payroll,
      format: format,
    ),
  ),
  Sample(
    'endorsement-summary',
    (format) => const EndorsementDocumentService().generateEndorsement(
      data: EndorsementData(
        date: 'December 1, 2026',
        semester: '1st Semester',
        academicYear: '2026-2027',
        effectivePeriod: 'August 15, 2026, to December 18, 2026',
        batchLabel: 'BATCH 1',
        vpName: 'VICE P. EXAMPLE, PhD',
        campusDirectorName: 'DIRECTOR C. SAMPLE, EdD',
        headSwsName: 'WELFARE H. PLACEHOLDER, RGC',
        preparedByName: 'Head A. Placeholder',
        preparedByTitle: 'Head, Student Assistantship',
        entries: [
          for (var i = 0; i < 12; i++)
            EndorsementEntry(
              saNumber: 'SA-2026-${(i + 1).toString().padLeft(3, '0')}',
              name: '${_given[i % _given.length]} ${_surnames[i]}',
              office: i.isEven
                  ? "Registrar's Office"
                  : 'College of Information and Computing Sciences',
              supervisor: 'Supervisor R. Sample-Examplewood',
            ),
        ],
      ),
      format: format,
    ),
  ),
  Sample(
    'application-form',
    (format) => const ApplicationFormDocumentService().generateApplicationForm(
      data: applicationForm,
      applicationId: application.id,
      photoBytes: base64Decode(_greyPng),
      photoExtension: 'png',
      format: format,
    ),
  ),
  Sample(
    'interview',
    (format) => const ScreeningDocumentService().generateScreeningResult(
      record: interview,
      academicYear: '2026-2027',
      signatories: const EndorsementSignatories(
        vpName: 'VICE P. EXAMPLE, PhD',
        headSwsName: 'WELFARE H. PLACEHOLDER, RGC',
      ),
      photoBytes: base64Decode(_greyPng),
      photoExtension: 'png',
      format: format,
    ),
  ),
  Sample(
    'dtr',
    (format) => const DtrAccomplishmentReportDocumentService()
        .generateDtrAccomplishmentReport(data: dtr, format: format),
  ),
];

/// An interview with every line rated and a few long notes.
const interview = ScreeningRecord(
  id: 'screen-sample',
  applicationId: 'app_sample-sa_2026-2027',
  applicantId: 'sample-sa',
  fullName: 'María Muestra Sampleña-Dela Prueba',
  studentNumber: '23B0626',
  academicProgram: 'Bachelor of Science in Information Technology',
  yearLevel: '3rd Year',
  permanentAddress: 'Purok 3, Barangay Tanza, Boac, Marinduque 4900',
  presentAddress: '',
  contactInformation: '0917 111 2222 / maria.delacruz@example.com',
  targetOfficeId: 'office-registrar',
  targetOfficeName: "Registrar's Office",
  skills: {
    'Communication Skills': 5,
    'Time Management': 4,
    'Technical Proficiency': 4,
    'Initiative & Problem-Solving': 3,
    'Professionalism & Work Ethic': 5,
    'Adaptability & Learning Ability': 4,
    'Teamwork & Collaboration': 5,
  },
  skillNotes: {
    'Communication Skills': 'Clear and polite',
    'Technical Proficiency': 'Uses Word, Excel and Google Forms',
  },
  overall: {
    'Suitability for the Role': 4,
    'Enthusiasm & Motivation': 5,
    'Potential for Growth': 4,
    'Overall Impression': 4,
  },
  overallNotes: {'Overall Impression': 'Ready for office work'},
  recommendation: 'Highly Recommended',
  interviewerName: 'Head A. Placeholder',
  interviewerDate: '2026-08-05',
  notedByName: 'Head A. Placeholder',
  notedByTitle: 'Head, Student Assistantship',
  generalNotes: '',
);

/// A one-pixel picture standing in for the applicant's photo (it fills the
/// 2 x 2 box in one colour).
const _greyPng =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

/// Five siblings and four organizations: more rows than the blank form has.
const applicationForm = ApplicationFormData(
  semester: '1st Sem',
  academicYear: '2026-2027',
  surname: 'Sampleña-Dela Prueba',
  firstName: 'María Muestra',
  middleName: 'Ejemplo',
  studentNumber: '23B0626',
  programAndYear: 'Bachelor of Science in Information Technology - 3rd Year',
  existingScholarships: 'CHED Tertiary Education Subsidy (TES)',
  remainingUnits: '15',
  remainingTerms: '3',
  dateOfBirth: 'May 10, 2005',
  age: '21',
  placeOfBirth: 'Boac, Marinduque',
  email: 'maria.delacruz@example.com',
  citizenship: 'Filipino',
  gender: 'Female',
  civilStatus: 'Single',
  religion: 'Roman Catholic',
  residingAt: 'With Guardian',
  guardianName: 'Guardian R. Sample',
  emergencyContactName: 'Guardian R. Sample (aunt)',
  emergencyContactNumber: '0918 222 3333',
  permanentAddress: 'Purok 3, Barangay Tanza, Boac, Marinduque 4900',
  contactNumber: '0917 111 2222',
  gwa: '1.50',
  fatherName: 'Father M. Dela Prueba',
  fatherAge: '50',
  fatherOccupation: 'Farmer',
  fatherNetAnnualIncome: '80,000',
  motherName: 'Mother S. Sampleña',
  motherAge: '48',
  motherOccupation: 'Market vendor',
  motherNetAnnualIncome: '60,000',
  familyHomeAddress: 'Purok 3, Barangay Tanza, Boac, Marinduque',
  familyContactNumbers: '0917 111 2222 / 0919 444 5555',
  siblings: [
    SiblingEntry(
      name: 'Sibling One Dela Prueba',
      age: '18',
      schoolOrOccupation: 'Marinduque State University',
      program: 'BSEd 1st Year',
    ),
    SiblingEntry(
      name: 'Sibling Two Dela Prueba',
      age: '15',
      schoolOrOccupation: 'Marinduque National High School',
      program: 'Grade 10',
    ),
    SiblingEntry(
      name: 'Sibling Three Dela Prueba',
      age: '24',
      schoolOrOccupation: 'Sales clerk, Boac',
      program: 'BSBA (finished)',
    ),
    SiblingEntry(
      name: 'Sibling Four Dela Prueba',
      age: '12',
      schoolOrOccupation: 'Boac South Elementary School',
      program: 'Grade 6',
    ),
    SiblingEntry(
      name: 'Sibling Five Dela Prueba',
      age: '9',
      schoolOrOccupation: 'Boac South Elementary School',
      program: 'Grade 3',
    ),
  ],
  totalSiblings: '5',
  workingSiblings: '1',
  studyingSiblings: '4',
  reasonsForAvailing:
      'To help my parents pay for my studies & my siblings\' school needs.\n'
      'To gain work experience in an office while studying, and to learn '
      'to manage my time between classes and duty.',
  organizations: [
    OrganizationEntry(name: 'CICS Student Council', position: 'Secretary'),
    OrganizationEntry(name: 'Red Cross Youth', position: 'Member'),
    OrganizationEntry(name: 'MarSU Chorale', position: 'Alto'),
    OrganizationEntry(
      name: 'Junior Philippine Computer Society',
      position: 'Public Relations Officer',
    ),
  ],
  dateSubmitted: 'August 1, 2026',
);

/// A September: weekdays worked, weekends blank, a long task note or two.
final dtr = DtrAccomplishmentReportData(
  studentId: applicant.id,
  studentName: applicant.name,
  department:
      "Registrar's Office (College of Information and Computing Sciences)",
  studentSignatureName: applicant.name,
  supervisorName: 'Supervisor R. Sample-Examplewood',
  approverName: 'Head A. Placeholder',
  monthYearLabel: 'September 01–30, 2026',
  days: [
    for (var day = 1; day <= 30; day++)
      DateTime(2026, 9, day).weekday >= DateTime.saturday
          ? DtrDayEntry(day: day)
          : DtrDayEntry(
              day: day,
              amIn: '7:5${day % 10} AM',
              amOut: '12:00 PM',
              pmIn: day.isEven ? '1:00 PM' : null,
              pmOut: day.isEven ? '5:00 PM' : null,
              totalHours: day.isEven ? 8 : 4,
              note: day % 7 == 1
                  ? 'Encoded the enrollment forms of first-year students and filed the signed clearances'
                  : 'Present',
            ),
  ],
  classSchedule: const [
    DtrClassScheduleEntry(
      course: 'IT 311 Systems Analysis',
      units: '3',
      monday: '8:00-9:30 AM',
      wednesday: '8:00-9:30 AM',
    ),
    DtrClassScheduleEntry(
      course: 'IT 312 Networking 2',
      units: '3',
      tuesday: '1:00-2:30 PM',
      thursday: '1:00-2:30 PM',
    ),
    DtrClassScheduleEntry(
      course: 'GE 105 Ethics',
      units: '3',
      friday: '10:00-11:30 AM',
      saturday: '8:00-11:00 AM (Online)',
    ),
  ],
);

const _surnames = [
  'Alpha',
  'Bravo',
  'Charliñez',
  'Delta',
  'Echo',
  'Foxtrot',
  'Golf',
  'Hotel',
  'India',
  'Juliett',
  'Kilo',
  'Lima',
  'Mike',
  'November',
  'Oscar',
  'Papa',
  'Quebec',
  'Romeo',
  'Sierra-Tangoville',
  'Uniform',
];
const _given = [
  'Sample Ana',
  'Sample Ben',
  'Sample Cara',
  'Sample Dan',
  'Sample Eve',
  'Sample Finn',
  'Sample Gia',
  'Sample Hal',
  'Sample Ivy',
  'Sample Jon',
];

/// 30 made-up rows over two campuses: the first sheet fills and the rest
/// carry over.
final payroll = PayrollSheet(
  id: 'payroll-sample',
  periodStart: '2026-08-01',
  periodEnd: '2026-12-31',
  periodLabel: '1st Semester, AY 2026-2027',
  payrollNo: '2026-12-004',
  fundCluster: '',
  entries: [
    for (var i = 0; i < 30; i++)
      PayrollSheetEntry(
        campus: i < 26 ? 'Boac Campus' : 'Gasan Campus',
        name:
            '${_surnames[i % _surnames.length]}, ${_given[i % _given.length]} '
            '${String.fromCharCode(65 + i % 26)}.',
        hoursWorked: 160 - (i % 5) * 7.5,
        undertimeHours: i % 7 == 0 ? 1 : 0,
        undertimeMinutes: i % 3 == 0 ? 30 : 0,
        remarks: 'Aug.-Dec. 2026',
      ),
  ],
);

final evaluation = Evaluation(
  id: 'eval-sample',
  studentId: applicant.id,
  studentName: applicant.name,
  office: "Registrar's Office (College of Information and Computing Sciences)",
  term: 'First Semester',
  periodCovered: 'August 15, 2026 - December 18, 2026',
  dateOfRating: '2026-12-15',
  eligibleForRehire: true,
  ratings: const {
    'schedule': 10,
    'assignedWork': 9,
    'initiative': 8,
    'quality': 7,
    'cooperation': 6,
    'attitude': 4,
    'workLifeBalance': 2,
  },
  overallRating: 8,
  departmentHeadComments:
      'Reliable and quick to learn the filing system.\nShould ask sooner when unsure of a task.',
  supervisorId: 'sup1',
  supervisorName: 'Supervisor R. Sample-Examplewood',
);
