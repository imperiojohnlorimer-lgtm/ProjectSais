import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_state.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../widgets/shared_widgets.dart';
import './dashboard/dashboard_screen.dart';
import './students/students_screen.dart';
import './attendance/attendance_screen.dart';
import './attendance/head_attendance_screen.dart';
import './tasks/tasks_screen.dart';
import './reports/reports_screen.dart';
import './accounts/accounts_screen.dart';
import './accounts/applicant_screening_screen.dart';
import './accounts/rehiring_screen.dart';
import './accounts/admin_announcements_screen.dart';
import './accounts/create_department_screen.dart';
import './accounts/programs_screen.dart';
import './accounts/payroll_screen.dart';
import './accounts/payroll_requirements_screen.dart';
import './accounts/skills_screen.dart';
import './my_office/my_office_screen.dart';
import './profile/profile_screen.dart';
import './settings/academic_year_archive_screen.dart';
import './settings/academic_year_settings_screen.dart';
import './backups/backups_screen.dart';
import './accounts/offices_screen.dart';
import './calendar/calendar_screen.dart';
import './student_portal/announcements_screen.dart';
import './accounts/admin_notifications_screen.dart';
import './accounts/head_forwards_screen.dart';
import './accounts/staff_requests_screen.dart';
import './accounts/schedule_requests_screen.dart';
import './accounts/student_documents_screen.dart';
import './student_portal/sp_notifications_screen.dart';
import '../widgets/backup_health_banner.dart';
import '../widgets/staff_request_banner.dart';
import '../widgets/load_problem_banner.dart';
import '../widgets/offline_banner.dart';
import '../tour/tour_host.dart';
import '../tour/tour_steps.dart';
import '../tour/tour_targets.dart';
import './pay/my_pay_screen.dart';
import './supervisor/sv_announcements_screen.dart';
import './supervisor/performance_evaluation_screen.dart';
import './supervisor/dtr_accomplishment_report_screen.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  /// The pages [role] may open (AppRoutes gives each a web address from its
  /// label): those in its sidebar, and for the Admin and the Head the
  /// Academic Year page, which opens from a notification, the Head's
  /// banner or the Admin's Settings.
  static List<({String id, String label})> pagesFor(String role) => [
    for (final item in _AppShellState._filteredNav(role))
      (id: item.id, label: item.label),
    if (role == 'Admin' || role == 'Head')
      (id: AppState.academicYearTab, label: 'Academic Year'),
  ];

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  StreamSubscription<AppNotification>? _clockOutReminderSub;
  StreamSubscription<String>? _problemSub;

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _clockOutReminderSub = state.clockOutReminderAlerts.listen(
      _showClockOutReminder,
    );
    _problemSub = state.problemNotices.listen(_showProblem);
  }

  @override
  void dispose() {
    _clockOutReminderSub?.cancel();
    _problemSub?.cancel();
    super.dispose();
  }

  /// Something that failed in the background (a notification that couldn't
  /// be saved): shown in red, since the person who acted is the only one
  /// who can put it right.
  void _showProblem(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppTheme.red500,
        duration: const Duration(seconds: 10),
        showCloseIcon: true,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  /// A clock-out reminder sent while the app is open pops up on screen too,
  /// not only in the notifications list. So does a test notification that
  /// arrives while SAIS is showing, which needs no way onward.
  void _showClockOutReminder(AppNotification reminder) {
    if (!mounted) return;
    final state = context.read<AppState>();
    final isReminder = reminder.id.startsWith('clockout_');
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isReminder
                  ? Icons.alarm_rounded
                  : Icons.notifications_active_rounded,
              color: AppTheme.amber500,
              size: 22,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    reminder.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    reminder.message,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: AppTheme.slate200,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: AppTheme.slate900,
        duration: const Duration(seconds: 20),
        showCloseIcon: true,
        closeIconColor: AppTheme.slate300,
        action: isReminder
            ? SnackBarAction(
                label: 'Open Attendance',
                textColor: AppTheme.amber500,
                onPressed: () {
                  state.markNotificationRead(reminder.id);
                  state.setTab('attendance');
                },
              )
            : null,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  static const _navItems = [
    (
      id: 'dashboard',
      label: 'Dashboard',
      icon: Icons.dashboard_outlined,
      activeIcon: Icons.dashboard,
    ),
    (
      id: 'profile',
      label: 'Profile',
      icon: Icons.person_outline,
      activeIcon: Icons.person,
    ),
    (
      id: 'my_office',
      label: 'My Office',
      icon: Icons.apartment_outlined,
      activeIcon: Icons.apartment,
      roles: ['Student Assistant'],
    ),
    (
      id: 'accounts',
      label: 'Accounts',
      icon: Icons.manage_accounts_outlined,
      activeIcon: Icons.manage_accounts,
      roles: ['Admin'],
    ),
    (
      id: 'departments',
      label: 'Departments',
      icon: Icons.business_outlined,
      activeIcon: Icons.business,
      roles: ['Admin'],
    ),
    (
      id: 'programs',
      label: 'Programs',
      icon: Icons.school_outlined,
      activeIcon: Icons.school,
      roles: ['Admin'],
    ),
    (
      id: 'payroll',
      label: 'Payroll',
      icon: Icons.payments_outlined,
      activeIcon: Icons.payments,
      roles: ['Admin'],
    ),
    (
      id: 'skills',
      label: 'Skills',
      icon: Icons.stars_outlined,
      activeIcon: Icons.stars,
      roles: ['Head'],
    ),
    (
      id: 'backups',
      label: 'Backups',
      icon: Icons.backup_outlined,
      activeIcon: Icons.backup,
      roles: ['Admin'],
    ),
    (
      id: 'settings',
      label: 'Settings',
      icon: Icons.settings_outlined,
      activeIcon: Icons.settings,
      roles: ['Admin'],
    ),
    (
      id: 'offices',
      label: 'Offices',
      icon: Icons.account_balance_outlined,
      activeIcon: Icons.account_balance,
      roles: ['Head'],
    ),
    (
      id: 'announcements_admin',
      label: 'Announcements',
      icon: Icons.campaign_outlined,
      activeIcon: Icons.campaign,
      roles: ['Head'],
    ),
    (
      id: 'applications',
      label: 'Applications',
      icon: Icons.assignment_outlined,
      activeIcon: Icons.assignment,
      roles: ['Head'],
    ),
    (
      id: 'rehiring',
      label: 'Rehiring',
      icon: Icons.autorenew_outlined,
      activeIcon: Icons.autorenew,
      roles: ['Head'],
    ),
    (
      id: 'students',
      label: 'Students',
      icon: Icons.people_outline,
      activeIcon: Icons.people,
      roles: ['Head', 'Supervisor'],
    ),
    (
      id: 'calendar',
      label: 'Schedule',
      icon: Icons.calendar_today_outlined,
      activeIcon: Icons.calendar_today,
      roles: ['Head', 'Supervisor', 'Student Assistant'],
    ),
    (
      id: 'tasks',
      label: 'Tasks',
      icon: Icons.task_alt_outlined,
      activeIcon: Icons.task_alt,
      roles: ['Head', 'Supervisor', 'Student Assistant'],
    ),
    (
      id: 'attendance',
      label: 'Attendance',
      icon: Icons.access_time_outlined,
      activeIcon: Icons.access_time_filled,
      roles: ['Head', 'Supervisor', 'Student Assistant'],
    ),
    (
      id: 'my_pay',
      label: 'My Pay',
      icon: Icons.payments_outlined,
      activeIcon: Icons.payments,
      roles: ['Student Assistant'],
    ),
    (
      id: 'reports',
      label: 'Reports',
      icon: Icons.description_outlined,
      activeIcon: Icons.description,
      roles: ['Supervisor', 'Student Assistant'],
    ),
    (
      id: 'performance_evaluation',
      label: 'Performance Evaluation',
      icon: Icons.fact_check_outlined,
      activeIcon: Icons.fact_check,
      roles: ['Supervisor'],
    ),
    (
      id: 'dtr_accomplishment_report',
      label: 'DTR/Accomplishment Report',
      icon: Icons.description_outlined,
      activeIcon: Icons.description,
      // Supervisors make them; the Head gets them in Sent to Head.
      roles: ['Supervisor'],
    ),
    // Announcements & Notifications: separate supervisor submission flow.
    (
      id: 'announcements',
      label: 'Announcements',
      icon: Icons.campaign_outlined,
      activeIcon: Icons.campaign,
      roles: ['Student Assistant'],
    ),
    (
      id: 'sv_announcements',
      label: 'Request Student Assistant',
      icon: Icons.campaign_outlined,
      activeIcon: Icons.campaign,
      roles: ['Supervisor'],
    ),
    (
      id: 'staff_requests',
      label: 'Staff Requests',
      icon: Icons.how_to_reg_outlined,
      activeIcon: Icons.how_to_reg,
      roles: ['Head'],
    ),
    (
      id: 'schedule_requests',
      label: 'Schedule Requests',
      icon: Icons.edit_calendar_outlined,
      activeIcon: Icons.edit_calendar,
      roles: ['Head'],
    ),
    (
      id: 'head_forwards',
      label: 'Sent to Head',
      icon: Icons.forward_to_inbox_outlined,
      activeIcon: Icons.forward_to_inbox,
      roles: ['Head'],
    ),
    (
      id: 'student_documents',
      label: 'Student Documents',
      icon: Icons.folder_shared_outlined,
      activeIcon: Icons.folder_shared,
      roles: ['Head'],
    ),
    (
      id: 'payroll_requirements',
      label: 'Payroll Requirements',
      icon: Icons.rule_folder_outlined,
      activeIcon: Icons.rule_folder,
      roles: ['Head'],
    ),
    (
      id: 'admin_notifications',
      label: 'Notifications',
      icon: Icons.notifications_outlined,
      activeIcon: Icons.notifications,
      roles: ['Head'],
    ),
    (
      id: 'sa_notifications',
      label: 'Notifications',
      icon: Icons.notifications_outlined,
      activeIcon: Icons.notifications,
      roles: ['Student Assistant', 'Supervisor'],
    ),
  ];

  static List<({String id, String label, IconData icon, IconData activeIcon})>
  _filteredNav(String role) {
    final result =
        <({String id, String label, IconData icon, IconData activeIcon})>[];

    for (final item in _navItems) {
      final dynamic itemDynamic = item;
      try {
        // Try to access roles if they exist
        final roles = itemDynamic.roles as List<String>?;
        if (roles != null && !roles.contains(role)) {
          continue;
        }
      } catch (_) {
        // No roles field, item is available for all roles
      }

      result.add((
        id: itemDynamic.id as String,
        label: itemDynamic.label as String,
        icon: itemDynamic.icon as IconData,
        activeIcon: itemDynamic.activeIcon as IconData,
      ));
    }

    return result;
  }

  Widget _buildBody(String tab) {
    switch (tab) {
      case 'dashboard':
        return const DashboardScreen();
      case 'profile':
        return const ProfileScreen();
      case 'my_office':
        return const MyOfficeScreen();
      case 'accounts':
        return const AccountsScreen();
      case 'departments':
        return const CreateDepartmentScreen();
      case 'programs':
        return const ProgramsScreen();
      case 'payroll':
        return const PayrollScreen();
      case 'skills':
        return const SkillsScreen();
      case 'offices':
        return const OfficesScreen();
      case 'settings':
        return const AcademicYearSettingsScreen();
      case 'backups':
        return const BackupsScreen();
      case 'announcements_admin':
        return const AdminAnnouncementsScreen();
      // One page for applications and their screening; the old Applicant
      // Screening tab opens it too.
      case 'applications':
      case 'applicant_screening':
        return const ApplicantScreeningScreen();
      case 'rehiring':
        return const RehiringScreen();
      case 'students':
        return const StudentsScreen();
      case 'calendar':
        return const CalendarScreen();
      case 'tasks':
        return const TasksScreen();
      // The Head sees a summary of everyone's attendance, with no QR code;
      // every other role keeps the attendance page as it was.
      case 'attendance':
        return context.read<AppState>().role == 'Head'
            ? const HeadAttendanceScreen()
            : const AttendanceScreen();
      case 'my_pay':
        return const MyPayScreen();
      case 'reports':
        return const ReportsScreen();
      case 'performance_evaluation':
        return const PerformanceEvaluationScreen();
      case 'dtr_accomplishment_report':
        return const DtrAccomplishmentReportScreen();
      case 'announcements':
        return const AnnouncementsScreen();
      case 'sv_announcements':
        return const SvAnnouncementsScreen();
      case 'sa_notifications':
        return const SpNotificationsScreen();
      case 'admin_notifications':
        return const AdminNotificationsScreen();
      case 'staff_requests':
        return const StaffRequestsScreen();
      case 'schedule_requests':
        return const ScheduleRequestsScreen();
      case 'head_forwards':
        return const HeadForwardsScreen();
      case 'student_documents':
        return const StudentDocumentsScreen();
      case 'payroll_requirements':
        return const PayrollRequirementsScreen();
      case AppState.academicYearTab:
        return const AcademicYearArchiveScreen();
      default:
        return const DashboardScreen();
    }
  }

  String _tabTitle(String tab) {
    switch (tab) {
      case 'dashboard':
        return 'Dashboard';
      case 'profile':
        return 'Profile';
      case 'my_office':
        return 'My Office';
      case 'accounts':
        return 'Accounts';
      case 'applications':
      case 'applicant_screening':
        return 'Applications & Screening';
      case 'rehiring':
        return 'Rehiring';
      case 'departments':
        return 'Departments';
      case 'programs':
        return 'Programs';
      case 'payroll':
        return 'Payroll';
      case 'offices':
        return 'Offices';
      case 'settings':
        return 'Settings';
      case 'backups':
        return 'Backups';
      case 'students':
        return 'Students';
      case 'calendar':
        return 'Schedule';
      case 'tasks':
        return 'Tasks';
      case 'attendance':
        return 'Attendance';
      case 'my_pay':
        return 'My Pay';
      case 'reports':
        return 'Reports';
      case 'performance_evaluation':
        return 'Performance Evaluation';
      case 'announcements':
      case 'announcements_admin':
        return 'Announcements';
      case 'skills':
        return 'Skills';
      case 'dtr_accomplishment_report':
        return 'DTR/Accomplishment Report';
      case 'sv_announcements':
        return 'Request Student Assistant';
      case 'sa_notifications':
        return 'Notifications';
      case 'admin_notifications':
        return 'Notifications';
      case 'staff_requests':
        return 'Staff Requests';
      case 'schedule_requests':
        return 'Schedule Requests';
      case 'head_forwards':
        return 'Sent to Head';
      case 'student_documents':
        return 'Student Documents';
      case 'payroll_requirements':
        return 'Payroll Requirements';
      case AppState.academicYearTab:
        return 'Academic Year';
      default:
        return 'SAIS';
    }
  }

  /// "AY 2026-27 · 1st Sem", or in full "Academic Year 2026-2027 · 1st
  /// Semester" — the semester decides payroll periods and when rehire
  /// decisions apply, so everyone should see which one is current.
  Widget _academicYearBadge(
    String academicYear,
    String semester, {
    bool compact = false,
  }) {
    final yearParts = academicYear.split('-');
    final compactYear = yearParts.length == 2 && yearParts.last.length == 4
        ? 'AY ${yearParts.first}-${yearParts.last.substring(2)}'
        : 'AY $academicYear';
    final label = compact
        ? '$compactYear · ${semester.replaceAll('Semester', 'Sem')}'
        : 'Academic Year $academicYear · $semester';
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 7 : 9,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: AppTheme.maroon.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: const BoxDecoration(
              color: AppTheme.maroon,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: compact ? 9 : 11,
                fontWeight: FontWeight.w600,
                color: AppTheme.maroon,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// How many days ahead the Admin is reminded to start the next year.
  static const _yearEndReminderDays = 14;

  /// Reminds the Admin to start the next academic year. Records are filed
  /// under the year in the settings, so any made after it ends land in a
  /// year that has already been archived.
  Widget _yearEndBanner(AppState state, {required bool onSettings}) {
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
    final days = state.daysUntilAcademicYearEnds;
    final ended = days < 0;
    final end = state.academicYearEnd;
    final endLabel = '${months[end.month - 1]} ${end.day}';
    final year = state.academicYear;
    final nextYear = RehireRecord.shiftAcademicYear(year, 1);
    final when = days == 0
        ? 'today'
        : days == 1
        ? 'tomorrow'
        : 'in $days days';
    final message = ended
        ? 'AY $year ended on $endLabel. New records are still being filed '
              'under it until you start AY $nextYear.'
        : 'AY $year ends $when ($endLabel). Start AY $nextYear by then so '
              'new records are filed under the new year.';
    final color = ended ? AppTheme.red500 : AppTheme.amber500;
    final isMobile = MediaQuery.of(context).size.width < 900;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(isMobile ? 16 : 32, 8, isMobile ? 8 : 24, 8),
      decoration: BoxDecoration(
        color: ended ? AppTheme.red50 : AppTheme.amber50,
        border: Border(bottom: BorderSide(color: color.withValues(alpha: 0.3))),
      ),
      child: Row(
        children: [
          Icon(
            ended ? Icons.error_outline : Icons.event_outlined,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, color: AppTheme.slate700),
            ),
          ),
          if (!onSettings) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: () => context.read<AppState>().setTab('settings'),
              child: const Text('Open Settings'),
            ),
          ],
        ],
      ),
    );
  }

  /// Tells the Head an academic year is about to be archived — from
  /// [AppState.archiveNoticeDays] before its end date until its records
  /// have been copied in — with a preview of what will be saved.
  Widget _archiveBanner(AppState state) {
    final pending = state.pendingArchive;
    final String year;
    final String message;
    if (pending != null) {
      year = pending.year;
      message =
          'AY $year will be archived after '
          '${AppState.monthDayTime(pending.dueAt)}. Preview what will be '
          'saved and finish anything still open.';
    } else {
      year = state.academicYear;
      final days = state.daysUntilAcademicYearEnds;
      final end = AppState.monthDay(state.academicYearEnd);
      message = days < 0
          ? 'AY $year ended on $end, and its records will be archived soon. '
                'Preview what will be saved and finish anything still open.'
          : 'AY $year ends ${AppState.daysAwayLabel(days)} ($end), and its '
                'records will be archived after that. Preview what will be '
                'saved and finish anything still open.';
    }
    final isMobile = MediaQuery.of(context).size.width < 900;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(isMobile ? 16 : 32, 8, isMobile ? 8 : 24, 8),
      decoration: BoxDecoration(
        color: AppTheme.amber50,
        border: Border(
          bottom: BorderSide(color: AppTheme.amber500.withValues(alpha: 0.3)),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.inventory_2_outlined,
            size: 18,
            color: AppTheme.amber500,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, color: AppTheme.slate700),
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => state.openAcademicYear(year),
            child: const Text('Preview'),
          ),
        ],
      ),
    );
  }

  void _showLogoutConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Confirm Logout'),
          content: const Text('Are you sure you want to log out?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                final messenger = ScaffoldMessenger.of(context);
                await runWithBusy(
                  context,
                  context.read<AppState>().signOut,
                  message: 'Signing out…',
                );
                messenger.showSnackBar(
                  SnackBar(
                    content: const Text(
                      'You have been logged out successfully.',
                    ),
                    backgroundColor: AppTheme.blue500,
                    duration: const Duration(seconds: 2),
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    margin: const EdgeInsets.all(16),
                  ),
                );
              },
              child: const Text('Logout', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // The shell only redraws when something it shows changes (the header,
    // the sidebar, the banners), not on every snapshot of the data the
    // pages show: each page watches its own. Anything read from [state]
    // below must be in this list, or it would go stale.
    context.select<AppState, Object>(
      (s) => (
        s.currentUser,
        s.role,
        s.activeTab,
        s.academicYearOpenedFrom,
        s.academicYearShown,
        s.academicYear,
        s.academicSemester,
        s.academicYearEnd,
        s.daysUntilAcademicYearEnds,
        s.academicYearEndingSoon,
        s.pendingArchive,
        s.unreadNotificationCount,
        _navCount(s, 'schedule_requests'),
      ),
    );
    final state = context.read<AppState>();
    final role = state.role;
    final nav = _filteredNav(role);
    final activeTab = state.activeTab;
    final onAcademicYear = activeTab == AppState.academicYearTab;
    // The Academic Year page isn't in the sidebar; the page it was opened
    // from stays highlighted.
    final highlighted = onAcademicYear
        ? state.academicYearOpenedFrom ?? ''
        : activeTab;
    final archiveNoticeYear = role != 'Head'
        ? null
        : state.pendingArchive?.year ??
              (state.academicYearEndingSoon ? state.academicYear : null);
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 900;
    final isCompact = screenWidth < 480;

    // Notification bell is shown for Head, Student Assistants, and Supervisors.
    final showNotificationBell =
        role == 'Head' || role == 'Student Assistant' || role == 'Supervisor';

    final scaffold = Scaffold(
      key: _scaffoldKey,
      backgroundColor: AppTheme.slate50,
      drawer: isMobile
          ? _Drawer(nav: nav, activeTab: highlighted, state: state)
          : null,
      body: Row(
        children: [
          // Sidebar - only visible on larger screens
          if (!isMobile)
            SizedBox(
              width: 280,
              child: _Sidebar(nav: nav, activeTab: highlighted, state: state),
            ),
          // Main content area
          Expanded(
            child: Column(
              children: [
                // Top app bar
                Container(
                  // Phones draw the page under the status bar: keep the
                  // header below it (0 on the web and on computers).
                  padding: EdgeInsets.fromLTRB(
                    isMobile ? 16 : 32,
                    (isCompact ? 10 : 12) + MediaQuery.viewPaddingOf(context).top,
                    isMobile ? 16 : 32,
                    isCompact ? 10 : 12,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border(
                      bottom: BorderSide(color: AppTheme.slate200, width: 1),
                    ),
                  ),
                  child: isMobile
                      ? Row(
                          children: [
                            // Hamburger
                            TourTarget(id: TourIds.menu, child: GestureDetector(
                              onTap: () =>
                                  _scaffoldKey.currentState?.openDrawer(),
                              child: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: AppTheme.maroon.withValues(
                                    alpha: 0.08,
                                  ),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppTheme.maroon.withValues(
                                      alpha: 0.15,
                                    ),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.menu_rounded,
                                  color: AppTheme.maroon,
                                  size: 18,
                                ),
                              ),
                            )),
                            const SizedBox(width: 12),
                            // Title. On a phone the year sits under the page
                            // name, so the name gets the whole width; a long
                            // one shrinks a little instead of being cut.
                            Expanded(
                              child: isCompact
                                  ? Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(
                                            _tabTitle(activeTab),
                                            maxLines: 1,
                                            style: const TextStyle(
                                              fontSize: 18,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.maroon,
                                              letterSpacing: -0.3,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        _academicYearBadge(
                                          state.academicYear,
                                          state.academicSemester,
                                          compact: true,
                                        ),
                                      ],
                                    )
                                  : Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            _tabTitle(activeTab),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 20,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.maroon,
                                              letterSpacing: -0.3,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 7),
                                        Flexible(
                                          child: _academicYearBadge(
                                            state.academicYear,
                                            state.academicSemester,
                                            compact: true,
                                          ),
                                        ),
                                      ],
                                    ),
                            ),
                            // Notification bell (Head, SA + Supervisor)
                            if (showNotificationBell)
                              TourTarget(id: TourIds.bell, child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  GestureDetector(
                                    onTap: () =>
                                        context.read<AppState>().setTab(
                                          role == 'Head'
                                              ? 'admin_notifications'
                                              : 'sa_notifications',
                                        ),
                                    child: Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: AppTheme.slate100,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Icon(
                                        Icons.notifications_outlined,
                                        color: AppTheme.maroon,
                                        size: 18,
                                      ),
                                    ),
                                  ),
                                  if (state.unreadNotificationCount > 0)
                                    Positioned(
                                      top: -2,
                                      right: -2,
                                      child: UnreadBadge(
                                        count: state.unreadNotificationCount,
                                      ),
                                    ),
                                ],
                              )),
                            if (showNotificationBell) const SizedBox(width: 6),
                            // Avatar / profile
                            Tooltip(
                              message: 'View Profile',
                              child: GestureDetector(
                                onTap: () =>
                                    context.read<AppState>().setTab('profile'),
                                child: UserAvatar(
                                  avatarUrl: state.currentUser?.avatar,
                                  initials: state.currentUser?.initials ?? '?',
                                  size: 36,
                                ),
                              ),
                            ),
                          ],
                        )
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            if (isMobile)
                              IconButton(
                                tooltip: 'Open menu',
                                icon: const Icon(
                                  Icons.menu,
                                  color: AppTheme.slate700,
                                ),
                                onPressed: () =>
                                    _scaffoldKey.currentState?.openDrawer(),
                              ),
                            Row(
                              children: [
                                ShaderMask(
                                  shaderCallback: (bounds) =>
                                      const LinearGradient(
                                        colors: [
                                          AppTheme.maroon,
                                          AppTheme.maroonDark,
                                        ],
                                      ).createShader(bounds),
                                  child: Text(
                                    _tabTitle(activeTab),
                                    style: const TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                _academicYearBadge(
                                  state.academicYear,
                                  state.academicSemester,
                                ),
                              ],
                            ),
                            const Spacer(),
                            LiveClock(
                              builder: (context, now) {
                                final time = clockText(now);
                                final date =
                                    "${["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][now.month - 1]} ${now.day}";
                                return Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      time,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.maroon,
                                      ),
                                    ),
                                    Text(
                                      date,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.slate500,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(width: 24),
                            if (showNotificationBell)
                              TourTarget(id: TourIds.bell, child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  IconButton(
                                    icon: const Icon(
                                      Icons.notifications_outlined,
                                      color: AppTheme.maroon,
                                    ),
                                    onPressed: () =>
                                        context.read<AppState>().setTab(
                                          role == 'Head'
                                              ? 'admin_notifications'
                                              : 'sa_notifications',
                                        ),
                                    tooltip: 'Notifications',
                                  ),
                                  if (state.unreadNotificationCount > 0)
                                    Positioned(
                                      top: 6,
                                      right: 6,
                                      child: UnreadBadge(
                                        count: state.unreadNotificationCount,
                                      ),
                                    ),
                                ],
                              )),
                            TourTarget(
                              id: TourIds.help,
                              child: IconButton(
                                icon: const Icon(
                                  Icons.help_outline_rounded,
                                  color: AppTheme.slate600,
                                ),
                                onPressed: state.startTour,
                                tooltip: 'Take the tour',
                              ),
                            ),
                            IconButton(
                              icon: UserAvatar(
                                avatarUrl: state.currentUser?.avatar,
                                initials: state.currentUser?.initials ?? '?',
                                size: 28,
                              ),
                              onPressed: () =>
                                  context.read<AppState>().setTab('profile'),
                              tooltip: 'View Profile',
                            ),
                            IconButton(
                              icon: const Icon(
                                Icons.logout,
                                color: AppTheme.slate600,
                              ),
                              onPressed: () => _showLogoutConfirmation(context),
                              tooltip: 'Logout',
                            ),
                            const SizedBox(width: 12),
                          ],
                        ),
                ),
                if (role == 'Admin' &&
                    state.daysUntilAcademicYearEnds <= _yearEndReminderDays)
                  _yearEndBanner(state, onSettings: activeTab == 'settings'),
                // Not over the page it opens, which says the same.
                if (archiveNoticeYear != null &&
                    !(onAcademicYear &&
                        state.academicYearShown == archiveNoticeYear))
                  _archiveBanner(state),
                // Warns the Admin when the weekly backup failed or is late.
                if (role == 'Admin') const BackupHealthBanner(),
                // Tells a Head that staff sign-ups are waiting to be approved.
                if (role == 'Head') const StaffRequestBanner(),
                const LoadProblemBanner(),
                const OfflineBanner(),
                // Main content
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    // AnimatedSwitcher lays children out loose and centred;
                    // without this a screen shorter than the viewport gets
                    // floated to the middle with empty bands above and below.
                    child: SizedBox.expand(
                      key: ValueKey(activeTab),
                      child: BackToTopHost(
                        child: InitialDataGate(child: _buildBody(activeTab)),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    // The tour covers the drawer too, so it wraps the whole Scaffold.
    return TourHost(child: scaffold);
  }
}

