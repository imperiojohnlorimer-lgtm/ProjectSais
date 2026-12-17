import 'dart:typed_data';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'application_form.dart';
import 'class_schedule.dart';
import 'office_hours.dart';
import 'payroll_requirements.dart';

export 'application_form.dart';
export 'class_schedule.dart';
import 'person_name.dart';
import '../utils/philippine_dates.dart';
export 'dtr_accomplishment_report.dart';
export 'office_hours.dart';
export 'payroll_requirements.dart';
export 'payroll_sheet.dart';
export 'person_name.dart';

String _formatNotificationDate(dynamic value) {
  DateTime? date;
  if (value is Timestamp) {
    date = value.toDate().toLocal();
  } else if (value is DateTime) {
    date = value.toLocal();
  } else if (value is String) {
    date = DateTime.tryParse(value)?.toLocal();
    if (date == null) return value;
  }
  if (date == null) return value?.toString() ?? '';

  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final hour = date.hour == 0
      ? 12
      : (date.hour > 12 ? date.hour - 12 : date.hour);
  final minute = date.minute.toString().padLeft(2, '0');
  final period = date.hour >= 12 ? 'PM' : 'AM';
  return '${months[date.month - 1]} ${date.day}, ${date.year}, $hour:$minute $period';
}

class Office {
  final String id;
  final String name;
  final String code;
  final List<String> headIds;
  final List<String> headNames;
  final List<String> assistantIds;
  final List<String> assistantNames;
  final int capacity;
  final bool isActive;
  final List<String> requiredSkills;

  /// What the office does, and where it is, as the Head wrote them. Shown to
  /// the Student Assistants placed there; blank until the Head fills them in.
  final String about;
  final String location;

  /// A picture of the location (a photo of the entrance, a floor plan), kept
  /// in storage under this path; blank when there is none.
  final String locationImagePath;

  /// The longest [location] and [about] the Head's form accepts.
  static const maxLocationLength = 120;
  static const maxAboutLength = 600;

  /// The largest location picture the Head's form accepts (the upload
  /// function's own limit is 10 MB).
  static const maxPictureBytes = 5 * 1024 * 1024;

  const Office({
    required this.id,
    required this.name,
    required this.code,
    this.headIds = const [],
    this.headNames = const [],
    this.assistantIds = const [],
    this.assistantNames = const [],
    this.capacity = 0,
    this.isActive = true,
    this.requiredSkills = const [],
    this.about = '',
    this.location = '',
    this.locationImagePath = '',
  });

  /// The supervisors' names without the blanks that pad the list when ids and
  /// names fall out of step, and without repeats.
  List<String> get supervisorNames => {
    for (final name in headNames)
      if (name.trim().isNotEmpty) name.trim(),
  }.toList();

  /// Each supervisor with their account id ('' when saved without one), in
  /// the order of [supervisorNames]: the same blanks and repeats are left out.
  List<({String id, String name})> get supervisorEntries {
    final seen = <String>{};
    final entries = <({String id, String name})>[];
    for (var i = 0; i < headNames.length; i++) {
      final name = headNames[i].trim();
      if (name.isEmpty || !seen.add(name)) continue;
      entries.add((id: i < headIds.length ? headIds[i] : '', name: name));
    }
    return entries;
  }

  /// Whether the user [userId] (named [name]) is one of this office's
  /// student assistants. The id lists decide it — two people can share a
  /// name — so a name only counts at a position saved without an id.
  bool hasAssistant(String userId, String name) =>
      _listedAt(assistantIds, assistantNames, userId, name).isNotEmpty;

  /// Whether the user [userId] (named [name]) supervises this office,
  /// matched the same way as [hasAssistant].
  bool hasHead(String userId, String name) =>
      _listedAt(headIds, headNames, userId, name).isNotEmpty;

  /// This office with [userId] (named [name]) taken off its assistants,
  /// matched as in [hasAssistant]. The id and name lists run in parallel,
  /// so the same positions go from both.
  Office withoutAssistant(String userId, String name) {
    final drop = _listedAt(assistantIds, assistantNames, userId, name).toSet();
    return copyWith(
      assistantIds: [
        for (var i = 0; i < assistantIds.length; i++)
          if (!drop.contains(i)) assistantIds[i],
      ],
      assistantNames: [
        for (var i = 0; i < assistantNames.length; i++)
          if (!drop.contains(i)) assistantNames[i],
      ],
    );
  }

  /// This office with [userId] (named [name]) taken off its supervisors,
  /// matched as in [hasHead].
  Office withoutHead(String userId, String name) {
    final drop = _listedAt(headIds, headNames, userId, name).toSet();
    return copyWith(
      headIds: [
        for (var i = 0; i < headIds.length; i++)
          if (!drop.contains(i)) headIds[i],
      ],
      headNames: [
        for (var i = 0; i < headNames.length; i++)
          if (!drop.contains(i)) headNames[i],
      ],
    );
  }

  /// Number of assistant entries (including any name-only entries without an id).
  int get assistantCount => assistantIds.length > assistantNames.length
      ? assistantIds.length
      : assistantNames.length;

  /// Appends an assistant while padding the shorter parallel list so ids and
  /// names stay aligned at the same index.
  Office withAssistant(String userId, String name) {
    final ids = [...assistantIds];
    final names = [...assistantNames];
    while (ids.length < names.length) {
      ids.add('');
    }
    while (names.length < ids.length) {
      names.add('');
    }
    return copyWith(
      assistantIds: [...ids, userId],
      assistantNames: [...names, name],
    );
  }

  /// Appends a supervisor while padding the shorter parallel list so ids and
  /// names stay aligned at the same index.
  Office withHead(String userId, String name) {
    final ids = [...headIds];
    final names = [...headNames];
    while (ids.length < names.length) {
      ids.add('');
    }
    while (names.length < ids.length) {
      names.add('');
    }
    return copyWith(
      headIds: [...ids, userId],
      headNames: [...names, name],
    );
  }

  /// The positions in the parallel [ids]/[names] lists that hold the user.
  static List<int> _listedAt(
    List<String> ids,
    List<String> names,
    String userId,
    String name,
  ) {
    final wanted = name.trim().toLowerCase();
    final length = ids.length > names.length ? ids.length : names.length;
    return [
      for (var i = 0; i < length; i++)
        if (i < ids.length && ids[i].isNotEmpty
            ? ids[i] == userId
            : wanted.isNotEmpty &&
                  i < names.length &&
                  names[i].trim().toLowerCase() == wanted)
          i,
    ];
  }

  Office copyWith({
    String? name,
    String? code,
    List<String>? headIds,
    List<String>? headNames,
    List<String>? assistantIds,
    List<String>? assistantNames,
    int? capacity,
    bool? isActive,
    List<String>? requiredSkills,
    String? about,
    String? location,
    String? locationImagePath,
  }) => Office(
    id: id,
    name: name ?? this.name,
    code: code ?? this.code,
    headIds: headIds ?? this.headIds,
    headNames: headNames ?? this.headNames,
    assistantIds: assistantIds ?? this.assistantIds,
    assistantNames: assistantNames ?? this.assistantNames,
    capacity: capacity ?? this.capacity,
    isActive: isActive ?? this.isActive,
    requiredSkills: requiredSkills ?? this.requiredSkills,
    about: about ?? this.about,
    location: location ?? this.location,
    locationImagePath: locationImagePath ?? this.locationImagePath,
  );

  factory Office.fromJson(Map<String, dynamic> json) => Office(
    id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
    name: json['name']?.toString() ?? '',
    code: json['code']?.toString() ?? '',
    headIds:
        (json['headIds'] as List<dynamic>?)
            ?.map((value) => value.toString())
            .toList() ??
        (json['headId'] == null ? const [] : [json['headId'].toString()]),
    headNames:
        (json['headNames'] as List<dynamic>?)
            ?.map((value) => value.toString())
            .toList() ??
        (json['headName'] == null ? const [] : [json['headName'].toString()]),
    assistantIds:
        (json['assistantIds'] as List<dynamic>?)
            ?.map((value) => value.toString())
            .toList() ??
        (json['assistantId'] == null
            ? const []
            : [json['assistantId'].toString()]),
    assistantNames:
        (json['assistantNames'] as List<dynamic>?)
            ?.map((value) => value.toString())
            .toList() ??
        (json['assistantName'] == null
            ? const []
            : [json['assistantName'].toString()]),
    capacity: (json['capacity'] as num?)?.toInt() ?? 0,
    isActive: json['isActive'] != false,
    requiredSkills:
        (json['requiredSkills'] as List<dynamic>?)
            ?.map((value) => value.toString())
            .toList() ??
        const [],
    about: json['about']?.toString() ?? '',
    location: json['location']?.toString() ?? '',
    locationImagePath: json['locationImagePath']?.toString() ?? '',
  );

  Map<String, dynamic> toJson() => {
    'name': name,
    'code': code,
    'headIds': headIds,
    'headNames': headNames,
    'assistantIds': assistantIds,
    'assistantNames': assistantNames,
    'capacity': capacity,
    'isActive': isActive,
    'requiredSkills': requiredSkills,
    // Always saved: every office write replaces the whole document, so a
    // field left out here would be erased by the next roster change.
    'about': about,
    'location': location,
    'locationImagePath': locationImagePath,
  };

  /// A code to start from for an office called [name]: an acronym already
  /// in it ("CICS Office" → CICS), else the initials of its main words
  /// ("Office of the Registrar" → OR), else its first letters ("Library"
  /// → LIBR).
  static String suggestCode(String name) {
    final words = [
      for (final word in name.trim().split(RegExp(r'\s+')))
        if (word.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').isNotEmpty)
          word.replaceAll(RegExp(r'[^A-Za-z0-9]'), ''),
    ];
    for (final word in words) {
      if (word.length >= 2 && RegExp(r'^[A-Z]+$').hasMatch(word)) return word;
    }
    const minor = {'of', 'the', 'and', 'for', 'in', 'on', 'at', 'to'};
    final initials = [
      for (final word in words)
        if (!minor.contains(word.toLowerCase())) word[0].toUpperCase(),
    ].join();
    if (initials.length >= 2) return initials;
    final letters = words.join().toUpperCase();
    return letters.length > 4 ? letters.substring(0, 4) : letters;
  }
}

/// An office's attendance QR code for one stretch of its hours
/// (`attendanceQr/{officeId}` in Firestore). Only that office's student
/// assistants can clock in with it, and only from 15 minutes before the
/// stretch in [sessionKey] (`yyyyMMdd-HHmm-HHmm`; older codes
/// `yyyyMMdd-AM` / `-PM`, the default hours) until 15 minutes after it.
class OfficeQr {
  final String token;
  final String sessionKey;
  final DateTime generatedAt;

  const OfficeQr({
    required this.token,
    required this.sessionKey,
    required this.generatedAt,
  });

  /// The stretch of hours this code is for, or null when its key can't be
  /// read.
  HoursBlock? get block => parseQrSessionKey(sessionKey)?.block;

  /// The day (`yyyyMMdd`) this code is for.
  String? get day => parseQrSessionKey(sessionKey)?.day;
}

/// What approving a supervisor's request for a student assistant does to
/// the office it names: creates the office when there's none, or else
/// makes room in it for what was asked.
class OfficeRequestPlan {
  /// The office as it is now; null when approving creates it.
  final Office? current;

  /// The office as approving saves it.
  final Office office;

  /// Requested skills the office didn't need yet.
  final List<String> addedSkills;

  /// Whether the supervisor who asked becomes one of its supervisors.
  final bool addsSupervisor;

  /// The other office the supervisor who asked is already listed on, when
  /// approving would put them on this one too: a supervisor heads one
  /// office, so the approval is refused.
  final Office? supervisesElsewhere;

  const OfficeRequestPlan({
    required this.current,
    required this.office,
    required this.addedSkills,
    required this.addsSupervisor,
    this.supervisesElsewhere,
  });

  /// Why approving is refused, or null.
  String? problem(String supervisorName) {
    final other = supervisesElsewhere;
    if (other == null) return null;
    return '$supervisorName already supervises ${other.name}: a supervisor '
        'heads one office. Reject this request, or remove them from '
        '${other.name} first.';
  }

  bool get createsOffice => current == null;

  /// Whether the capacity rises to fit the slots asked for.
  bool get raisesCapacity =>
      current != null && office.capacity > current!.capacity;

  bool get reactivates => current != null && !current!.isActive;

  bool get changesOffice =>
      createsOffice ||
      addedSkills.isNotEmpty ||
      addsSupervisor ||
      raisesCapacity ||
      reactivates;
}

/// How an applicant's skills cover what a supervisor's request needs.
/// Nobody is left out for a low match: it only sorts and filters.
class SkillMatch {
  final Announcement request;

  /// The request's skills the applicant has, as the request names them.
  final List<String> matched;

  const SkillMatch({required this.request, required this.matched});

  /// Matches [skills] (any case, any spacing) against [request]'s skills.
  factory SkillMatch.of(Announcement request, Iterable<String> skills) {
    final have = {for (final s in skills) s.trim().toLowerCase()};
    return SkillMatch(
      request: request,
      matched: [
        for (final needed in request.skills)
          if (have.contains(needed.trim().toLowerCase())) needed,
      ],
    );
  }

  int get count => matched.length;
  int get total => request.skills.length;
  bool get hasMatch => matched.isNotEmpty;

