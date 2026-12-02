import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:projectsais/models/app_state.dart';
import 'package:projectsais/models/models.dart';
import 'package:projectsais/screens/dashboard/dashboard_screen.dart';
import 'package:projectsais/theme/app_theme.dart';
import 'package:projectsais/widgets/dashboard_widgets.dart';

User _user(String role) => User(
  id: 'u_1',
  name: 'Juan dela Cruz',
  email: 'juan@marsu.edu.ph',
  role: role,
  department: 'College of Information and Computing Sciences',
  campus: 'Boac Campus',
);

void main() {
  Future<void> pumpDashboard(
    WidgetTester tester,
    String role,
    Size size, {
    List<User>? users,
    List<AttendanceRecord>? attendance,
    List<Student>? students,
    List<Map<String, dynamic>>? archives,
    List<PayrollCheck>? checks,
    List<PayrollRecord>? payments,
    List<Office>? offices,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<AppState>(
        create: (_) {
          final state = AppState()..currentUser = _user(role);
          if (offices != null) state.offices = offices;
          if (users != null) state.users = users;
          if (attendance != null) state.attendance = attendance;
          if (students != null) state.students = students;
          if (archives != null) state.academicYearArchives = archives;
          if (checks != null) state.payrollChecks = checks;
          if (payments != null) state.payrollRecords = payments;
          return state;
        },
        child: MaterialApp(
          theme: AppTheme.theme,
          home: const Scaffold(body: DashboardScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Every breakpoint the dashboards switch on, plus the extremes.
  const widths = [
    320.0,
    379.0,
    380.0,
    480.0,
    640.0,
    767.0,
    768.0,
    1024.0,
    1440.0,
    1920.0,
  ];

  const roles = ['Head', 'Admin', 'Supervisor', 'Student Assistant'];

  for (final role in roles) {
    group('$role dashboard', () {
      for (final width in widths) {
        testWidgets('lays out without overflow at ${width.toInt()}px', (
          tester,
        ) async {
          await pumpDashboard(tester, role, Size(width, 1800));
          expect(tester.takeException(), isNull);
          // Four headline numbers, however they are arranged. The Student
          // Assistant has three: duty status lives in the Today card.
          expect(
            find.byType(DashboardStatTile),
            findsNWidgets(role == 'Student Assistant' ? 3 : 4),
          );
        });
      }

      testWidgets('leads with a heading and a stat row', (tester) async {
        await pumpDashboard(tester, role, const Size(1440, 1800));
        expect(find.byType(DashboardHeading), findsOneWidget);
        expect(find.byType(DashboardStatRow), findsOneWidget);
      });
    });
  }

  group('stat row', () {
    testWidgets('is one column on the narrowest phones, four when wide', (
      tester,
    ) async {
      double tileWidth(WidgetTester tester) => tester
          .widgetList<SizedBox>(
            find.descendant(
              of: find.byType(DashboardStatRow),
              matching: find.byType(SizedBox),
            ),
          )
          .first
          .width!;

      await pumpDashboard(tester, 'Head', const Size(320, 1800));
      final narrow = tileWidth(tester);

      await pumpDashboard(tester, 'Head', const Size(1440, 1800));
      final wide = tileWidth(tester);

      // One column fills the row; four columns take about a quarter each.
      expect(narrow, greaterThan(250));
      expect(wide, lessThan(narrow * 1.6));
    });
  });

  group('Student Assistant My Office card', () {
    // _user's id and name: the assistant these offices list.
    Office office({
      String id = 'o1',
      String name = 'Registrar',
      String code = 'REG',
      List<String> headIds = const ['h1'],
      List<String> headNames = const ['Maria Santos'],
      List<String> assistantIds = const ['u_1'],
      List<String> assistantNames = const ['Juan dela Cruz'],
      bool isActive = true,
    }) => Office(
      id: id,
      name: name,
      code: code,
      headIds: headIds,
      headNames: headNames,
      assistantIds: assistantIds,
      assistantNames: assistantNames,
      isActive: isActive,
    );

    testWidgets('names the office, its code and its supervisor', (
      tester,
    ) async {
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1000, 1800),
        offices: [office()],
      );

      expect(find.text('My Office'), findsOneWidget);
      expect(find.text('Registrar'), findsOneWidget);
      expect(find.text('REG'), findsOneWidget);
      expect(find.textContaining('Supervisor: Maria Santos'), findsOneWidget);
      expect(find.textContaining('not placed'), findsNothing);
    });

    testWidgets('lists every office, with padded blank names left out', (
      tester,
    ) async {
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1000, 1800),
        offices: [
          office(headIds: ['a', 'b'], headNames: ['', 'Maria Santos']),
          office(
            id: 'o2',
            name: 'Library',
            code: '',
            headIds: ['x'],
            headNames: [],
          ),
        ],
      );

      expect(find.text('Registrar'), findsOneWidget);
      expect(find.text('Library'), findsOneWidget);
      expect(find.textContaining('Supervisor: Maria Santos'), findsOneWidget);
      expect(find.text('No supervisor assigned yet'), findsOneWidget);
    });

    testWidgets('explains an assistant with no office yet', (tester) async {
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1000, 1800),
        offices: [
          office(assistantIds: ['someone_else'], assistantNames: ['']),
        ],
      );

      expect(find.text('My Office'), findsOneWidget);
      expect(
        find.textContaining('not placed in an office yet'),
        findsOneWidget,
      );
      expect(find.text('Registrar'), findsNothing);
    });

    testWidgets('says so when the only office is inactive', (tester) async {
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1000, 1800),
        offices: [office(isActive: false)],
      );

      expect(
        find.textContaining('Registrar) is currently inactive'),
        findsOneWidget,
      );
      expect(find.textContaining('not placed'), findsNothing);
    });

    testWidgets('a name-only placement still counts', (tester) async {
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1000, 1800),
        offices: [
          office(assistantIds: [''], assistantNames: ['Juan dela Cruz']),
        ],
      );
      expect(find.text('Registrar'), findsOneWidget);
    });

    testWidgets('a different account id does not count, even by name', (
      tester,
    ) async {
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1000, 1800),
        offices: [
          office(assistantIds: ['other'], assistantNames: ['Juan dela Cruz']),
        ],
      );
      expect(find.text('Registrar'), findsNothing);
      expect(find.textContaining('not placed'), findsOneWidget);
    });

    for (final width in [320.0, 380.0]) {
      testWidgets('fits long names at ${width.toInt()}px', (tester) async {
        await pumpDashboard(
          tester,
          'Student Assistant',
          Size(width, 2600),
          offices: [
            office(
              name: 'Office of the University Library and Information Services',
              headIds: ['a', 'b'],
              headNames: [
                'Maria Concepcion Santos-Villanueva',
                'Jose Protacio Rizal Mercado y Alonso',
              ],
            ),
          ],
        );
        expect(tester.takeException(), isNull);
        expect(find.text('My Office'), findsOneWidget);
      });
    }

    for (final role in ['Head', 'Admin', 'Supervisor']) {
      testWidgets('is not on the $role dashboard', (tester) async {
        await pumpDashboard(
          tester,
          role,
          const Size(1000, 1800),
          offices: [office()],
        );
        expect(find.text('My Office'), findsNothing);
      });
    }
  });

  group('Student Assistant My Pay card', () {
    final today = _philippineNow();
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
    AttendanceRecord verified(String id, double hours) => AttendanceRecord(
      id: id,
      studentName: 'Juan dela Cruz',
      studentId: 'u_1',
      date: '${months[today.month - 1]} ${today.day}, ${today.year}',
      timeIn: '8:00 AM',
      timeOut: '11:00 AM',
      totalHours: hours,
    );

    testWidgets('shows the month against the 25-hour minimum', (tester) async {
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1440, 2400),
        attendance: [verified('a', 10), verified('b', 4.5)],
      );
      expect(find.text('My Pay'), findsOneWidget);
      expect(
        find.text('14.5 of 25 hours verified · 10.5 to go'),
        findsOneWidget,
      );
      // Nothing checked yet.
      expect(find.text('Not checked yet'), findsNWidgets(4));
      // The amount those hours come to (UAT: "may also show the amount").
      expect(find.text('Estimated pay so far: ₱362.50'), findsOneWidget);
      expect(
        find.textContaining('14.50 hours × ₱25.00 an hour.'),
        findsOneWidget,
      );
    });

    testWidgets('adds up the semester so far, each month capped at 40', (
      tester,
    ) async {
      AttendanceRecord on(String id, String date, double hours) =>
          AttendanceRecord(
            id: id,
            studentName: 'Juan dela Cruz',
            studentId: 'u_1',
            date: date,
            timeIn: '8:00 AM',
            timeOut: '11:00 AM',
            totalHours: hours,
          );
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1440, 2400),
        attendance: [
          on('s1', 'Sep 10, 2026', 30),
          on('s2', 'Sep 11, 2026', 15),
          on('o1', 'Oct 8, 2026', 5),
          // Before the semester: not counted.
          on('j1', 'Jul 20, 2026', 8),
        ],
      );
      // September counts 40 of 45, October 5.
      expect(find.text('This semester so far: ₱1125.00'), findsOneWidget);
      expect(
        find.textContaining('45.00 hours in the 1st Semester, AY 2026-2027'),
        findsOneWidget,
      );
    });

    testWidgets('estimates pay for at most 40 hours a month', (tester) async {
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1440, 2400),
        attendance: [verified('a', 30), verified('b', 15)],
      );
      expect(find.text('Estimated pay so far: ₱1000.00'), findsOneWidget);
      expect(
        find.textContaining('40.00 of 45.00 hours counted × ₱25.00 an hour.'),
        findsOneWidget,
      );
    });

    testWidgets('counts exactly 40 hours in full', (tester) async {
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1440, 2400),
        attendance: [verified('a', 25), verified('b', 15)],
      );
      expect(find.text('Estimated pay so far: ₱1000.00'), findsOneWidget);
      expect(
        find.textContaining('40.00 hours × ₱25.00 an hour.'),
        findsOneWidget,
      );
    });

    testWidgets('shows hours the server saved in minutes so the sum adds up', (
      tester,
    ) async {
      // 3 h 25 m is saved as 205 / 60 hours.
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1440, 2400),
        attendance: [verified('a', 205 / 60)],
      );
      expect(find.text('Estimated pay so far: ₱85.42'), findsOneWidget);
      expect(
        find.textContaining('3.42 hours × ₱25.00 an hour.'),
        findsOneWidget,
      );
    });

    testWidgets('estimates pay for hours archived with their year, as payroll '
        'pays them', (tester) async {
      final archived = AttendanceRecord(
        id: 'old',
        studentName: 'Juan dela Cruz',
        studentId: 'u_1',
        date: verified('x', 0).date,
        timeIn: '1:00 PM',
        timeOut: '3:00 PM',
        totalHours: 2,
        isArchived: true,
        archivedAcademicYear: '2025-2026',
      );
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1440, 2400),
        attendance: [verified('a', 10), archived],
      );
      // The hours line leaves archived records out, like other totals.
      expect(
        find.text('10.0 of 25 hours verified · 15.0 to go'),
        findsOneWidget,
      );
      expect(find.text('Estimated pay so far: ₱300.00'), findsOneWidget);
    });

    testWidgets('gives no estimate once this month is in an approved payroll', (
      tester,
    ) async {
      String iso(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1440, 2400),
        attendance: [verified('a', 10)],
        payments: [
          PayrollRecord(
            id: 'p1',
            studentId: 'u_1',
            studentName: 'Juan dela Cruz',
            office: 'Library',
            periodStart: iso(DateTime(today.year, today.month, 1)),
            periodEnd: iso(DateTime(today.year, today.month + 1, 0)),
            periodLabel: 'This month',
            monthlyBreakdown: [
              PayrollMonthBreakdown(
                month: today.month,
                year: today.year,
                hoursWorked: 10,
                payableHours: 10,
              ),
            ],
            dtrVerified: true,
            reportVerified: true,
            status: 'Approved',
          ),
        ],
      );
      expect(find.textContaining('Estimated pay so far'), findsNothing);
      expect(
        find.text('Approved, being released: This month · ₱250.00'),
        findsOneWidget,
      );
    });

    testWidgets('gives no estimate when the Head left them out of the term', (
      tester,
    ) async {
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1440, 2400),
        attendance: [verified('a', 10)],
        checks: const [
          PayrollCheck(
            studentId: 'u_1',
            exclusions: {
              '1st Semester, AY 2026-2027': PayrollExclusion(
                reason: 'Resigned',
                by: 'Hana Head',
                at: '2026-10-01T09:00:00.000',
              ),
            },
          ),
        ],
      );
      expect(find.textContaining('Estimated pay so far'), findsNothing);
      expect(
        find.textContaining('left you out of this term\'s payroll'),
        findsOneWidget,
      );
    });

    testWidgets('says what the Head checked and returned, and why', (
      tester,
    ) async {
      const mark = PayrollCheckMark(
        status: PayrollCheckMark.checked,
        by: 'Hana Head',
        at: '2026-10-01T09:00:00.000',
      );
      const returned = PayrollCheckMark(
        status: PayrollCheckMark.returned,
        note: 'The scan is blurry',
        by: 'Hana Head',
        at: '2026-10-02T09:00:00.000',
      );
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1440, 2400),
        checks: const [
          PayrollCheck(
            studentId: 'u_1',
            items: {
              PayrollRequirement.requirementsKey: mark,
              PayrollRequirement.endorsementKey: returned,
            },
          ),
          // Someone else's is never shown.
          PayrollCheck(
            studentId: 'u_2',
            items: {PayrollRequirement.endorsementKey: mark},
          ),
        ],
      );
      expect(find.text('Checked'), findsOneWidget);
      expect(find.text('Returned'), findsOneWidget);
      expect(find.text('Reason: The scan is blurry'), findsOneWidget);
    });

    testWidgets('a contract checked for an earlier term does not count', (
      tester,
    ) async {
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1440, 2400),
        checks: const [
          PayrollCheck(
            studentId: 'u_1',
            items: {
              'contract|1st Semester, AY 1999-2000': PayrollCheckMark(
                status: PayrollCheckMark.checked,
                by: 'Hana Head',
                at: '2000-01-01T00:00:00.000',
              ),
            },
          ),
        ],
      );
      expect(find.text('Checked'), findsNothing);
      expect(find.text('Not checked yet'), findsNWidgets(4));
    });

    testWidgets('shows the latest released pay', (tester) async {
      await pumpDashboard(
        tester,
        'Student Assistant',
        const Size(1440, 2400),
        payments: [
          PayrollRecord(
            id: 'p1',
            studentId: 'u_1',
            studentName: 'Juan dela Cruz',
            office: 'Library',
            periodStart: '2026-08-01',
            periodEnd: '2026-08-31',
            periodLabel: 'August 2026',
            monthlyBreakdown: const [
              PayrollMonthBreakdown(
                month: 8,
                year: 2026,
                hoursWorked: 30,
                payableHours: 30,
              ),
            ],
            dtrVerified: true,
            reportVerified: true,
            status: 'Released',
            releasedAt: 'Sep 5, 2026',
          ),
        ],
      );
      expect(
        find.text('Last pay: August 2026 · ₱750.00, released Sep 5, 2026'),
        findsOneWidget,
      );
    });
  });

  group('Student Assistant Today card', () {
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
    String dateOf(DateTime d) => '${months[d.month - 1]} ${d.day}, ${d.year}';
    String clockOf(DateTime d) {
      final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
      final minute = d.minute.toString().padLeft(2, '0');
      return '$hour:$minute ${d.hour < 12 ? 'AM' : 'PM'}';
    }

    AttendanceRecord record(
      String id,
      DateTime day, {
      String timeIn = '8:00 AM',
      String? timeOut = '11:00 AM',
      double? hours = 3,
      bool isInvalid = false,
    }) => AttendanceRecord(
      id: id,
      studentName: 'Juan dela Cruz',
      studentId: 'u_1',
      date: dateOf(day),
      timeIn: timeIn,
      timeOut: timeOut,
      totalHours: hours,
      isInvalid: isInvalid,
    );

    Future<void> pumpStudent(
      WidgetTester tester,
      List<AttendanceRecord> attendance,
    ) => pumpDashboard(
      tester,
      'Student Assistant',
      const Size(1440, 1800),
      attendance: attendance,
    );

    testWidgets('shows an empty week against the cap', (tester) async {
      await pumpStudent(tester, const []);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Not on duty'), findsOneWidget);
      expect(find.text('0 of 20 hours'), findsOneWidget);
      expect(find.text('20 hours left · resets Monday'), findsOneWidget);
    });

    testWidgets('counts this week only, and leaves out voided sessions', (
      tester,
    ) async {
      final today = _philippineNow();
      await pumpStudent(tester, [
        record('a', today, hours: 6.5),
        record('b', today.subtract(const Duration(days: 8)), hours: 4),
        record('c', today, hours: 2, isInvalid: true),
      ]);
      expect(find.text('6.5 of 20 hours'), findsOneWidget);
      expect(find.text('13.5 hours left · resets Monday'), findsOneWidget);
      expect(find.text('6.5 hours credited today'), findsOneWidget);
      expect(
        find.text(
          'You missed a time-out today, so that session didn\'t count.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('shows who is on duty and since when', (tester) async {
      final now = _philippineNow();
      final timeIn = clockOf(now);
      await pumpStudent(tester, [
        record('open', now, timeIn: timeIn, timeOut: null, hours: null),
      ]);
      expect(find.textContaining('On duty'), findsOneWidget);
      expect(find.text('Timed in at $timeIn'), findsOneWidget);
      expect(
        find.text('Your current session is added when you time out.'),
        findsOneWidget,
      );
    });

    testWidgets('says when the weekly limit is reached', (tester) async {
      await pumpStudent(tester, [record('a', _philippineNow(), hours: 20)]);
      expect(find.text('Limit reached · resets Monday'), findsOneWidget);
      expect(
        find.text('You\'ve reached this week\'s 20-hour limit.'),
        findsOneWidget,
      );
    });

    testWidgets('lets three stat tiles share the row', (tester) async {
      double tileWidth() => tester
          .widgetList<SizedBox>(
            find.descendant(
              of: find.byType(DashboardStatRow),
              matching: find.byType(SizedBox),
            ),
          )
          .first
          .width!;

      await pumpDashboard(tester, 'Head', const Size(1440, 1800));
      final four = tileWidth();
      // Unmount first, or the provider keeps the Head's state.
      await tester.pumpWidget(const SizedBox());
      await pumpStudent(tester, const []);
      final three = tileWidth();
      expect(three, greaterThan(four * 1.25));
    });

    testWidgets('lets a lone last tile span the row on phones', (tester) async {
      await pumpDashboard(tester, 'Student Assistant', const Size(390, 1800));
      final row = tester.widget<Wrap>(
        find.descendant(
          of: find.byType(DashboardStatRow),
          matching: find.byType(Wrap),
        ),
      );
      final widths = [
        for (final tile in row.children) (tile as SizedBox).width,
      ];
      // Two columns: two half-width tiles, then one across the whole row.
      expect(widths[2], greaterThan(widths[0]! * 1.9));
    });
  });

  group('Supervisor dashboard', () {
    testWidgets('keeps quick actions on phones', (tester) async {
      // They used to be dropped below 768px, leaving phone users with no way
      // to reach them from the dashboard.
      await pumpDashboard(tester, 'Supervisor', const Size(390, 1800));
      expect(find.text('Quick Actions'), findsOneWidget);

      await pumpDashboard(tester, 'Supervisor', const Size(1440, 1800));
      expect(find.text('Quick Actions'), findsOneWidget);
    });
  });

  group('Admin role breakdown', () {
    testWidgets('shows each role with its count and share', (tester) async {
      await pumpDashboard(
        tester,
        'Admin',
        const Size(1440, 1800),
        users: [
          _user('Admin'),
          _user('Head'),
          _user('Supervisor'),
          _user('Supervisor'),
          _user('Student Assistant'),
        ],
      );

      expect(find.text('Role Breakdown'), findsOneWidget);
      // Scoped to the card: "Heads" and "Supervisors" are also stat labels.
      for (final role in ['Heads', 'Supervisors', 'Student Assistants']) {
        expect(
          find.descendant(
            of: find.byType(DashboardSectionCard),
            matching: find.text(role),
          ),
          findsOneWidget,
          reason: 'missing $role in the breakdown',
        );
      }
      // Counts are direct-labelled, so identity never rests on colour.
      // Shares are of the staffed roles (1 head + 2 supervisors + 1 SA),
      // not of the 5 accounts: the admin is not one of them.
      expect(find.text('50%'), findsOneWidget);
      expect(find.text('25%'), findsNWidgets(2));
      expect(find.text('4 of 5 accounts are staffed roles'), findsOneWidget);
    });

    testWidgets('draws a stacked bar with a segment per role', (tester) async {
      // Asserting on text alone missed this twice: the bar was laid out at
      // zero size and drew nothing while every label still read correctly.
      await pumpDashboard(
        tester,
        'Admin',
        const Size(1440, 1800),
        users: [
          _user('Head'),
          _user('Supervisor'),
          _user('Supervisor'),
          _user('Student Assistant'),
        ],
      );

      final segments = find.descendant(
        of: find.byType(DashboardSectionCard),
        matching: find.byType(ColoredBox),
      );
      expect(segments, findsNWidgets(3));

      var widest = 0.0;
      for (var i = 0; i < 3; i++) {
        final size = tester.getSize(segments.at(i));
        expect(size.height, 10, reason: 'segment $i has no height');
        expect(size.width, greaterThan(0), reason: 'segment $i has no width');
        widest = size.width > widest ? size.width : widest;
      }
      // The two-supervisor slice is wider than the one-head slice.
      expect(tester.getSize(segments.at(1)).width, widest);
    });

    testWidgets('says so when there are no accounts', (tester) async {
      await pumpDashboard(
        tester,
        'Admin',
        const Size(1440, 1800),
        users: const [],
      );
      expect(find.text('No active accounts yet'), findsOneWidget);
    });
  });

  group('Head campus charts', () {
    Student sa(String id, String campus) => Student(
      id: id,
      name: 'SA $id',
      email: '$id@marsu.edu.ph',
      department: 'College of Information and Computing Sciences',
      campus: campus,
    );
    final roster = [
      sa('a', 'Boac Campus'),
      sa('b', 'Boac Campus'),
      sa('c', 'Boac Campus'),
      sa('d', 'Gasan Campus'),
    ];

    test('enrollment history keeps closed years that saved a headcount', () {
      final state = AppState()
        ..currentUser = _user('Head')
        ..academicYear = '2027-2028'
        ..students = roster
        ..academicYearArchives = [
          // Left over from an undone move to a later year.
          {
            'academicYear': '2028-2029',
            'headcountByCampus': {'Boac Campus': 9},
          },
          {
            'academicYear': '2026-2027',
            'headcountByCampus': {'Boac Campus': 5, 'Gasan Campus': 2},
          },
          // Closed before headcounts were saved.
          {'academicYear': '2025-2026'},
        ];

      final history = state.enrollmentHistory;
      expect(
        [for (final y in history) y.academicYear],
        ['2026-2027', '2027-2028'],
      );
      expect(history.first.byCampus, {'Boac Campus': 5, 'Gasan Campus': 2});
      // The current year is counted live, every campus included.
      expect(history.last.byCampus['Boac Campus'], 3);
      expect(history.last.byCampus['Gasan Campus'], 1);
      expect(history.last.byCampus['Mogpog Campus'], 0);
    });

    testWidgets('compares campuses as lollipops', (tester) async {
      await pumpDashboard(
        tester,
        'Head',
        const Size(1440, 1800),
        students: roster,
      );
      expect(find.text('Enrollment by Campus'), findsOneWidget);
      expect(find.text('4 total'), findsOneWidget);
      expect(find.byTooltip('Boac: 3 student assistants'), findsOneWidget);
      expect(find.byTooltip('Gasan: 1 student assistant'), findsOneWidget);
      expect(find.byTooltip('Mogpog: 0 student assistants'), findsOneWidget);
    });

    testWidgets('puts a lone year on a timeline of upcoming years', (
      tester,
    ) async {
      await pumpDashboard(
        tester,
        'Head',
        const Size(1440, 1800),
        students: roster,
      );
      await tester.tap(find.text('Boac').first);
      await tester.pumpAndSettle();

      expect(find.text('Multi-Year Growth'), findsOneWidget);
      expect(find.text('3 enrolled  •  AY 2026-2027'), findsOneWidget);
      expect(
        find.byTooltip('AY 2026-2027: 3 student assistants'),
        findsOneWidget,
      );
      // The next two years are on the axis, marked as not yet recorded.
      expect(find.text('2027-2028'), findsOneWidget);
      expect(find.text('2028-2029'), findsOneWidget);
      expect(find.text('upcoming'), findsNWidgets(2));
      expect(find.byTooltip(RegExp('2027-2028')), findsNothing);
    });

    testWidgets('draws the trend once a past year is recorded', (tester) async {
      await pumpDashboard(
        tester,
        'Head',
        const Size(1440, 1800),
        students: roster,
        archives: [
          {
            'academicYear': '2025-2026',
            'headcountByCampus': {'Boac Campus': 1},
          },
        ],
      );
      await tester.tap(find.text('Boac').first);
      await tester.pumpAndSettle();

      expect(find.text('+2 from AY 2025-2026'), findsOneWidget);
      expect(find.text('2025-2026'), findsOneWidget);
      expect(find.text('2026-2027'), findsOneWidget);
      // Padded to three years with the one after the current year.
      expect(find.text('2027-2028'), findsOneWidget);
      expect(find.text('upcoming'), findsOneWidget);
      expect(
        find.byTooltip('AY 2025-2026: 1 student assistant'),
        findsOneWidget,
      );
      expect(
        find.byTooltip('AY 2026-2027: 3 student assistants'),
        findsOneWidget,
      );
    });

    for (final width in const [320.0, 390.0, 768.0, 1440.0]) {
      testWidgets('lay out without overflow at ${width.toInt()}px', (
        tester,
      ) async {
        await pumpDashboard(
          tester,
          'Head',
          Size(width, 2400),
          students: roster,
          archives: [
            for (final (year, count) in const [
              ('2020-2021', 30),
              ('2021-2022', 12),
              ('2022-2023', 0),
              ('2023-2024', 7),
              ('2024-2025', 125),
              ('2025-2026', 1),
            ])
              {
                'academicYear': year,
                'headcountByCampus': {'Boac Campus': count},
              },
          ],
        );
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Boac').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text('Gasan').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('chart palette', () {
    test('is assigned by position and never cycled', () {
      // A fourth category must fold into "Other" rather than reuse slot 1.
      expect(ChartPalette.categorical.length, 3);
      expect(ChartPalette.categorical.toSet().length, 3);
    });
  });
}

/// The wall clock in the Philippines, which is how the app names "today"
/// whatever zone the tests run in (CI runs in UTC).
DateTime _philippineNow() =>
    DateTime.now().toUtc().add(const Duration(hours: 8));