class _Sidebar extends StatelessWidget {
  final List<({String id, String label, IconData icon, IconData activeIcon})>
  nav;
  final String activeTab;
  final AppState state;

  const _Sidebar({
    required this.nav,
    required this.activeTab,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.white,
      child: Column(
        children: [
          // Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppTheme.gold400, width: 2),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Logo Container
                    SaisLogo(size: 52),
                    const SizedBox(width: 12),
                    // Branding Text
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'SAIS',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.slate900,
                              letterSpacing: -0.5,
                            ),
                          ),
                          Text(
                            'Student Assistant\nInformation System',
                            style: const TextStyle(
                              fontSize: 9,
                              color: AppTheme.maroon,
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Nav Items
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              child: Column(
                children: nav.map((item) {
                  final isActive = activeTab == item.id;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: TourTarget(id: TourIds.nav(item.id), child: TapTarget(
                      label: _navLabel(
                        item.label,
                        item.id,
                        _navCount(state, item.id),
                      ),
                      selected: isActive,
                      onTap: () {
                        context.read<AppState>().setTab(item.id);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          gradient: isActive
                              ? const LinearGradient(
                                  colors: [
                                    AppTheme.maroon,
                                    AppTheme.maroonDark,
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                )
                              : null,
                          borderRadius: BorderRadius.circular(12),
                          border: Border(
                            left: BorderSide(
                              color: isActive
                                  ? AppTheme.gold400
                                  : Colors.transparent,
                              width: 4,
                            ),
                          ),
                          boxShadow: isActive
                              ? [
                                  BoxShadow(
                                    color: AppTheme.maroon.withValues(
                                      alpha: 0.2,
                                    ),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ]
                              : [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.03),
                                    blurRadius: 4,
                                  ),
                                ],
                        ),
                        child: Row(
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Icon(
                                  isActive ? item.activeIcon : item.icon,
                                  size: 20,
                                  color: isActive
                                      ? Colors.white
                                      : AppTheme.slate700,
                                ),
                                if (_navCount(state, item.id) > 0)
                                  Positioned(
                                    top: -4,
                                    right: -4,
                                    child: UnreadBadge(
                                      count: _navCount(state, item.id),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                item.label,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: isActive
                                      ? Colors.white
                                      : AppTheme.slate700,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )),
                  );
                }).toList(),
              ),
            ),
          ),

          // User card at bottom
          Container(
            margin: const EdgeInsets.all(14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.maroon50, AppTheme.gold50],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.maroon200, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.maroon.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                UserAvatar(
                  avatarUrl: state.currentUser?.avatar,
                  initials: state.currentUser?.initials ?? '?',
                  size: 44,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.currentUser?.name ?? 'User',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: AppTheme.slate900,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        state.role,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                          color: AppTheme.slate500,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Drawer extends StatelessWidget {
  final List<({String id, String label, IconData icon, IconData activeIcon})>
  nav;
  final String activeTab;
  final AppState state;

  const _Drawer({
    required this.nav,
    required this.activeTab,
    required this.state,
  });

  void _showLogoutConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          title: const Text('Confirm Logout'),
          content: const Text('Are you sure you want to log out?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () async {
                Navigator.of(dialogContext).pop();
                Navigator.of(context).pop();
                final messenger = ScaffoldMessenger.of(context);
                await runWithBusy(
                  context,
                  context.read<AppState>().signOut,
                  message: 'Signing out…',
                );
                messenger.showSnackBar(
                  SnackBar(
                    content: const Text(
                      'You have been logged out successfully.',
                    ),
                    backgroundColor: AppTheme.blue500,
                    duration: const Duration(seconds: 2),
                    behavior: SnackBarBehavior.floating,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                    margin: const EdgeInsets.all(16),
                  ),
                );
              },
              child: const Text('Logout', style: TextStyle(color: Colors.red)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Drawer(
      backgroundColor: Colors.white,
      child: Column(
        children: [
          // Header
          Container(
            width: double.infinity,
            padding: EdgeInsets.fromLTRB(
              20,
              math.max(32, MediaQuery.viewPaddingOf(context).top + 12),
              20,
              20,
            ),
            decoration: const BoxDecoration(
              border: Border(
                bottom: BorderSide(color: AppTheme.gold400, width: 2),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    // Logo Container
                    SaisLogo(size: 56),
                    const SizedBox(width: 16),
                    // Branding Text
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'SAIS',
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.slate900,
                              letterSpacing: -0.5,
                            ),
                          ),
                          Text(
                            'Student Assistant\nInformation System',
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppTheme.maroon,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Nav Items
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              child: Column(
                children: nav.map((item) {
                  final isActive = activeTab == item.id;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: TapTarget(
                      label: _navLabel(
                        item.label,
                        item.id,
                        _navCount(state, item.id),
                      ),
                      selected: isActive,
                      onTap: () {
                        context.read<AppState>().setTab(item.id);
                        Navigator.pop(context);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          gradient: isActive
                              ? const LinearGradient(
                                  colors: [
                                    AppTheme.maroon,
                                    AppTheme.maroonDark,
                                  ],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                )
                              : null,
                          borderRadius: BorderRadius.circular(12),
                          border: Border(
                            left: BorderSide(
                              color: isActive
                                  ? AppTheme.gold400
                                  : Colors.transparent,
                              width: 4,
                            ),
                          ),
                          boxShadow: isActive
                              ? [
                                  BoxShadow(
                                    color: AppTheme.maroon.withValues(
                                      alpha: 0.2,
                                    ),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ]
                              : [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.03),
                                    blurRadius: 4,
                                  ),
                                ],
                        ),
                        child: Row(
                          children: [
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Icon(
                                  isActive ? item.activeIcon : item.icon,
                                  size: 20,
                                  color: isActive
                                      ? Colors.white
                                      : AppTheme.slate700,
                                ),
                                if (_navCount(state, item.id) > 0)
                                  Positioned(
                                    top: -4,
                                    right: -4,
                                    child: UnreadBadge(
                                      count: _navCount(state, item.id),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                item.label,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: isActive
                                      ? Colors.white
                                      : AppTheme.slate700,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          // User card at bottom
          Container(
            margin: const EdgeInsets.all(14),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.maroon50, AppTheme.gold50],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.maroon200, width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.maroon.withValues(alpha: 0.08),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                UserAvatar(
                  avatarUrl: state.currentUser?.avatar,
                  initials: state.currentUser?.initials ?? '?',
                  size: 44,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        state.currentUser?.name ?? 'User',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: AppTheme.slate900,
                          letterSpacing: 0.2,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        state.role.toUpperCase(),
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppTheme.maroon,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // The tour again (it points at the menu button, so the drawer shuts).
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Material(
              color: AppTheme.maroon.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () {
                  Navigator.pop(context);
                  state.startTour();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 14,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.maroon.withValues(alpha: 0.2),
                      width: 1.2,
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.help_outline_rounded,
                        size: 17,
                        color: AppTheme.maroon,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Take the tour',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.maroon,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          // Standalone logout button
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Material(
              color: AppTheme.red500.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => _showLogoutConfirmation(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 14,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppTheme.red500.withValues(alpha: 0.25),
                      width: 1.2,
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.logout_rounded,
                        size: 17,
                        color: AppTheme.red500,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Log Out',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.red500,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What a screen reader calls a sidebar item: its label, with the unread
/// count on the notifications item (the badge itself isn't read out).
/// The number a menu item shows on its icon: unread notifications, or the
/// class schedule requests waiting for the Head. Zero shows nothing.
int _navCount(AppState state, String id) => switch (id) {
  'sa_notifications' || 'admin_notifications' => state.unreadNotificationCount,
  'schedule_requests' =>
    state.role == 'Head' ? state.pendingScheduleRequests.length : 0,
  _ => 0,
};

String _navLabel(String label, String id, int count) => count <= 0
    ? label
    : id == 'schedule_requests'
    ? '$label, $count waiting'
    : '$label, $count unread';