  /// The request's skills the applicant doesn't list.
  List<String> get missing => [
    for (final needed in request.skills)
      if (!matched.contains(needed)) needed,
  ];
}

/// A degree program the university offers (e.g. BSIT), under one
/// department. Students pick theirs when they register; its [code] is what
/// their profile keeps as [User.courseProgram].
class Program {
  final String id;
  final String code;
  final String name;
  final String department;

  const Program({
    required this.id,
    required this.code,
    required this.name,
    required this.department,
  });

  /// `BSIT · Bachelor of Science in Information Technology`.
  String get label => name.isEmpty ? code : '$code · $name';

  Program copyWith({String? code, String? name, String? department}) => Program(
    id: id,
    code: code ?? this.code,
    name: name ?? this.name,
    department: department ?? this.department,
  );

  factory Program.fromJson(Map<String, dynamic> json) => Program(
    id: json['id']?.toString() ?? '',
    code: json['code']?.toString() ?? '',
    name: json['name']?.toString() ?? '',
    department: json['department']?.toString() ?? '',
  );

  Map<String, dynamic> toJson() => {
    'code': code,
    'name': name,
    'department': department,
  };
}

// models/user.dart
class User {
  final String id;

  /// The name as the app shows it. For an account whose name is split into
  /// parts it's [PersonName.display] of them; an older account has only
  /// this until the Admin splits it.
  final String name;

  /// The parts of [name], empty on accounts made before names were split.
  final String firstName;
  final String middleName;
  final String lastName;
  final String suffix;
  final String email;
  final String
  role; // 'Admin', 'Head', 'Supervisor', 'Student Assistant', 'Student'
  final String? department;
  final String? campus;
  final String? phone;
  final String? address;
  final String? avatar;
  final List<String> skills;
  final String status; // 'Active' | 'Archived'
  final String? studentId;
  final String? courseProgram;
  final String? yearLevel;
  // Unique Student Assistant Program ID (e.g. "SA 001"), auto-assigned once
  // the first time a user becomes a Student Assistant — distinct from
  // studentId, which is the university-issued school ID.
  final String? saId;

  /// When this person was accepted as a Student Assistant (an ISO time in
  /// UTC): saved when a Student becomes one, or entered by the Head for
  /// someone accepted before SAIS kept it. Null when not recorded. Only the
  /// Head or the Admin may change it (the rules).
  final String? acceptedAt;

  /// Set when the Admin deletes the account. The profile stays, archived,
  /// because deleting it would not delete the sign-in: the person could
  /// still log in and be let back in as a new Student. Deleted accounts
  /// are hidden everywhere in the app.
  final bool isDeleted;

  /// When this person accepted the Privacy Notice at registration (an ISO
  /// timestamp), and which version of it. Null for accounts made before it
  /// existed or by an Admin. Set once: the rules refuse a change.
  final String? consentAt;
  final String? consentVersion;

  /// For a staff sign-up waiting for the Head: the role it asks for
  /// ('Supervisor' or 'Head'). Such a profile is a powerless Student with
  /// status 'Pending' until a Head approves it, which gives it this role and
  /// clears the field.
  final String? requestedRole;

  /// Whether this person also gets their notifications by email (to the
  /// address they signed up with), for when they aren't signed in. Null on
  /// accounts that never chose: that counts as on. Only the person
  /// themselves may change it (the rules).
  final bool? emailNotifications;

  /// When the Head checked [studentId] against a photo of the school ID
  /// (an ISO time in UTC), and who did: set when an application with that
  /// ID is approved. Null for an ID nobody has checked (typed at
  /// registration before the check existed, or entered by the Admin). Only
  /// the Head or the Admin may set it (the rules).
  final String? studentIdVerifiedAt;
  final String? studentIdVerifiedBy;

  /// Whether [studentId] was checked against the school ID.
  bool get isStudentIdVerified =>
      (studentId ?? '').trim().isNotEmpty && studentIdVerifiedAt != null;

  /// When this profile was made (an ISO time in UTC): at registration, or
  /// when the Admin created the account. Null on accounts made before SAIS
  /// kept it, which is how the first-time tour tells a new account from an
  /// old one.
  final String? createdAt;

  /// When this person finished or skipped the first-time tour (an ISO time
  /// in UTC). Null until they do. Only the person themselves sets it.
  final String? tourDoneAt;

  /// Whether the first-time tour should open by itself: the account is new
  /// and its person hasn't seen the tour yet.
  bool get tourDue => createdAt != null && tourDoneAt == null;

  /// Email notifications are on unless the person turned them off.
  bool get emailsOn => emailNotifications != false;

  /// This profile with the email choice set to [value] (null: never chose).
  /// [copyWith] can't set a field back to null. An Admin's or Head's edit of
  /// someone else's profile uses it to carry the person's latest choice
  /// along, which only they may change.
  User withEmailNotifications(bool? value) =>
      _selfOwned(emailNotifications: value, tourDoneAt: tourDoneAt);

  /// This profile with the choices only the person themselves may change
  /// (email notifications, the tour) taken from [latest], their newest copy.
  /// An Admin's or Head's edit starts from a dialog's older copy and must
  /// not put back what the person changed meanwhile.
  User carrySelfOwned(User latest) => _selfOwned(
    emailNotifications: latest.emailNotifications,
    tourDoneAt: latest.tourDoneAt,
  );

  User _selfOwned({
    required bool? emailNotifications,
    required String? tourDoneAt,
  }) => User(
    id: id,
    name: name,
    firstName: firstName,
    middleName: middleName,
    lastName: lastName,
    suffix: suffix,
    email: email,
    role: role,
    department: department,
    campus: campus,
    phone: phone,
    address: address,
    avatar: avatar,
    skills: skills,
    status: status,
    studentId: studentId,
    courseProgram: courseProgram,
    yearLevel: yearLevel,
    saId: saId,
    acceptedAt: acceptedAt,
    isDeleted: isDeleted,
    consentAt: consentAt,
    consentVersion: consentVersion,
    requestedRole: requestedRole,
    emailNotifications: emailNotifications,
    studentIdVerifiedAt: studentIdVerifiedAt,
    studentIdVerifiedBy: studentIdVerifiedBy,
    createdAt: createdAt,
    tourDoneAt: tourDoneAt,
  );

  User({
    required this.id,
    required this.name,
    this.firstName = '',
    this.middleName = '',
    this.lastName = '',
    this.suffix = '',
    required this.email,
    required this.role,
    this.department,
    this.campus,
    this.phone,
    this.address,
    this.avatar,
    this.skills = const [],
    this.status = 'Active',
    this.studentId,
    this.courseProgram,
    this.yearLevel,
    this.saId,
    this.acceptedAt,
    this.isDeleted = false,
    this.consentAt,
    this.consentVersion,
    this.requestedRole,
    this.emailNotifications,
    this.studentIdVerifiedAt,
    this.studentIdVerifiedBy,
    this.createdAt,
    this.tourDoneAt,
  });

  User copyWith({
    String? id,
    String? name,
    String? phone,
    PersonName? nameParts,
    String? address,
    String? avatar,
    List<String>? skills,
    String? department,
    String? campus,
    String? role,
    String? status,
    String? studentId,
    String? courseProgram,
    String? yearLevel,
    String? saId,
    String? acceptedAt,
    bool? isDeleted,
    bool? emailNotifications,
    String? tourDoneAt,
    // Stamped when the profile is made; kept as it was after that.
    String? createdAt,
    bool clearRequestedRole = false,
    // Empty these (null above means "keep them").
    bool clearPhone = false,
    bool clearStudentId = false,
    bool clearCourseProgram = false,
    String? studentIdVerifiedAt,
    String? studentIdVerifiedBy,
    // A changed Student ID hasn't been checked, whatever the old one was.
    bool clearStudentIdVerification = false,
  }) => User(
    id: id ?? this.id,
    name: name ?? nameParts?.display ?? this.name,
    firstName: nameParts?.first ?? firstName,
    middleName: nameParts?.middle ?? middleName,
    lastName: nameParts?.last ?? lastName,
    suffix: nameParts?.suffix ?? suffix,
    email: email,
    role: role ?? this.role,
    department: department ?? this.department,
    campus: campus ?? this.campus,
    phone: clearPhone ? null : phone ?? this.phone,
    address: address ?? this.address,
    avatar: avatar ?? this.avatar,
    skills: skills ?? this.skills,
    status: status ?? this.status,
    studentId: clearStudentId ? null : studentId ?? this.studentId,
    courseProgram: clearCourseProgram
        ? null
        : courseProgram ?? this.courseProgram,
    yearLevel: yearLevel ?? this.yearLevel,
    saId: saId ?? this.saId,
    acceptedAt: acceptedAt ?? this.acceptedAt,
    isDeleted: isDeleted ?? this.isDeleted,
    consentAt: consentAt,
    consentVersion: consentVersion,
    requestedRole: clearRequestedRole ? null : requestedRole,
    emailNotifications: emailNotifications ?? this.emailNotifications,
    studentIdVerifiedAt: clearStudentIdVerification
        ? null
        : studentIdVerifiedAt ?? this.studentIdVerifiedAt,
    studentIdVerifiedBy: clearStudentIdVerification
        ? null
        : studentIdVerifiedBy ?? this.studentIdVerifiedBy,
    createdAt: createdAt ?? this.createdAt,
    tourDoneAt: tourDoneAt ?? this.tourDoneAt,
  );

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json['_id'] ?? json['id'] ?? '',
    name: json['name'] ?? '',
    firstName: json['firstName'] ?? '',
    middleName: json['middleName'] ?? '',
    lastName: json['lastName'] ?? '',
    suffix: json['suffix'] ?? '',
    email: json['email'] ?? '',
    role: json['role'] ?? 'Student',
    department: json['department'],
    campus: json['campus'],
    phone: json['phone'],
    address: json['address'],
    avatar: json['avatar'],
    skills:
        (json['skills'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
        const [],
    status: json['status'] ?? 'Active',
    studentId: json['studentId'],
    courseProgram: json['courseProgram'],
    yearLevel: json['yearLevel'],
    saId: json['saId'],
    acceptedAt: json['acceptedAt']?.toString(),
    isDeleted: json['deleted'] == true,
    consentAt: json['consentAt']?.toString(),
    consentVersion: json['consentVersion']?.toString(),
    requestedRole: json['requestedRole']?.toString(),
    emailNotifications: json['emailNotifications'] is bool
        ? json['emailNotifications'] as bool
        : null,
    studentIdVerifiedAt: json['studentIdVerifiedAt']?.toString(),
    studentIdVerifiedBy: json['studentIdVerifiedBy']?.toString(),
    createdAt: json['createdAt']?.toString(),
    tourDoneAt: json['tourDoneAt']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    // Left off until the name is split, so an older account's profile
    // saves exactly as it was.
    if (hasNameParts) ...{
      'firstName': firstName,
      'middleName': middleName,
      'lastName': lastName,
      'suffix': suffix,
    },
    'email': email,
    'role': role,
    'department': department,
    'campus': campus,
    'phone': phone,
    'address': address,
    'avatar': avatar,
    'skills': skills,
    'status': status,
    'studentId': studentId,
    'courseProgram': courseProgram,
    'yearLevel': yearLevel,
    'saId': saId,
    // Left off until there is one, so an older profile saves as it was.
    if (acceptedAt != null) 'acceptedAt': acceptedAt,
    if (isDeleted) 'deleted': true,
    if (consentAt != null) 'consentAt': consentAt,
    if (consentVersion != null) 'consentVersion': consentVersion,
    if (requestedRole != null) 'requestedRole': requestedRole,
    // Left off until the person chooses, so an older profile saves exactly
    // as it was (and an Admin's edit of it doesn't add the field).
    if (emailNotifications != null) 'emailNotifications': emailNotifications,
    // Left off until the Head checks the ID, so an older profile saves as
    // it was.
    if (studentIdVerifiedAt != null) 'studentIdVerifiedAt': studentIdVerifiedAt,
    if (studentIdVerifiedBy != null) 'studentIdVerifiedBy': studentIdVerifiedBy,
    // Left off until they exist, so an older profile saves as it was.
    if (createdAt != null) 'createdAt': createdAt,
    if (tourDoneAt != null) 'tourDoneAt': tourDoneAt,
  };

  /// Whether the name has been split into parts. Older accounts have only
  /// [name] until the Admin splits it on the Accounts screen.
  bool get hasNameParts => firstName.isNotEmpty && lastName.isNotEmpty;

  /// The name in parts: the saved ones, or a guess from [name] for an
  /// account that has none yet (see [PersonName.guess]).
  PersonName get nameParts => hasNameParts
      ? PersonName(
          first: firstName,
          middle: middleName,
          last: lastName,
          suffix: suffix,
        )
      : PersonName.guess(name);

  /// Surname first, as on the payroll: "Dela Cruz, Juan S.". An account
  /// whose name isn't split yet gives [name] as saved rather than a guess.
  String get surnameFirstName => hasNameParts ? nameParts.surnameFirst : name;

  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return parts.isNotEmpty ? parts[0][0].toUpperCase() : '?';
  }
}

class Student {
  final String id;
  final String name;
  final String email;
  final String department;
  final String? campus;
  final String status;
  final double totalHours;
  final String? phone;
  final String? address;
  final String? avatar;
  final String? userId;

  Student({
    required this.id,
    required this.name,
    required this.email,
    required this.department,
    this.campus,
    this.status = 'Active',
    this.totalHours = 0,
    this.phone,
    this.address,
    this.avatar,
    this.userId,
  });

  factory Student.fromJson(Map<String, dynamic> json) => Student(
    id: json['_id'] ?? json['id'] ?? '',
    name: json['name'] ?? '',
    email: json['email'] ?? '',
    department: json['department'] ?? '',
    campus: json['campus'],
    status: json['status'] ?? 'Active',
    totalHours: (json['totalHours'] ?? 0).toDouble(),
    phone: json['phone'],
    address: json['address'],
    avatar: json['avatar'],
    userId: json['userId'] is Map ? json['userId']['_id'] : json['userId'],
  );

  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return parts.isNotEmpty ? parts[0][0].toUpperCase() : '?';
  }

  Student copyWith({
    String? name,
    String? email,
    String? department,
    String? campus,
    String? status,
    double? totalHours,
    String? phone,
    String? address,
    String? avatar,
    String? userId,
  }) => Student(
    id: id,
    name: name ?? this.name,
    email: email ?? this.email,
    department: department ?? this.department,
    campus: campus ?? this.campus,
    status: status ?? this.status,
    totalHours: totalHours ?? this.totalHours,
    phone: phone ?? this.phone,
    address: address ?? this.address,
    avatar: avatar ?? this.avatar,
    userId: userId ?? this.userId,
  );
}

class AttendanceRecord {
  final String id;
  final String studentName;
  final String? studentId;
  final String date;
  final String timeIn;
  final String? timeOut;
  final double? totalHours;
  final String? academicYear;
  final bool isArchived;
  // The academic year this record was archived along with, when archiving
  // the year retired it — as opposed to staff archiving it by hand.
  final String? archivedAcademicYear;
  // True once the student's session window (morning or afternoon) has
  // closed while they were still clocked in — they missed their time-out,
  // so the record no longer counts toward verified hours.
  final bool isInvalid;
  // The last change a person made by hand (a time-out recorded for the
  // student, archiving, restoring): who, when (ISO, UTC) and what.
  final String? editedBy;
  final String? editedAt;
  final String? editNote;
  // The office whose attendance code was scanned at the clock-in (or, for a
  // record staff entered by hand, the student's office then). Null on
  // records from before offices had their own codes.
  final String? officeId;
  // The stretch of hours this clock-in was for (minutes past midnight,
  // Philippine time), as clock-attendance found them then: the first or
  // second of the day ([blockNo]), from the student's own hours, the
  // office's or the default ([hoursSource]). Null on records from before
  // offices set their hours; see [block].
  final int? blockStart;
  final int? blockEnd;
  final int? blockNo;
  final String? hoursSource;
  // When [blockEnd] falls (the rules keep a missed time-out flag off the
  // record until 15 minutes after it).
  final DateTime? blockEndsAt;
  // Minutes late at the clock-in (only the first of that stretch that day;
  // a class going on at the start moves it). Null or 0: on time.
  final int? lateMinutes;
  // The clock-out reminder job's slot (`yyyyMMdd-HHmm`).
  final String? remindSlot;
  // The hours from time-in to time-out when the stretch's start or end
  // trimmed them (pay runs only inside it).
  final double? hoursBeforeBlockClip;

  AttendanceRecord({
    required this.id,
    required this.studentName,
    this.studentId,
    required this.date,
    required this.timeIn,
    this.timeOut,
    this.totalHours,
    this.academicYear,
    this.isArchived = false,
    this.archivedAcademicYear,
    this.isInvalid = false,
    this.editedBy,
    this.editedAt,
    this.editNote,
    this.officeId,
    this.blockStart,
    this.blockEnd,
    this.blockNo,
    this.hoursSource,
    this.blockEndsAt,
    this.lateMinutes,
    this.remindSlot,
    this.hoursBeforeBlockClip,
  });

  /// The stretch of hours this record is for: the one saved on it, else
  /// (a record from before offices set their hours) the default morning
  /// for a time-in up to 12:00 PM, the afternoon after. Null when the
  /// time-in can't be read.
  HoursBlock? get block {
    final start = blockStart;
    final end = blockEnd;
    if (start != null && end != null && start < end) {
      return HoursBlock(start, end);
    }
    final minutes = parseClockMinutes(timeIn);
    return minutes == null ? null : legacyBlockFor(minutes);
  }

  /// Whether the clock-in came after the stretch had started.
  bool get isLate => (lateMinutes ?? 0) > 0;

  /// "12 minutes late", or null.
  String? get lateLabel {
    final late = lateMinutes ?? 0;
    if (late <= 0) return null;
    return '$late minute${late == 1 ? '' : 's'} late';
  }

  /// "Time-out recorded at 4:30 PM by Maria on Oct 26", or null for a record
  /// nobody has changed by hand.
  String? get editSummary {
    final note = editNote;
    if (note == null || note.isEmpty) return null;
    final by = (editedBy ?? '').isEmpty ? '' : ' by $editedBy';
    final at = DateTime.tryParse(
      editedAt ?? '',
    )?.toUtc().add(const Duration(hours: 8));
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final on = at == null ? '' : ' on ${months[at.month - 1]} ${at.day}';
    return '$note$by$on';
  }

  bool get isActive => timeOut == null || timeOut!.isEmpty;

  /// Whether this record's hours are credited to the DTR and every hours
  /// total: timed out, and neither archived nor flagged as a missed
  /// time-out. The clock-attendance server counts the same way. Payroll
  /// goes by [countsTowardPay].
  bool get countsTowardHours => !isActive && !isArchived && !isInvalid;

  /// Whether this record is paid for. Like [countsTowardHours], except a
  /// record archived along with its academic year still counts: archiving
  /// the year takes it out of the current totals, not out of the pay owed
  /// for it. One staff archived by hand stays unpaid.
  bool get countsTowardPay =>
      !isActive && !isInvalid && (!isArchived || archivedAcademicYear != null);

  AttendanceRecord copyWith({
    String? timeOut,
    double? totalHours,
    bool? isArchived,
    bool? isInvalid,
    // True when staff archive or restore a record by hand: it is then no
    // longer one archived along with its academic year.
    bool clearArchivedYear = false,
    String? editedBy,
    String? editedAt,
    String? editNote,
  }) => AttendanceRecord(
    id: id,
    studentName: studentName,
    studentId: studentId,
    date: date,
    timeIn: timeIn,
    timeOut: timeOut ?? this.timeOut,
    totalHours: totalHours ?? this.totalHours,
    academicYear: academicYear,
    isArchived: isArchived ?? this.isArchived,
    archivedAcademicYear: clearArchivedYear ? null : archivedAcademicYear,
    isInvalid: isInvalid ?? this.isInvalid,
    editedBy: editedBy ?? this.editedBy,
    editedAt: editedAt ?? this.editedAt,
    editNote: editNote ?? this.editNote,
    officeId: officeId,
    blockStart: blockStart,
    blockEnd: blockEnd,
    blockNo: blockNo,
    hoursSource: hoursSource,
    blockEndsAt: blockEndsAt,
    lateMinutes: lateMinutes,
    remindSlot: remindSlot,
    hoursBeforeBlockClip: hoursBeforeBlockClip,
  );

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) =>
      AttendanceRecord(
        id: json['_id'] ?? json['id'] ?? '',
        studentName: json['studentName'] ?? '',
        studentId: json['studentId'] is Map
            ? json['studentId']['_id']
            : json['studentId'],
        date: json['date'] ?? '',
        timeIn: json['timeIn'] ?? '',
        timeOut: json['timeOut'],
        totalHours: (json['totalHours'] ?? 0).toDouble(),
        academicYear: json['academicYear']?.toString(),
        isArchived: json['isArchived'] == true,
        archivedAcademicYear: json['archivedAcademicYear']?.toString(),
        isInvalid: json['isInvalid'] == true,
        editedBy: json['editedBy']?.toString(),
        editedAt: json['editedAt']?.toString(),
        editNote: json['editNote']?.toString(),
        officeId: json['officeId']?.toString(),
        blockStart: _intOrNull(json['blockStart']),
        blockEnd: _intOrNull(json['blockEnd']),
        blockNo: _intOrNull(json['blockNo']),
        hoursSource: json['hoursSource']?.toString(),
        blockEndsAt: switch (json['blockEndsAt']) {
          final Timestamp t => t.toDate(),
          final DateTime d => d,
          final String s => DateTime.tryParse(s),
          _ => null,
        },
        lateMinutes: _intOrNull(json['lateMinutes']),
        remindSlot: json['remindSlot']?.toString(),
        hoursBeforeBlockClip: json['hoursBeforeBlockClip'] is num
            ? (json['hoursBeforeBlockClip'] as num).toDouble()
            : null,
      );

  static int? _intOrNull(Object? value) =>
      value is num ? value.toInt() : int.tryParse(value?.toString() ?? '');
}

/// One subject/row of a student assistant's weekly class schedule, used to
/// auto-fill the "Class Schedule" grid of the DTR/Accomplishment Report —
/// mirrors the official form's Course/Subject, Units, and per-weekday
/// time-slot columns.
class ClassScheduleEntry {
  final String id;
  final String studentId;
  final String studentName;
  final String course;
  final String units;
  final String monday;
  final String tuesday;
  final String wednesday;
  final String thursday;
  final String friday;
  final String saturday;
  final String? academicYear;

  /// When this row was filled in from a recurring "Add Schedule"/"Add
  /// Subject" rule (rather than typed in by hand), this holds that rule's
  /// label — e.g. "Math 101". Used purely to tell, on the next sync, that
  /// a subject the student has since deleted from their calendar should
  /// have its row removed automatically instead of lingering forever.
  /// Null for a row the supervisor typed in manually, or once they've
  /// edited a synced row's Course/Subject text themselves.
  final String? sourceRuleLabel;

  const ClassScheduleEntry({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.course,
    this.units = '',
    this.monday = '',
    this.tuesday = '',
    this.wednesday = '',
    this.thursday = '',
    this.friday = '',
    this.saturday = '',
    this.academicYear,
    this.sourceRuleLabel,
  });

  factory ClassScheduleEntry.fromJson(Map<String, dynamic> json) =>
      ClassScheduleEntry(
        id: json['_id'] ?? json['id'] ?? '',
        studentId: json['studentId'] is Map
            ? json['studentId']['_id']
            : (json['studentId'] ?? ''),
        studentName: json['studentName'] ?? '',
        course: json['course'] ?? '',
        units: json['units']?.toString() ?? '',
        monday: json['monday'] ?? '',
        tuesday: json['tuesday'] ?? '',
        wednesday: json['wednesday'] ?? '',
        thursday: json['thursday'] ?? '',
        friday: json['friday'] ?? '',
        saturday: json['saturday'] ?? '',
        academicYear: json['academicYear']?.toString(),
        sourceRuleLabel: json['sourceRuleLabel']?.toString(),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'studentId': studentId,
    'studentName': studentName,
    'course': course,
    'units': units,
    'monday': monday,
    'tuesday': tuesday,
    'wednesday': wednesday,
    'thursday': thursday,
    'friday': friday,
    'saturday': saturday,
    'academicYear': academicYear,
    'sourceRuleLabel': sourceRuleLabel,
  }..removeWhere((_, value) => value == null);
}

class Task {
  final String id;
  final String title;
  final String description;
  final String status; // 'Not Started', 'In Progress', 'Completed'
  final String priority; // 'High', 'Medium', 'Low'
  final String dueDate;
  final String? assignedTo;
  final String? assignedToName;
  final String? assignedBy;
  final String? category;
  final List<String> checklistItems;
  final bool isArchived;
  final String? academicYear;

  /// The calendar date this task's status last became 'Completed', in the
  /// same "MMM d, yyyy" format as [AttendanceRecord.date] (e.g. "Sep 3,
  /// 2026") — set automatically by [AppState.updateTaskStatus]. Drives the
  /// DTR/Accomplishment Report's automatic "task completed → attendance"
  /// entry: once the supervisor approves the task, it becomes that day's
  /// accomplishment instead of requiring the supervisor to type it in.
  final String? completedAt;

  /// The supervisor's check of the finished work: 'Pending', 'Approved' or
  /// 'Rejected'. Marking a task Completed sends it for approval. Approving
  /// it puts it on the student's DTR and lets it go into a report;
  /// rejecting it sends it back to In Progress with [reviewNote]. Null
  /// until the task is first completed. A task completed before approvals
  /// existed has none and counts as waiting ([awaitingApproval]).
  final String? reviewStatus;

  /// When ("Sep 3, 2026") and by whom (account id) the task was last
  /// approved or rejected, and the reason given for a rejection.
  final String? reviewedAt;
  final String? reviewedBy;
  final String? reviewNote;

  /// Set on a task that logs a day of an ongoing duty (see [TaskDuty]): the
  /// duty, the attendance record that day's clock-in is, and the day it's
  /// for ("Oct 14, 2026"). The day never changes, even when a rejected log
  /// is completed again later.
  final String? dutyId;
  final String? attendanceId;
  final String? workDate;

  Task({
    required this.id,
    required this.title,
    required this.description,
    required this.status,
    required this.priority,
    required this.dueDate,
    this.assignedTo,
    this.assignedToName,
    this.assignedBy,
    this.category,
    this.checklistItems = const [],
    this.isArchived = false,
    this.academicYear,
    this.completedAt,
    this.reviewStatus,
    this.reviewedAt,
    this.reviewedBy,
    this.reviewNote,
    this.dutyId,
    this.attendanceId,
    this.workDate,
  });

  /// Whether this logs a day of an ongoing duty.
  bool get isDutyLog => (dutyId ?? '').isNotEmpty;

  factory Task.fromJson(Map<String, dynamic> json) => Task(
    id: json['_id'] ?? json['id'] ?? '',
    title: json['title'] ?? '',
    description: json['description'] ?? '',
    status: json['status'] ?? 'Not Started',
    priority: json['priority'] ?? 'Medium',
    dueDate: json['dueDate'] ?? '',
    assignedTo: json['assignedTo'] is Map
        ? json['assignedTo']['_id']
        : json['assignedTo'],
    assignedToName:
        json['assignedToName'] ??
        (json['assignedTo'] is Map ? json['assignedTo']['name'] : null),
    assignedBy: json['assignedBy'] is Map
        ? json['assignedBy']['_id']
        : json['assignedBy'],
    category: json['category'],
    checklistItems:
        (json['checklistItems'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [],
    isArchived: json['isArchived'] == true,
    academicYear: json['academicYear']?.toString(),
    completedAt: json['completedAt']?.toString(),
    reviewStatus: json['reviewStatus']?.toString(),
    reviewedAt: json['reviewedAt']?.toString(),
    reviewedBy: json['reviewedBy']?.toString(),
    reviewNote: json['reviewNote']?.toString(),
    dutyId: json['dutyId']?.toString(),
    attendanceId: json['attendanceId']?.toString(),
    workDate: json['workDate']?.toString(),
  );

  /// [resetReview] replaces the four review fields with exactly the ones
  /// passed, clearing the rest.
  Task copyWith({
    String? title,
    String? description,
    String? status,
    String? priority,
    String? dueDate,
    String? assignedTo,
    String? assignedToName,
    String? assignedBy,
    String? category,
    List<String>? checklistItems,
    bool? isArchived,
    String? academicYear,
    String? completedAt,
    bool clearCompletedAt = false,
    String? reviewStatus,
    String? reviewedAt,
    String? reviewedBy,
    String? reviewNote,
    bool resetReview = false,
  }) => Task(
    id: id,
    title: title ?? this.title,
    description: description ?? this.description,
    status: status ?? this.status,
    priority: priority ?? this.priority,
    dueDate: dueDate ?? this.dueDate,
    assignedTo: assignedTo ?? this.assignedTo,
    assignedToName: assignedToName ?? this.assignedToName,
    assignedBy: assignedBy ?? this.assignedBy,
    category: category ?? this.category,
    checklistItems: checklistItems ?? this.checklistItems,
    isArchived: isArchived ?? this.isArchived,
    academicYear: academicYear ?? this.academicYear,
    completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
    reviewStatus: resetReview
        ? reviewStatus
        : (reviewStatus ?? this.reviewStatus),
    reviewedAt: resetReview ? reviewedAt : (reviewedAt ?? this.reviewedAt),
    reviewedBy: resetReview ? reviewedBy : (reviewedBy ?? this.reviewedBy),
    reviewNote: resetReview ? reviewNote : (reviewNote ?? this.reviewNote),
    dutyId: dutyId,
    attendanceId: attendanceId,
    workDate: workDate,
  );

  /// Completed and approved by the supervisor: on the DTR, and free to go
  /// into a report.
  bool get isApproved => status == 'Completed' && reviewStatus == 'Approved';

  /// Completed, waiting for the supervisor to approve or reject it.
  bool get awaitingApproval =>
      status == 'Completed' && reviewStatus != 'Approved';

  /// Sent back by the supervisor and not yet completed again.
  bool get wasRejected => status != 'Completed' && reviewStatus == 'Rejected';

  String get displayStatus {
    switch (status) {
      case 'Not Started':
        return 'Pending';
      case 'In Progress':
        return 'In Progress';
      case 'Completed':
        return 'Completed';
      default:
        return status;
    }
  }
}

class ReportAttachment {
  final String id;
  final String fileName;
  final String storagePath;
  final String? downloadUrl;
  final int? fileSize;

  ReportAttachment({
    required this.id,
    required this.fileName,
    required this.storagePath,
    this.downloadUrl,
    this.fileSize,
  });

  factory ReportAttachment.fromJson(Map<String, dynamic> json) =>
      ReportAttachment(
        id: json['_id'] ?? json['id'] ?? '',
        fileName: json['fileName'] ?? 'document',
        storagePath: json['storagePath'] ?? '',
        downloadUrl: json['downloadUrl'],
        fileSize: json['fileSize'] is int ? json['fileSize'] as int : null,
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'fileName': fileName,
    'storagePath': storagePath,
    'downloadUrl': downloadUrl,
    'fileSize': fileSize,
  }..removeWhere((_, value) => value == null);
}

class Report {
  final String id;
  final String? applicantId;
  final String title;
  final String content;
  final String studentName;
  final String status; // 'Pending', 'Approved', 'Waitlisted', 'Rejected'
  final String? submittedAt;
  final String? feedback;
  final List<ReportAttachment> attachments;
  final String? academicYear;
  final bool sentToHead;
  final String? sentToHeadAt;
  final List<ReportAttachment> headAttachments;

  /// The approved tasks the student put in this report. They aren't
  /// offered for another report unless this one is rejected. Empty on
  /// reports sent before reports recorded their tasks.
  final List<String> taskIds;

  /// Who approved or rejected it, and when (ISO, UTC).
  final String? reviewedBy;
  final String? reviewedAt;

  Report({
    required this.id,
    this.applicantId,
    required this.title,
    required this.content,
    required this.studentName,
    required this.status,
    this.submittedAt,
    this.feedback,
    this.attachments = const [],
    this.academicYear,
    this.sentToHead = false,
    this.sentToHeadAt,
    this.headAttachments = const [],
    this.taskIds = const [],
    this.reviewedBy,
    this.reviewedAt,
  });

  /// "Reviewed by Maria on Oct 26", or null before anyone reviewed it.
  String? get reviewSummary {
    final by = reviewedBy;
    if (by == null || by.isEmpty) return null;
    final at = DateTime.tryParse(
      reviewedAt ?? '',
    )?.toUtc().add(const Duration(hours: 8));
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final on = at == null ? '' : ' on ${months[at.month - 1]} ${at.day}';
    return 'Reviewed by $by$on';
  }

  factory Report.fromJson(Map<String, dynamic> json) => Report(
    id: json['_id'] ?? json['id'] ?? '',
    applicantId: json['applicantId']?.toString(),
    title: json['title'] ?? '',
    content: json['content'] ?? '',
    studentName: json['studentName'] ?? '',
    status: json['status'] ?? 'Pending',
    submittedAt: json['submittedAt'],
    feedback: json['feedback'],
    academicYear: json['academicYear']?.toString(),
    sentToHead: json['sentToHead'] == true,
    sentToHeadAt: json['sentToHeadAt'],
    attachments:
        (json['attachments'] as List<dynamic>?)
            ?.map(
              (item) => ReportAttachment.fromJson(item as Map<String, dynamic>),
            )
            .toList() ??
        const [],
    headAttachments:
        (json['headAttachments'] as List<dynamic>?)
            ?.map(
              (item) => ReportAttachment.fromJson(item as Map<String, dynamic>),
            )
            .toList() ??
        const [],
    taskIds:
        (json['taskIds'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        const [],
    reviewedBy: json['reviewedBy']?.toString(),
    reviewedAt: json['reviewedAt']?.toString(),
  );
}

/// A requirement string can optionally restrict the file type a student is
/// allowed to upload for it, encoded as "<label>::<typeCode>" (e.g.
/// "Resume::word"). Older requirements with no "::" suffix accept any file
/// type, same as before this restriction existed.
class RequirementSpec {
  final String label;
  final String? fileType; // 'word' | 'pdf' | 'image' | null (any file)

  const RequirementSpec(this.label, this.fileType);

  static const Map<String, String> typeLabels = {
    'word': 'Word document',
    'pdf': 'PDF',
    'image': 'Image',
  };

  static const Map<String, List<String>> typeExtensions = {
    'word': ['doc', 'docx'],
    'pdf': ['pdf'],
    'image': ['jpg', 'jpeg', 'png'],
  };

  factory RequirementSpec.parse(String raw) {
    final sepIndex = raw.lastIndexOf('::');
    if (sepIndex != -1) {
      final type = raw.substring(sepIndex + 2);
      if (typeLabels.containsKey(type)) {
        return RequirementSpec(raw.substring(0, sepIndex), type);
      }
    }
    return RequirementSpec(raw, null);
  }

  String get encoded => fileType == null ? label : '$label::$fileType';

  String? get fileTypeLabel => fileType == null ? null : typeLabels[fileType];

  List<String> get allowedExtensions =>
      fileType == null ? const [] : (typeExtensions[fileType] ?? const []);
}

class Announcement {
  final String id;
  final String title;
  final String body;
  final String postedBy; // name of whoever created it (admin or supervisor)
  final String postedByRole; // 'Admin' | 'Supervisor'
  final String postedAt;
  final String? deadline;
  final String? slots;
  final List<String> requirements;

  /// Skills the student assistant needs, from the Head's skills list. A
  /// supervisor's request names them; approving it adds them to the
  /// office's required skills.
  final List<String> skills;
  final bool isOpen; // true = accepting applications
  final bool acceptsApplications;
  final String? postedById;

  /// The office this request/announcement is for (set when a Supervisor
  /// requests a student assistant for one of their offices).
  final String? officeId;
  final String? officeName;

  /// Approval workflow:
  /// - Admin-created announcements are 'Approved' immediately.
  /// - Supervisor-created announcements start as 'Pending' and are only
  ///   visible to students once an Admin approves them.
  final String approvalStatus; // 'Pending' | 'Approved' | 'Rejected'
  final String? rejectionReason;
  final String? academicYear;

  /// Optional downloadable file attached to the announcement (e.g. a memo
  /// or form uploaded by a Head), stored in Supabase storage.
  final String? attachmentName;
  final String? attachmentUrl;
  final String? attachmentPath;
  final double? attachmentSize;

  Announcement({
    required this.id,
    required this.title,
    required this.body,
    required this.postedBy,
    this.postedByRole = 'Admin',
    required this.postedAt,
    this.deadline,
    this.slots,
    this.requirements = const [],
    this.skills = const [],
    this.isOpen = true,
    this.acceptsApplications = true,
    this.postedById,
    this.officeId,
    this.officeName,
    this.approvalStatus = 'Approved',
    this.rejectionReason,
    this.academicYear,
    this.attachmentName,
    this.attachmentUrl,
    this.attachmentPath,
    this.attachmentSize,
  });

  bool get hasAttachment => attachmentUrl != null && attachmentUrl!.isNotEmpty;

  /// When it was posted, as "Nov 13, 2026" (the saved text itself when it
  /// can't be read as a time).
  String get postedOn => philippineDayText(postedAt) ?? postedAt;

  bool get isPending => approvalStatus == 'Pending';
  bool get isApproved => approvalStatus == 'Approved';
  bool get isRejected => approvalStatus == 'Rejected';

  /// A Supervisor's request for a student assistant for their office. It
  /// only goes as far as the Head approving it: students are never sent it
  /// and nobody applies to it (the Apply page just lists its office and the
  /// skills it needs). Applicants are matched to it by their skills.
  bool get isSupervisorRequest => postedByRole == 'Supervisor';

  /// A call the Head posted for Student Assistant applicants. Students
  /// apply to be a Student Assistant through the newest open one, which
  /// supplies the requirements and the deadline; it names no office.
  bool get isHiringCall => !isSupervisorRequest && acceptsApplications;

  /// Whether students see this announcement: an open one from the Head.
  bool get isVisibleToStudents => isApproved && isOpen && !isSupervisorRequest;

  /// The last day applications are taken, read from [deadline] — the date
  /// pickers save "Jun 5, 2026", and older forms took "June 5, 2026" typed
  /// in. Null when there's no deadline or it can't be read.
  DateTime? get deadlineDate {
    final match = RegExp(
      r'^([A-Za-z]+)\.?\s+(\d{1,2}),?\s+(\d{4})$',
    ).firstMatch(deadline?.trim() ?? '');
    if (match == null) return null;
    final name = match.group(1)!.toLowerCase();
    const months = [
      'jan',
      'feb',
      'mar',
      'apr',
      'may',
      'jun',
      'jul',
      'aug',
      'sep',
      'oct',
      'nov',
      'dec',
    ];
    final month = months.indexWhere(
      (m) => name.length >= 3 && m == name.substring(0, 3),
    );
    if (month < 0) return null;
    return DateTime(
      int.parse(match.group(3)!),
      month + 1,
      int.parse(match.group(2)!),
    );
  }

  /// Whether the deadline has passed. Applications are taken through the
  /// whole of the deadline day, and close the day after.
  bool isPastDeadline([DateTime? now]) {
    final last = deadlineDate;
    if (last == null) return false;
    final today = now ?? DateTime.now().toUtc().add(const Duration(hours: 8));
    return DateTime(today.year, today.month, today.day).isAfter(last);
  }

  Announcement copyWith({
    bool? isOpen,
    bool? acceptsApplications,
    String? approvalStatus,
    String? rejectionReason,
    String? officeId,
    String? officeName,
  }) => Announcement(
    id: id,
    title: title,
    body: body,
    postedBy: postedBy,
    postedByRole: postedByRole,
    postedAt: postedAt,
    deadline: deadline,
    slots: slots,
    requirements: requirements,
    skills: skills,
    isOpen: isOpen ?? this.isOpen,
    acceptsApplications: acceptsApplications ?? this.acceptsApplications,
    postedById: postedById,
    officeId: officeId ?? this.officeId,
    officeName: officeName ?? this.officeName,
    approvalStatus: approvalStatus ?? this.approvalStatus,
    rejectionReason: rejectionReason ?? this.rejectionReason,
    academicYear: academicYear ?? this.academicYear,
    attachmentName: attachmentName,
    attachmentUrl: attachmentUrl,
    attachmentPath: attachmentPath,
    attachmentSize: attachmentSize,
  );
}

/// An application to be a Student Assistant. A student applies once per
/// academic year, through the Head's hiring call, not to an office:
/// 'Pending' until the Head picks them for screening ('For Screening'),
/// then 'Approved' (a Student Assistant with no office yet, placed later
/// by skills) or 'Waitlisted'. Before screening the Head may reject it
/// with a reason ('Rejected', e.g. a wrong document); the student can then
/// apply again, replacing it. 'Accepted' is only on older approvals.
class Application {
  /// What a general application is for, saved as its [announcementTitle].
  static const generalTitle = 'Student Assistant';

  static const pending = 'Pending';
  static const forScreening = 'For Screening';
  static const approved = 'Approved';
  static const waitlisted = 'Waitlisted';
  static const rejected = 'Rejected';

  /// The id of [applicantId]'s application in [academicYear]. Saving a
  /// second one is then an update, which the rules refuse a student.
  static String idFor(String applicantId, String academicYear) =>
      'app_${applicantId}_$academicYear';

  final String id;

  /// The hiring call applied through. Older applications name an office's
  /// posting here.
  final String announcementId;
  final String announcementTitle;
  final String applicantId;
  final String applicantName;
  final String appliedAt;
  final String status; // see the statuses above
  final String? remarks;
  final List<String> skills;
  final List<ApplicationDocument> submittedDocuments;
  final String? academicYear;

  /// The class schedule sent with it: the file and the subjects read from
  /// it. Becomes the Student Assistant's schedule when approved. Null for
  /// applications made before schedules were asked for.
  final ClassScheduleSubmission? classSchedule;

  /// The Student ID the applicant typed (e.g. "23B0626"), sent with a photo
  /// of their school ID (the document named [schoolIdDocument]). Null on
  /// applications made before the Student ID moved here from registration.
  final String? studentNumber;

  /// Who checked the Student ID against the photo (a Head's name), and
  /// when (an ISO time in UTC). Nobody is sent to screening or approved
  /// before this is set.
  final String? studentIdCheckedBy;
  final String? studentIdCheckedAt;

  /// The name the school ID photo is listed under among the documents.
  static const schoolIdDocument = 'School ID';

  /// The name the filled official Application Form `.docx` is listed under.
  static const applicationFormDocument = 'Application Form';

  /// Structured responses from the official Application Form for Student
  /// Assistantship. Null on applications submitted before the form was added.
  final ApplicationFormData? applicationForm;

  /// When the Head archived it (ISO, UTC) and who: it leaves the Head's
  /// Applications list (shown under "Archived"). Nothing else changes: the
  /// student sees it as before.
  final String? archivedAt;
  final String? archivedBy;
  bool get isArchived => archivedAt != null;

  /// Whether [requirement] (as saved, maybe "label::type") is the school
  /// ID: by its label, in any case.
  static bool isSchoolIdRequirement(String requirement) =>
      RequirementSpec.parse(requirement).label.trim().toLowerCase() ==
      schoolIdDocument.toLowerCase();

  /// Whether [requirement] refers to the filled Application Form.
  static bool isApplicationFormRequirement(String requirement) {
    final label = RequirementSpec.parse(requirement).label.trim().toLowerCase();
    return label == applicationFormDocument.toLowerCase() ||
        label == 'application form for student assistantship';
  }

  /// The photo of the school ID, or null when none was sent.
  ApplicationDocument? get schoolIdPhoto => submittedDocuments
      .where((d) => isSchoolIdRequirement(d.requirementName))
      .firstOrNull;

  /// The filled Application Form `.docx` document, or null when none was sent.
  ApplicationDocument? get applicationFormDoc => submittedDocuments
      .where(
        (d) =>
            isApplicationFormRequirement(d.requirementName) ||
            d.fileName.toLowerCase().startsWith('application-form-'),
      )
      .firstOrNull;

  bool get isStudentIdChecked => studentIdCheckedAt != null;

  Application({
    required this.id,
    required this.announcementId,
    required this.announcementTitle,
    required this.applicantId,
    required this.applicantName,
    required this.appliedAt,
    this.status = 'Pending',
    this.remarks,
    this.skills = const [],
    this.submittedDocuments = const [],
    this.academicYear,
    this.classSchedule,
    this.studentNumber,
    this.studentIdCheckedBy,
    this.studentIdCheckedAt,
    this.applicationForm,
    this.archivedAt,
    this.archivedBy,
  });

  /// 'Accepted' is how some older approvals were saved.
  bool get isApproved => status == approved || status == 'Accepted';

  /// Still waiting on the Head: not picked for screening yet, or picked and
  /// not screened yet.
  bool get isUndecided => status == pending || status == forScreening;

  factory Application.fromJson(Map<String, dynamic> json) => Application(
    id: json['_id'] ?? json['id'] ?? '',
    announcementId: json['announcementId'] ?? '',
    announcementTitle: json['announcementTitle'] ?? '',
    applicantId: json['applicantId'] ?? '',
    applicantName: json['applicantName'] ?? '',
    appliedAt: json['appliedAt'] ?? '',
    status: json['status'] ?? 'Pending',
    remarks: json['remarks'],
    skills:
        (json['skills'] as List<dynamic>?)?.map((e) => e.toString()).toList() ??
        const [],
    submittedDocuments:
        (json['submittedDocuments'] as List<dynamic>?)
            ?.map(
              (d) => ApplicationDocument.fromJson(d as Map<String, dynamic>),
            )
            .toList() ??
        const [],
    academicYear: json['academicYear']?.toString(),
    classSchedule: json['classSchedule'] is Map
        ? ClassScheduleSubmission.fromJson(
            Map<String, dynamic>.from(json['classSchedule'] as Map),
          )
        : null,
    studentNumber: _textOrNull(json['studentNumber']),
    studentIdCheckedBy: _textOrNull(json['studentIdCheckedBy']),
    studentIdCheckedAt: _textOrNull(json['studentIdCheckedAt']),
    applicationForm: json['applicationForm'] is Map
        ? ApplicationFormData.fromJson(
            Map<String, dynamic>.from(json['applicationForm'] as Map),
          )
        : null,
    archivedAt: _textOrNull(json['archivedAt']),
    archivedBy: _textOrNull(json['archivedBy']),
  );

  static String? _textOrNull(Object? value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  Application copyWith({
    String? status,
    String? remarks,
    String? academicYear,
    List<ApplicationDocument>? submittedDocuments,
    String? studentIdCheckedBy,
    String? studentIdCheckedAt,
    ApplicationFormData? applicationForm,
    String? archivedAt,
    String? archivedBy,
    bool clearArchive = false,
  }) => Application(
    archivedAt: clearArchive ? null : archivedAt ?? this.archivedAt,
    archivedBy: clearArchive ? null : archivedBy ?? this.archivedBy,
    classSchedule: classSchedule,
    studentNumber: studentNumber,
    studentIdCheckedBy: studentIdCheckedBy ?? this.studentIdCheckedBy,
    studentIdCheckedAt: studentIdCheckedAt ?? this.studentIdCheckedAt,
    applicationForm: applicationForm ?? this.applicationForm,
    id: id,
    announcementId: announcementId,
    announcementTitle: announcementTitle,
    applicantId: applicantId,
    applicantName: applicantName,
    appliedAt: appliedAt,
    skills: skills,
    status: status ?? this.status,
    remarks: remarks ?? this.remarks,
    submittedDocuments: submittedDocuments ?? this.submittedDocuments,
    academicYear: academicYear ?? this.academicYear,
  );
}

class ScreeningRecord {
  final String id;
  final String applicationId;
  final String applicantId;
  final String fullName;
  final String studentNumber;
  final String academicProgram;
  final String yearLevel;
  final String permanentAddress;
  final String presentAddress;
  final String contactInformation;
  final String targetOfficeId;
  final String targetOfficeName;
  final Map<String, int> skills;
  final Map<String, String> skillNotes;
  final Map<String, int> overall;
  final Map<String, String> overallNotes;
  final String recommendation;
  final String interviewerName;
  final String interviewerDate;
  final String notedByName;
  final String notedByTitle;
  final String generalNotes;
  final String status;
  final String? academicYear;
  final String? createdAt;

  /// When the Head archived it (ISO, UTC) and who: it leaves the Screening
  /// Records list (shown under "Archived"). Nothing else changes: the
  /// application card, documents and history still use it.
  final String? archivedAt;
  final String? archivedBy;
  bool get isArchived => archivedAt != null;

  const ScreeningRecord({
    required this.id,
    required this.applicationId,
    required this.applicantId,
    required this.fullName,
    required this.studentNumber,
    required this.academicProgram,
    required this.yearLevel,
    required this.permanentAddress,
    required this.presentAddress,
    required this.contactInformation,
    required this.targetOfficeId,
    required this.targetOfficeName,
    required this.skills,
    required this.skillNotes,
    required this.overall,
    required this.overallNotes,
    required this.recommendation,
    required this.interviewerName,
    required this.interviewerDate,
    required this.notedByName,
    required this.notedByTitle,
    required this.generalNotes,
    this.status = 'Completed',
    this.academicYear,
    this.createdAt,
    this.archivedAt,
    this.archivedBy,
  });

  /// The average of every skill and overall rating, out of 5.
  double get averageScore {
    final values = [...skills.values, ...overall.values];
    return values.isEmpty ? 0 : values.reduce((a, b) => a + b) / values.length;
  }

  /// Keyed by applicant + academic year so re-screening the same person in a
  /// later academic year creates a new historical record instead of
  /// overwriting the previous one. Without an applicant, by the application;
  /// without either (a walk-in from "New Applicant Screening"), by
  /// [fallback], the record's own id, or a new one from the clock. A
  /// [fallback] that is already a screening id is kept as it is, so saving a
  /// walk-in again keeps its id.
  static String stableIdForApplicant({
    required String applicantId,
    String? applicationId,
    String? fallback,
    String? academicYear,
  }) {
    final applicant = applicantId.trim();
    final application = (applicationId ?? '').trim();
    final own = (fallback ?? '').trim();
    if (applicant.isEmpty && application.isEmpty && own.startsWith('screen-')) {
      return own;
    }
    final seed = applicant.isNotEmpty
        ? applicant
        : application.isNotEmpty
        ? application
        : own.isNotEmpty
        ? own
        : DateTime.now().millisecondsSinceEpoch.toString();
    final yearSuffix = (academicYear ?? '').trim().isNotEmpty
        ? '-${academicYear!.trim()}'
        : '';
    return 'screen-$seed$yearSuffix';
  }

  ScreeningRecord withId(String newId) => ScreeningRecord(
    id: newId,
    applicationId: applicationId,
    applicantId: applicantId,
    fullName: fullName,
    studentNumber: studentNumber,
    academicProgram: academicProgram,
    yearLevel: yearLevel,
    permanentAddress: permanentAddress,
    presentAddress: presentAddress,
    contactInformation: contactInformation,
    targetOfficeId: targetOfficeId,
    targetOfficeName: targetOfficeName,
    skills: skills,
    skillNotes: skillNotes,
    overall: overall,
    overallNotes: overallNotes,
    recommendation: recommendation,
    interviewerName: interviewerName,
    interviewerDate: interviewerDate,
    notedByName: notedByName,
    notedByTitle: notedByTitle,
    generalNotes: generalNotes,
    status: status,
    academicYear: academicYear,
    createdAt: createdAt,
    archivedAt: archivedAt,
    archivedBy: archivedBy,
  );

  /// With [clearArchive] the copy is no longer archived.
  ScreeningRecord copyWithMeta({
    String? academicYear,
    String? createdAt,
    String? archivedAt,
    String? archivedBy,
    bool clearArchive = false,
  }) => ScreeningRecord(
    id: id,
    applicationId: applicationId,
    applicantId: applicantId,
    fullName: fullName,
    studentNumber: studentNumber,
    academicProgram: academicProgram,
    yearLevel: yearLevel,
    permanentAddress: permanentAddress,
    presentAddress: presentAddress,
    contactInformation: contactInformation,
    targetOfficeId: targetOfficeId,
    targetOfficeName: targetOfficeName,
    skills: skills,
    skillNotes: skillNotes,
    overall: overall,
    overallNotes: overallNotes,
    recommendation: recommendation,
    interviewerName: interviewerName,
    interviewerDate: interviewerDate,
    notedByName: notedByName,
    notedByTitle: notedByTitle,
    generalNotes: generalNotes,
    status: status,
    academicYear: academicYear ?? this.academicYear,
    createdAt: createdAt ?? this.createdAt,
    archivedAt: clearArchive ? null : archivedAt ?? this.archivedAt,
    archivedBy: clearArchive ? null : archivedBy ?? this.archivedBy,
  );

  factory ScreeningRecord.fromJson(Map<String, dynamic> json) =>
      ScreeningRecord(
        id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
        applicationId: json['applicationId']?.toString() ?? '',
        applicantId: json['applicantId']?.toString() ?? '',
        fullName: json['fullName']?.toString() ?? '',
        studentNumber: json['studentNumber']?.toString() ?? '',
        academicProgram: json['academicProgram']?.toString() ?? '',
        yearLevel: json['yearLevel']?.toString() ?? '',
        permanentAddress: json['permanentAddress']?.toString() ?? '',
        presentAddress: json['presentAddress']?.toString() ?? '',
        contactInformation: json['contactInformation']?.toString() ?? '',
        targetOfficeId: json['targetOfficeId']?.toString() ?? '',
        targetOfficeName: json['targetOfficeName']?.toString() ?? '',
        skills: _intMap(json['skills']),
        skillNotes: _stringMap(json['skillNotes']),
        overall: _intMap(json['overall']),
        overallNotes: _stringMap(json['overallNotes']),
        recommendation: json['recommendation']?.toString() ?? 'Recommended',
        interviewerName: json['interviewerName']?.toString() ?? '',
        interviewerDate: json['interviewerDate']?.toString() ?? '',
        notedByName: json['notedByName']?.toString() ?? '',
        notedByTitle: json['notedByTitle']?.toString() ?? '',
        generalNotes: json['generalNotes']?.toString() ?? '',
        status: json['status']?.toString() ?? 'Completed',
        academicYear: json['academicYear']?.toString(),
        createdAt: json['createdAt']?.toString(),
        archivedAt: Application._textOrNull(json['archivedAt']),
        archivedBy: Application._textOrNull(json['archivedBy']),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'applicationId': applicationId,
    'applicantId': applicantId,
    'fullName': fullName,
    'studentNumber': studentNumber,
    'academicProgram': academicProgram,
    'yearLevel': yearLevel,
    'permanentAddress': permanentAddress,
    'presentAddress': presentAddress,
    'contactInformation': contactInformation,
    'targetOfficeId': targetOfficeId,
    'targetOfficeName': targetOfficeName,
    'skills': skills,
    'skillNotes': skillNotes,
    'overall': overall,
    'overallNotes': overallNotes,
    'recommendation': recommendation,
    'interviewerName': interviewerName,
    'interviewerDate': interviewerDate,
    'notedByName': notedByName,
    'notedByTitle': notedByTitle,
    'generalNotes': generalNotes,
    'status': status,
    'academicYear': academicYear,
    'createdAt': createdAt,
    if (archivedAt != null) 'archivedAt': archivedAt,
    if (archivedBy != null) 'archivedBy': archivedBy,
  };

  static Map<String, int> _intMap(dynamic value) => value is Map
      ? value.map(
          (key, item) => MapEntry(key.toString(), (item as num?)?.toInt() ?? 0),
        )
      : <String, int>{};

  static Map<String, String> _stringMap(dynamic value) => value is Map
      ? value.map(
          (key, item) => MapEntry(key.toString(), item?.toString() ?? ''),
        )
      : <String, String>{};
}

class ApplicationDocument {
  final String id;
  final String applicationId;
  final String requirementName;
  final String fileName;
  final String uploadedAt;
  final String? description;
  final double? fileSize;
  final Uint8List? bytes; // Store file bytes for download capability
  final String? storagePath;
  final String? downloadUrl;

  ApplicationDocument({
    required this.id,
    required this.applicationId,
    required this.requirementName,
    required this.fileName,
    required this.uploadedAt,
    this.description,
    this.fileSize,
    this.bytes,
    this.storagePath,
    this.downloadUrl,
  });

  factory ApplicationDocument.fromJson(Map<String, dynamic> json) =>
      ApplicationDocument(
        id: json['_id'] ?? json['id'] ?? '',
        applicationId: json['applicationId'] ?? '',
        requirementName: json['requirementName'] ?? '',
        fileName: json['fileName'] ?? '',
        uploadedAt: json['uploadedAt'] ?? '',
        description: json['description'],
        fileSize: json['fileSize'] is num
            ? (json['fileSize'] as num).toDouble()
            : null,
        bytes: json['bytes'] is List
            ? Uint8List.fromList(
                (json['bytes'] as List)
                    .map((value) => int.tryParse(value.toString()) ?? 0)
                    .toList(),
              )
            : null,
        storagePath: json['storagePath'],
        downloadUrl: json['downloadUrl'],
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'applicationId': applicationId,
    'requirementName': requirementName,
    'fileName': fileName,
    'uploadedAt': uploadedAt,
    'description': description,
    'fileSize': fileSize,
    // Firestore rejects raw Uint8List payloads for large uploaded docs.
    // Keep the metadata and storage URL so the document remains readable
    // without writing the full file bytes into the database.
    'storagePath': storagePath,
    'downloadUrl': downloadUrl,
  };
}

class AppNotification {
  final String id;
  final String userId;
  final String title;
  final String message;
  final String type; // 'announcement', 'application', 'system'
  final String createdAt;
  final bool isRead;
  final String? attachmentName;
  final String? attachmentUrl;

  /// The year an 'academic_year' notification is about, whose archive
  /// preview or summary tapping it opens.
  final String? academicYear;

  /// What it is about, for opening it: a student's account id for payroll
  /// notices, else the id of the application, forward, schedule request,
  /// task or report. Null on older notifications (they open the page).
  final String? refId;

  AppNotification({
    required this.id,
    required this.userId,
    required this.title,
    required this.message,
    required this.type,
    required this.createdAt,
    this.isRead = false,
    this.attachmentName,
    this.attachmentUrl,
    this.academicYear,
    this.refId,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] ?? json['_id'] ?? '',
        userId: json['userId'] ?? '',
        title: json['title'] ?? '',
        message: json['message'] ?? '',
        type: json['type'] ?? 'system',
        createdAt: _formatNotificationDate(json['createdAt']),
        isRead: json['isRead'] == true,
        attachmentName: json['attachmentName'],
        attachmentUrl: json['attachmentUrl'],
        academicYear: json['academicYear']?.toString(),
        refId: json['refId']?.toString(),
      );

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'title': title,
    'message': message,
    'type': type,
    'createdAt': createdAt,
    'isRead': isRead,
    'attachmentName': attachmentName,
    'attachmentUrl': attachmentUrl,
    'academicYear': academicYear,
    'refId': refId,
  }..removeWhere((_, v) => v == null);

  AppNotification copyWith({bool? isRead}) => AppNotification(
    id: id,
    userId: userId,
    title: title,
    message: message,
    type: type,
    createdAt: createdAt,
    isRead: isRead ?? this.isRead,
    attachmentName: attachmentName,
    attachmentUrl: attachmentUrl,
    academicYear: academicYear,
    refId: refId,
  );
}

/// A single item a Supervisor has forwarded up to the Head — an approved
/// report, a submitted performance evaluation, or a generated DTR/
/// Accomplishment report. Shown on the Head's dedicated "Sent to Head"
/// screen, grouped by student, instead of mixed into general notifications.
class HeadForward {
  final String id;
  final String type; // 'report' | 'evaluation' | 'dtr_report'
  final String studentId;
  final String studentName;
  final String title;
  final String fileName;
  final String? downloadUrl;
  // Supabase storage path for the file. The stored downloadUrl is a signed
  // URL that expires (~1hr), so downloads should always request a fresh
  // signed URL from this path rather than opening downloadUrl directly.
  final String? storagePath;
  final String sentByName;
  final String? sentById;
  final String sentAt;
  final bool reviewed;

  HeadForward({
    required this.id,
    required this.type,
    required this.studentId,
    required this.studentName,
    required this.title,
    required this.fileName,
    this.downloadUrl,
    this.storagePath,
    required this.sentByName,
    this.sentById,
    required this.sentAt,
    this.reviewed = false,
  });

  factory HeadForward.fromJson(Map<String, dynamic> json) => HeadForward(
    id: json['_id'] ?? json['id'] ?? '',
    type: json['type'] ?? 'report',
    studentId: json['studentId'] ?? '',
    studentName: json['studentName'] ?? '',
    title: json['title'] ?? '',
    fileName: json['fileName'] ?? '',
    downloadUrl: json['downloadUrl'],
    storagePath: json['storagePath'],
    sentByName: json['sentByName'] ?? '',
    sentById: json['sentById'],
    sentAt: json['sentAt'] ?? '',
    reviewed: json['reviewed'] == true,
  );

  static const _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  /// The month a DTR/Accomplishment Report covers, as (year, month), read
  /// from its title: "DTR/Accomplishment Report (September 2026)". Null for
  /// anything else.
  (int, int)? get dtrMonth {
    if (type != 'dtr_report') return null;
    final match = RegExp(r'\(([A-Za-z]+) (\d{4})\)\s*$').firstMatch(title);
    if (match == null) return null;
    final name = match.group(1)!.toLowerCase();
    final index = _monthNames.indexWhere(
      (m) => m.toLowerCase() == name || m.substring(0, 3).toLowerCase() == name,
    );
    if (index < 0) return null;
    return (int.parse(match.group(2)!), index + 1);
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'studentId': studentId,
    'studentName': studentName,
    'title': title,
    'fileName': fileName,
    'downloadUrl': downloadUrl,
    'storagePath': storagePath,
    'sentByName': sentByName,
    'sentById': sentById,
    'sentAt': sentAt,
    'reviewed': reviewed,
  }..removeWhere((_, v) => v == null);

  HeadForward copyWith({bool? reviewed}) => HeadForward(
    id: id,
    type: type,
    studentId: studentId,
    studentName: studentName,
    title: title,
    fileName: fileName,
    downloadUrl: downloadUrl,
    storagePath: storagePath,
    sentByName: sentByName,
    sentById: sentById,
    sentAt: sentAt,
    reviewed: reviewed ?? this.reviewed,
  );
}

class Document {
  final String id;
  final String name;
  final String fileName;
  final String uploadedBy;
  final String uploadedAt;
  final String documentType; // 'Certificate', 'Report', 'Assignment', 'Other'
  final String? description;
  final String? filePath;
  final double? fileSize; // in MB
  final String? downloadUrl;

  /// Which folder this file lives in, in the Head's Document Folders
  /// screen (a folder id). Null when it's attached directly to a student
  /// instead (see [studentId]) or otherwise unfiled.
  final String? folderId;

  /// When set, this file is shown on that student's own document list
  /// (e.g. an ad-hoc file the Head attaches to a specific student) rather
  /// than inside a general folder.
  final String? studentId;
  final String? studentName;

  Document({
    required this.id,
    required this.name,
    required this.fileName,
    required this.uploadedBy,
    required this.uploadedAt,
    required this.documentType,
    this.description,
    this.filePath,
    this.fileSize,
    this.downloadUrl,
    this.folderId,
    this.studentId,
    this.studentName,
  });

  factory Document.fromJson(Map<String, dynamic> json) => Document(
    id: json['_id'] ?? json['id'] ?? '',
    name: json['name'] ?? '',
    fileName: json['fileName'] ?? '',
    uploadedBy: json['uploadedBy'] ?? '',
    uploadedAt: json['uploadedAt'] ?? '',
    documentType: json['documentType'] ?? 'Other',
    description: json['description'],
    filePath: json['filePath'],
    fileSize: (json['fileSize'] as num?)?.toDouble(),
    downloadUrl: json['downloadUrl']?.toString(),
    folderId: json['folderId']?.toString(),
    studentId: json['studentId']?.toString(),
    studentName: json['studentName']?.toString(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'fileName': fileName,
    'uploadedBy': uploadedBy,
    'uploadedAt': uploadedAt,
    'documentType': documentType,
    'description': description,
    'filePath': filePath,
    'fileSize': fileSize,
    'downloadUrl': downloadUrl,
    'folderId': folderId,
    'studentId': studentId,
    'studentName': studentName,
  };
}

/// The 7 rubric criteria used on the official
/// "Performance Evaluation for Student Assistants" form,
/// each rated 1-10 (10-9 Exceptional ... 2-1 Consistently Below Expectations).
class EvaluationCriteria {
  static const List<String> keys = [
    'schedule',
    'assignedWork',
    'initiative',
    'quality',
    'cooperation',
    'attitude',
    'workLifeBalance',
  ];

  static const Map<String, String> labels = {
    'schedule':
        'Schedule: punctuality, dependability, coverage as needed, accountability',
    'assignedWork':
        'Assigned work: willingness, dependability, completeness, sense of responsibility',
    'initiative': 'Initiative: seeking work, asking questions, big picture',
    'quality':
        'Quality: accuracy, neatness, order, consideration, alertness, attentiveness',
    'cooperation':
        'Cooperation & Respect: teamwork, relations with staff/peers, communication',
    'attitude':
        'Attitude: helpfulness, professionalism, relations with patrons, prioritizing service, approachability',
    'workLifeBalance':
        'Work/Life Balance: separation of personal interests from job, no '
        'inappropriate use of phone/texting/chatting, professionalism/ '
        'representative of the office',
  };

  /// Rating-band label, e.g. 9 -> "Exceptional".
  static String bandLabel(int score) {
    if (score >= 9) return 'Exceptional';
    if (score >= 7) return 'Exceeds Expectations';
    if (score >= 5) return 'Meets Expectations';
    if (score >= 3) return 'Improvement Needed';
    return 'Consistently Below Expectations';
  }
}

/// A supervisor's end-of-semester performance evaluation of a student
/// assistant, based on verified DTR (attendance) and an approved
/// accomplishment report, mirroring the official evaluation form.
class Evaluation {
  final String id;
  final String studentId;
  final String studentName;
  final String office; // Office/College/Department Assigned
  final String term; // 'First Semester' | 'Midyear Term' | 'Second Semester'
  final String periodCovered;
  final String dateOfRating;
  final bool eligibleForRehire;

  /// One score (1-10) per key in [EvaluationCriteria.keys].
  final Map<String, int> ratings;

  /// Overall evaluation score (1-10), based on the individual ratings above.
  final int overallRating;

  final String departmentHeadComments;
  final String supervisorId;
  final String supervisorName;

  /// Snapshot of the basis used for this evaluation at the time it was made.
  final double verifiedDtrHours;
  final int approvedReportCount;

  final String status; // 'Draft' | 'Submitted'
  final String? academicYear;
  final String? createdAt;
  final String? updatedAt;
  final bool sentToHead;
  final String? sentToHeadAt;
  final String? headAttachmentName;
  final String? headAttachmentPath;
  final String? headAttachmentUrl;

  Evaluation({
    required this.id,
    required this.studentId,
    required this.studentName,
    required this.office,
    required this.term,
    required this.periodCovered,
    required this.dateOfRating,
    required this.eligibleForRehire,
    required this.ratings,
    required this.overallRating,
    required this.departmentHeadComments,
    required this.supervisorId,
    required this.supervisorName,
    this.verifiedDtrHours = 0,
    this.approvedReportCount = 0,
    this.status = 'Submitted',
    this.academicYear,
    this.createdAt,
    this.updatedAt,
    this.sentToHead = false,
    this.sentToHeadAt,
    this.headAttachmentName,
    this.headAttachmentPath,
    this.headAttachmentUrl,
  });

  double get averageRating {
    if (ratings.isEmpty) return 0;
    final sum = ratings.values.fold<int>(0, (a, b) => a + b);
    return sum / ratings.length;
  }

  factory Evaluation.fromJson(Map<String, dynamic> json) => Evaluation(
    id: json['_id'] ?? json['id'] ?? '',
    studentId: json['studentId'] ?? '',
    studentName: json['studentName'] ?? '',
    office: json['office'] ?? '',
    term: json['term'] ?? 'First Semester',
    periodCovered: json['periodCovered'] ?? '',
    dateOfRating: json['dateOfRating'] ?? '',
    eligibleForRehire: json['eligibleForRehire'] == true,
    ratings:
        (json['ratings'] as Map<String, dynamic>?)?.map(
          (k, v) => MapEntry(k, (v as num).toInt()),
        ) ??
        const {},
    overallRating: (json['overallRating'] ?? 0) is num
        ? (json['overallRating'] as num).toInt()
        : 0,
    departmentHeadComments: json['departmentHeadComments'] ?? '',
    supervisorId: json['supervisorId'] ?? '',
    supervisorName: json['supervisorName'] ?? '',
    verifiedDtrHours: (json['verifiedDtrHours'] ?? 0).toDouble(),
    approvedReportCount: (json['approvedReportCount'] ?? 0) is num
        ? (json['approvedReportCount'] as num).toInt()
        : 0,
    status: json['status'] ?? 'Submitted',
    academicYear: json['academicYear']?.toString(),
    createdAt: json['createdAt'],
    updatedAt: json['updatedAt'],
    sentToHead: json['sentToHead'] == true,
    sentToHeadAt: json['sentToHeadAt'],
    headAttachmentName: json['headAttachmentName'],
    headAttachmentPath: json['headAttachmentPath'],
    headAttachmentUrl: json['headAttachmentUrl'],
  );

  Map<String, dynamic> toJson() => {
    'studentId': studentId,
    'studentName': studentName,
    'office': office,
    'term': term,
    'periodCovered': periodCovered,
    'dateOfRating': dateOfRating,
    'eligibleForRehire': eligibleForRehire,
    'ratings': ratings,
    'overallRating': overallRating,
    'departmentHeadComments': departmentHeadComments,
    'supervisorId': supervisorId,
    'supervisorName': supervisorName,
    'verifiedDtrHours': verifiedDtrHours,
    'approvedReportCount': approvedReportCount,
    'status': status,
    'academicYear': academicYear,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'sentToHead': sentToHead,
    'sentToHeadAt': sentToHeadAt,
    'headAttachmentName': headAttachmentName,
    'headAttachmentPath': headAttachmentPath,
    'headAttachmentUrl': headAttachmentUrl,
  }..removeWhere((_, v) => v == null);

  Evaluation copyWith({
    String? office,
    String? term,
    String? periodCovered,
    String? dateOfRating,
    bool? eligibleForRehire,
    Map<String, int>? ratings,
    int? overallRating,
    String? departmentHeadComments,
    double? verifiedDtrHours,
    int? approvedReportCount,
    String? status,
    String? updatedAt,
    bool? sentToHead,
    String? sentToHeadAt,
    String? headAttachmentName,
    String? headAttachmentPath,
    String? headAttachmentUrl,
  }) => Evaluation(
    id: id,
    studentId: studentId,
    studentName: studentName,
    office: office ?? this.office,
    term: term ?? this.term,
    periodCovered: periodCovered ?? this.periodCovered,
    dateOfRating: dateOfRating ?? this.dateOfRating,
    eligibleForRehire: eligibleForRehire ?? this.eligibleForRehire,
    ratings: ratings ?? this.ratings,
    overallRating: overallRating ?? this.overallRating,
    departmentHeadComments:
        departmentHeadComments ?? this.departmentHeadComments,
    supervisorId: supervisorId,
    supervisorName: supervisorName,
    verifiedDtrHours: verifiedDtrHours ?? this.verifiedDtrHours,
    approvedReportCount: approvedReportCount ?? this.approvedReportCount,
    status: status ?? this.status,
    academicYear: academicYear,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    sentToHead: sentToHead ?? this.sentToHead,
    sentToHeadAt: sentToHeadAt ?? this.sentToHeadAt,
    headAttachmentName: headAttachmentName ?? this.headAttachmentName,
    headAttachmentPath: headAttachmentPath ?? this.headAttachmentPath,
    headAttachmentUrl: headAttachmentUrl ?? this.headAttachmentUrl,
  );
}

/// The Head's decision on whether a Student Assistant is kept on for an
/// upcoming term — the follow-through on the supervisor's "Eligible for
/// Rehire" mark on their performance evaluation. There is one record per
/// student per target term (see [idFor]), so changing a decision overwrites
/// it instead of piling up duplicates.
///
/// The decision is recorded (and the student notified) straight away, but
/// its effect on the roster — office placement, role, and the students
/// record — is only [applied] once the target term has started, so a
/// student who won't be rehired can still finish the current term.
class RehireRecord {
  /// Academic terms in calendar order within one academic year — the same
  /// options as the Settings screen's "Semester / Academic Term".
  static const List<String> terms = ['1st Semester', '2nd Semester', 'Summer'];

  static const String rehired = 'Rehired';
  static const String notRehired = 'Not Rehired';

  final String id;
  final String studentId; // the student's user id
  final String studentName;
  final String? saId;
  final String academicYear; // the term being hired for
  final String semester;
  final String decision; // [rehired] | [notRehired]
  final List<String> officeIds;
  final List<String> officeNames;

  /// Snapshot of the performance evaluation the decision was based on.
  /// [eligibleForRehire] is null when there was no evaluation on file.
  final String? evaluationId;
  final String? evaluationTerm;
  final String? evaluationAcademicYear;
  final int? evaluationOverallRating;
  final bool? eligibleForRehire;

  final String remarks;
  final String decidedById;
  final String decidedByName;
  final String decidedAt;
  final bool applied;
  final String? appliedAt;

  /// The new term's Contract of Appointment, generated on a rehire and filed
  /// under the student in Student Documents.
  final String? contractDocumentId;
  final String? contractFileName;
  final String? contractStoragePath;
  final String? contractDownloadUrl;

  /// The Head recorded "Not rehired" because the student said they don't
  /// want to continue (see RehireAnswer).
  final bool studentDeclined;

  const RehireRecord({
    required this.id,
    required this.studentId,
    required this.studentName,
    this.saId,
    required this.academicYear,
    required this.semester,
    required this.decision,
    this.officeIds = const [],
    this.officeNames = const [],
    this.evaluationId,
    this.evaluationTerm,
    this.evaluationAcademicYear,
    this.evaluationOverallRating,
    this.eligibleForRehire,
    this.remarks = '',
    required this.decidedById,
    required this.decidedByName,
    required this.decidedAt,
    this.applied = false,
    this.appliedAt,
    this.contractDocumentId,
    this.contractFileName,
    this.contractStoragePath,
    this.contractDownloadUrl,
    this.studentDeclined = false,
  });

  bool get isRehired => decision == rehired;
  bool get hasContract =>
      (contractStoragePath ?? '').isNotEmpty ||
      (contractDownloadUrl ?? '').isNotEmpty;
  String get termLabel => termLabelFor(academicYear, semester);

  static String termLabelFor(String academicYear, String semester) =>
      '$semester, AY $academicYear';

  static String idFor(String studentId, String academicYear, String semester) =>
      'rehire_${studentId}_${academicYear}_'
      '${semester.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '-')}';

  /// "2026-2027" shifted by [years], e.g. +1 -> "2027-2028". Returned
  /// unchanged if it isn't in that shape.
  static String shiftAcademicYear(String academicYear, int years) {
    final match = RegExp(r'^(\d{4})-(\d{4})$').firstMatch(academicYear.trim());
    if (match == null) return academicYear;
    final start = int.parse(match.group(1)!) + years;
    final end = int.parse(match.group(2)!) + years;
    return '$start-$end';
  }

  /// The term right after [semester] of [academicYear]; Summer rolls over
  /// into the next academic year's 1st Semester.
  static ({String academicYear, String semester}) nextTerm(
    String academicYear,
    String semester,
  ) {
    final index = terms.indexOf(semester);
    if (index >= 0 && index < terms.length - 1) {
      return (academicYear: academicYear, semester: terms[index + 1]);
    }
    return (
      academicYear: shiftAcademicYear(academicYear, 1),
      semester: terms.first,
    );
  }

  /// Sortable position of a term on the calendar, or null if either part
  /// can't be read.
  static int? termOrder(String academicYear, String semester) {
    final startYear = int.tryParse(academicYear.trim().split('-').first);
    final index = terms.indexOf(semester);
    if (startYear == null || index < 0) return null;
    return startYear * 10 + index;
  }

  /// First day of a term, using the same months as the evaluation form's
  /// default "Period Covered": 1st Semester from August, 2nd Semester from
  /// January, Summer from June.
  static DateTime? termStart(String academicYear, String semester) {
    final match = RegExp(r'^(\d{4})-(\d{4})$').firstMatch(academicYear.trim());
    if (match == null) return null;
    final startYear = int.parse(match.group(1)!);
    final endYear = int.parse(match.group(2)!);
    switch (semester) {
      case '1st Semester':
        return DateTime(startYear, 8, 1);
      case '2nd Semester':
        return DateTime(endYear, 1, 1);
      case 'Summer':
        return DateTime(endYear, 6, 1);
      default:
        return null;
    }
  }

  /// Last day of a term, the usual pay period's end: December 31, May 31,
  /// or July 31 for Summer.
  static DateTime? termEnd(String academicYear, String semester) {
    final start = termStart(academicYear, semester);
    if (start == null) return null;
    final months = semester == 'Summer' ? 2 : 5;
    return DateTime(start.year, start.month + months, 0);
  }

  factory RehireRecord.fromJson(Map<String, dynamic> json) => RehireRecord(
    id: json['id']?.toString() ?? json['_id']?.toString() ?? '',
    studentId: json['studentId']?.toString() ?? '',
    studentName: json['studentName']?.toString() ?? '',
    saId: json['saId']?.toString(),
    academicYear: json['academicYear']?.toString() ?? '',
    semester: json['semester']?.toString() ?? '',
    decision: json['decision']?.toString() ?? notRehired,
    officeIds:
        (json['officeIds'] as List<dynamic>?)
            ?.map((value) => value.toString())
            .toList() ??
        const [],
    officeNames:
        (json['officeNames'] as List<dynamic>?)
            ?.map((value) => value.toString())
            .toList() ??
        const [],
    evaluationId: json['evaluationId']?.toString(),
    evaluationTerm: json['evaluationTerm']?.toString(),
    evaluationAcademicYear: json['evaluationAcademicYear']?.toString(),
    evaluationOverallRating: (json['evaluationOverallRating'] as num?)?.toInt(),
    eligibleForRehire: json['eligibleForRehire'] as bool?,
    remarks: json['remarks']?.toString() ?? '',
    decidedById: json['decidedById']?.toString() ?? '',
    decidedByName: json['decidedByName']?.toString() ?? '',
    decidedAt: json['decidedAt']?.toString() ?? '',
    applied: json['applied'] == true,
    appliedAt: json['appliedAt']?.toString(),
    contractDocumentId: json['contractDocumentId']?.toString(),
    contractFileName: json['contractFileName']?.toString(),
    contractStoragePath: json['contractStoragePath']?.toString(),
    contractDownloadUrl: json['contractDownloadUrl']?.toString(),
    studentDeclined: json['studentDeclined'] == true,
  );

  Map<String, dynamic> toJson() => {
    'studentId': studentId,
    'studentName': studentName,
    'saId': saId,
    'academicYear': academicYear,
    'semester': semester,
    'decision': decision,
    'officeIds': officeIds,
    'officeNames': officeNames,
    'evaluationId': evaluationId,
    'evaluationTerm': evaluationTerm,
    'evaluationAcademicYear': evaluationAcademicYear,
    'evaluationOverallRating': evaluationOverallRating,
    'eligibleForRehire': eligibleForRehire,
    'remarks': remarks,
    'decidedById': decidedById,
    'decidedByName': decidedByName,
    'decidedAt': decidedAt,
    'applied': applied,
    'appliedAt': appliedAt,
    'contractDocumentId': contractDocumentId,
    'contractFileName': contractFileName,
    'contractStoragePath': contractStoragePath,
    'contractDownloadUrl': contractDownloadUrl,
    'studentDeclined': studentDeclined ? true : null,
  }..removeWhere((_, v) => v == null);

  RehireRecord copyWith({
    bool? applied,
    String? appliedAt,
    String? contractDocumentId,
    String? contractFileName,
    String? contractStoragePath,
    String? contractDownloadUrl,
  }) => RehireRecord(
    id: id,
    studentId: studentId,
    studentName: studentName,
    saId: saId,
    academicYear: academicYear,
    semester: semester,
    decision: decision,
    officeIds: officeIds,
    officeNames: officeNames,
    evaluationId: evaluationId,
    evaluationTerm: evaluationTerm,
    evaluationAcademicYear: evaluationAcademicYear,
    evaluationOverallRating: evaluationOverallRating,
    eligibleForRehire: eligibleForRehire,
    remarks: remarks,
    decidedById: decidedById,
    decidedByName: decidedByName,
    decidedAt: decidedAt,
    applied: applied ?? this.applied,
    appliedAt: appliedAt ?? this.appliedAt,
    contractDocumentId: contractDocumentId ?? this.contractDocumentId,
    contractFileName: contractFileName ?? this.contractFileName,
    contractStoragePath: contractStoragePath ?? this.contractStoragePath,
    contractDownloadUrl: contractDownloadUrl ?? this.contractDownloadUrl,
    studentDeclined: studentDeclined,
  );
}

/// One row of the batch endorsement letter's Student Assistant table.
class EndorsementEntry {
  final String saNumber;
  final String name;
  final String office;
  final String supervisor;

  const EndorsementEntry({
    required this.saNumber,
    required this.name,
    required this.office,
    required this.supervisor,
  });
}

/// Fills the "Endorsement of Student Assistants for Deployment" letter sent
/// to the VP for Student Affairs and Services — a single-page summary
/// listing every Approved applicant, for the Head to submit as a batch
/// instead of one endorsement per student.
class EndorsementData {
  final String date;
  final String semester;
  final String academicYear;
  final String effectivePeriod;
  final String batchLabel;
  final String vpName;
  final String campusDirectorName;
  final String headSwsName;
  final String preparedByName;
  final String preparedByTitle;
  final List<EndorsementEntry> entries;

  const EndorsementData({
    required this.date,
    required this.semester,
    required this.academicYear,
    required this.effectivePeriod,
    required this.batchLabel,
    required this.vpName,
    required this.campusDirectorName,
    required this.headSwsName,
    required this.preparedByName,
    required this.preparedByTitle,
    required this.entries,
    this.vpSurname = '',
  });

  /// The surname in the letter's "Dear VP …:" line.
  final String vpSurname;

  String get semesterLabel => '$semester, AY $academicYear';
  String get semesterLabelLong => '$semester, Academic Year $academicYear';
}

/// The officials named on the endorsement letters (the batch Endorsement
/// Summary and the Interview form's request letter), kept in
/// `meta/endorsement_signatories` so the Head types them once.
class EndorsementSignatories {
  final String vpName;
  final String campusDirectorName;
  final String headSwsName;
  final String preparedByTitle;
  final String _vpSurname;

  /// The surname in "Dear VP …": as the Head typed it, else taken from
  /// [vpName] (see [surnameOf]).
  String get vpSurname =>
      _vpSurname.trim().isNotEmpty ? _vpSurname.trim() : surnameOf(vpName);

  static const defaultVpName = 'MARVIN P. PLATA, MAN, RN, RM';
  static const defaultHeadSwsName = 'EMELITA R. RODELAS, RGC';
  static const defaultPreparedByTitle = 'Head, Student Assistantship';

  const EndorsementSignatories({
    this.vpName = defaultVpName,
    this.campusDirectorName = '',
    this.headSwsName = defaultHeadSwsName,
    this.preparedByTitle = defaultPreparedByTitle,
    String vpSurname = '',
  }) : _vpSurname = vpSurname;

  /// A saved field left blank falls back to its default.
  factory EndorsementSignatories.fromJson(Map<String, dynamic> json) {
    String read(String key, String fallback) {
      final value = json[key]?.toString().trim() ?? '';
      return value.isEmpty ? fallback : value;
    }

    return EndorsementSignatories(
      vpName: read('vpName', defaultVpName),
      campusDirectorName: read('campusDirectorName', ''),
      headSwsName: read('headSwsName', defaultHeadSwsName),
      preparedByTitle: read('preparedByTitle', defaultPreparedByTitle),
      vpSurname: read('vpSurname', ''),
    );
  }

  Map<String, dynamic> toJson() => {
    'vpName': vpName,
    'campusDirectorName': campusDirectorName,
    'headSwsName': headSwsName,
    'preparedByTitle': preparedByTitle,
    'vpSurname': vpSurname,
  };

  /// The surname for "Dear VP …": the last word of the name before its
  /// first comma, in title case ("MARVIN P. PLATA, MAN" -> "Plata").
  static String surnameOf(String name) {
    final words = name.split(',').first.trim().split(RegExp(r'\s+'));
    final last = words.isEmpty ? '' : words.last;
    if (last.isEmpty) return '';
    return last[0].toUpperCase() + last.substring(1).toLowerCase();
  }
}

/// One calendar month's worth of a Student Assistant's payroll period, so
/// the 25–40 hour/month rule can still be checked and capped monthly even
/// though the pay period itself spans a whole semester.
class PayrollMonthBreakdown {
  final int month;
  final int year;
  final double hoursWorked;
  final double payableHours;

  const PayrollMonthBreakdown({
    required this.month,
    required this.year,
    required this.hoursWorked,
    required this.payableHours,
  });

  bool get meetsMinimumHours =>
      hoursWorked >= PayrollRecord.minimumMonthlyHours;
  bool get withinMaximumHours =>
      hoursWorked <= PayrollRecord.maximumMonthlyHours;

  factory PayrollMonthBreakdown.fromJson(Map<String, dynamic> json) =>
      PayrollMonthBreakdown(
        month: (json['month'] as num?)?.toInt() ?? 1,
        year: (json['year'] as num?)?.toInt() ?? DateTime.now().year,
        hoursWorked: (json['hoursWorked'] as num?)?.toDouble() ?? 0,
        payableHours: (json['payableHours'] as num?)?.toDouble() ?? 0,
      );

  Map<String, dynamic> toJson() => {
    'month': month,
    'year': year,
    'hoursWorked': hoursWorked,
    'payableHours': payableHours,
  };
}

/// One Student Assistant's payroll line for a full pay period — a semester,
/// not a single month — built by [AppState.buildPayrollPreview] and
/// persisted only once an Admin actually runs [AppState.approvePayroll] for
/// that period.
///
/// Work-schedule/compensation policy: a Student Assistant should work
/// between 25.0 and 40.0 hours per month, paid at a flat rate of ₱25.00 per
/// verified hour actually worked. Since the pay period can span several
/// months, that cap is applied per calendar month (see
/// [PayrollMonthBreakdown]) and the capped monthly amounts are summed for
/// the semester total.
class PayrollRecord {
  static const double ratePerHour = 25.0;
  static const double minimumMonthlyHours = 25.0;
  static const double maximumMonthlyHours = 40.0;

  final String id;
  final String studentId;
  final String studentName;
  final String? saId;
  final String office;
  final String? campus;
  final String? department;
  // ISO 8601 (yyyy-MM-dd) — the pay period's inclusive start/end dates,
  // e.g. a whole semester rather than one calendar month.
  final String periodStart;
  final String periodEnd;
  final String periodLabel;
  final List<PayrollMonthBreakdown> monthlyBreakdown;
  // Whether the System found and could verify DTR (attendance) records for
  // this student in this period at all.
  final bool dtrVerified;
  // Whether the Head has checked every payroll requirement for this period
  // (see [requirements]). Records approved before the Head's checklist
  // existed meant an approved accomplishment report.
  final bool reportVerified;
  // Computed-only preview states, never persisted:
  // 'Ready' — hours worked and every requirement checked.
  // 'Incomplete' — a requirement isn't checked yet, or some of these days
  //   were already paid; the whole period waits for it.
  // 'Excluded' — the Head left them out of this period's payroll.
  // 'No hours' — nothing to pay; doesn't hold the period up.
  // Saved:
  // 'Approved' — an Admin reviewed and approved this amount; recorded in
  // payroll records, but not yet paid out.
  // 'Released' — the Admin released the payout; this is the moment the
  // Student Assistant is notified.
  final String status;
  final String? approvedAt;
  final String? approvedBy;
  final String? releasedAt;
  final String? releasedBy;

  /// Preview only, never saved: pay already approved or released for this
  /// student under another period that shares days with this one. Those
  /// days are paid, so this period can't be approved as it stands.
  final PayrollRecord? overlappingPayroll;

  /// Preview only, never saved: this period's checklist, as the Head has
  /// checked it so far.
  final List<PayrollRequirement> requirements;

  /// Preview only: set when the Head left this student out of the period.
  final PayrollExclusion? exclusion;

  const PayrollRecord({
    required this.id,
    required this.studentId,
    required this.studentName,
    this.saId,
    required this.office,
    this.campus,
    this.department,
    required this.periodStart,
    required this.periodEnd,
    required this.periodLabel,
    this.monthlyBreakdown = const [],
    required this.dtrVerified,
    required this.reportVerified,
    required this.status,
    this.approvedAt,
    this.approvedBy,
    this.releasedAt,
    this.releasedBy,
    this.overlappingPayroll,
    this.requirements = const [],
    this.exclusion,
  });

  /// Whether this row is paid in the period: on its way or already done.
  bool get isPayable =>
      status == 'Ready' || status == 'Approved' || status == 'Released';

  /// The requirements the Head still has to check.
  List<PayrollRequirement> get unchecked =>
      requirements.where((r) => !r.isChecked).toList();

  /// One record per student per pay period, so approving the same period
  /// twice — from two sessions, say — can't pay anyone twice.
  static String idFor(String studentId, String periodStart, String periodEnd) =>
      'payroll_${studentId}_${periodStart}_$periodEnd';

  // Derived from monthlyBreakdown rather than stored separately, so the
  // totals can never drift from the per-month figures they're built from.
  double get hoursWorked =>
      monthlyBreakdown.fold<double>(0, (sum, m) => sum + m.hoursWorked);
  double get payableHours =>
      monthlyBreakdown.fold<double>(0, (sum, m) => sum + m.payableHours);
  double get grossPay => payableHours * ratePerHour;

  PayrollRecord copyWith({
    String? id,
    String? status,
    String? approvedAt,
    String? approvedBy,
    String? releasedAt,
    String? releasedBy,
    bool clearRelease = false,
  }) => PayrollRecord(
    id: id ?? this.id,
    studentId: studentId,
    studentName: studentName,
    saId: saId,
    office: office,
    campus: campus,
    department: department,
    periodStart: periodStart,
    periodEnd: periodEnd,
    periodLabel: periodLabel,
    monthlyBreakdown: monthlyBreakdown,
    dtrVerified: dtrVerified,
    reportVerified: reportVerified,
    status: status ?? this.status,
    approvedAt: approvedAt ?? this.approvedAt,
    approvedBy: approvedBy ?? this.approvedBy,
    releasedAt: clearRelease ? null : releasedAt ?? this.releasedAt,
    releasedBy: clearRelease ? null : releasedBy ?? this.releasedBy,
    overlappingPayroll: overlappingPayroll,
    requirements: requirements,
    exclusion: exclusion,
  );

  factory PayrollRecord.fromJson(Map<String, dynamic> json) => PayrollRecord(
    id: json['_id'] ?? json['id'] ?? '',
    studentId: json['studentId'] ?? '',
    studentName: json['studentName'] ?? '',
    saId: json['saId'],
    office: json['office'] ?? '',
    campus: json['campus'],
    department: json['department'],
    periodStart: json['periodStart'] ?? '',
    periodEnd: json['periodEnd'] ?? '',
    periodLabel: json['periodLabel'] ?? '',
    monthlyBreakdown:
        (json['monthlyBreakdown'] as List<dynamic>?)
            ?.map(
              (m) => PayrollMonthBreakdown.fromJson(m as Map<String, dynamic>),
            )
            .toList() ??
        const [],
    dtrVerified: json['dtrVerified'] == true,
    reportVerified: json['reportVerified'] == true,
    status: json['status'] ?? 'Approved',
    approvedAt: json['approvedAt'],
    approvedBy: json['approvedBy'],
    releasedAt: json['releasedAt'],
    releasedBy: json['releasedBy'],
  );

  Map<String, dynamic> toJson() => {
    'studentId': studentId,
    'studentName': studentName,
    'saId': saId,
    'office': office,
    'campus': campus,
    'department': department,
    'periodStart': periodStart,
    'periodEnd': periodEnd,
    'periodLabel': periodLabel,
    'monthlyBreakdown': monthlyBreakdown.map((m) => m.toJson()).toList(),
    'dtrVerified': dtrVerified,
    'reportVerified': reportVerified,
    'status': status,
    'approvedAt': approvedAt,
    'approvedBy': approvedBy,
    'releasedAt': releasedAt,
    'releasedBy': releasedBy,
  }..removeWhere((_, v) => v == null);
}
