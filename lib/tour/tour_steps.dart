/// The steps of the first-time tour, per role.
///
/// The tour never changes page: it stays on the page a person lands on and
/// points at things that are always there (the sidebar, the header, the
/// dashboard's cards). On a phone the staff sidebar is a drawer that isn't
/// built until it's opened, so there the pages are explained in one step
/// that points at the menu button instead.
library;

/// Where each thing the tour can point at is registered (see `TourTarget`).
abstract final class TourIds {
  /// A sidebar item (a phone's bottom item, for a Student), by page id.
  static String nav(String pageId) => 'nav:$pageId';

  static const bell = 'header:bell';
  static const help = 'header:help';
  static const menu = 'header:menu';
  static const today = 'dash:today';
  static const stats = 'dash:stats';
}

class TourStep {
  const TourStep({required this.title, required this.body, this.target});

  final String title;
  final String body;

  /// What to point at; null shows the step in the middle of the screen.
  final String? target;
}

const _skipNote = 'You can skip this any time.';

const _helpStep = TourStep(
  title: 'Need this again?',
  body: 'Tap the question mark any time to see the tour again.',
  target: TourIds.help,
);

/// The tour for [role], for a phone ([isPhone]: under 900 px wide, the
/// shells' own limit) or a computer.
List<TourStep> tourStepsFor(String role, {required bool isPhone}) {
  switch (role) {
    case 'Admin':
      return [
        const TourStep(
          title: 'Welcome to SAIS',
          body:
              'You manage the system: accounts, departments, programs, '
              'payroll and the school year. A short look around follows. '
              '$_skipNote',
        ),
        const TourStep(
          title: 'The numbers at a glance',
          body: 'Accounts, Heads, Supervisors and departments, counted live.',
          target: TourIds.stats,
        ),
        if (isPhone)
          const TourStep(
            title: 'Your pages',
            body:
                'Open the menu for Accounts (create accounts and change '
                'roles), Settings (the academic year), Payroll and Backups. '
                'To see this tour again, tap Take the tour at the bottom of '
                'the menu.',
            target: TourIds.menu,
          )
        else ...[
          TourStep(
            title: 'Accounts',
            body:
                'Create accounts for Heads and Supervisors, change roles and '
                'archive accounts.',
            target: TourIds.nav('accounts'),
          ),
          TourStep(
            title: 'Settings',
            body:
                'Set the academic year here. Starting the next year is also '
                'done on this page.',
            target: TourIds.nav('settings'),
          ),
          TourStep(
            title: 'Payroll',
            body:
                'Approve and release payroll once the Head has checked every '
                "assistant's requirements.",
            target: TourIds.nav('payroll'),
          ),
          _helpStep,
        ],
      ];
    case 'Head':
      return [
        const TourStep(
          title: 'Welcome to SAIS',
          body:
              'You run the Student Assistantship: hiring, screening, '
              'offices and payroll requirements. A short look around '
              'follows. $_skipNote',
        ),
        const TourStep(
          title: 'The numbers at a glance',
          body:
              'Student Assistants, who is on duty today and what is waiting '
              'for you.',
          target: TourIds.stats,
        ),
        if (isPhone)
          const TourStep(
            title: 'Your pages',
            body:
                'Open the menu for Announcements (hiring calls), '
                'Applications, Offices, Students and Payroll Requirements. '
                'To see this tour again, tap Take the tour at the bottom of '
                'the menu.',
            target: TourIds.menu,
          )
        else ...[
          TourStep(
            title: 'Announcements',
            body:
                'Post a hiring call here. Students can apply only through '
                'the newest one.',
            target: TourIds.nav('announcements_admin'),
          ),
          TourStep(
            title: 'Applications',
            body:
                "Check each applicant's documents and school ID, then send "
                'them to screening.',
            target: TourIds.nav('applications'),
          ),
          TourStep(
            title: 'Payroll Requirements',
            body:
                "Check every assistant's requirements here. Payroll can be "
                'approved only when all of them are in order.',
            target: TourIds.nav('payroll_requirements'),
          ),
        ],
        const TourStep(
          title: 'Notifications',
          body: 'New applications, reports and requests show up here.',
          target: TourIds.bell,
        ),
        if (!isPhone) _helpStep,
      ];
    case 'Supervisor':
      return [
        const TourStep(
          title: 'Welcome to SAIS',
          body:
              'You supervise the Student Assistants in your office. A short '
              'look around follows. $_skipNote',
        ),
        const TourStep(
          title: 'Your office at a glance',
          body:
              'Your assistants, who is on duty and what is waiting for your '
              'approval.',
          target: TourIds.stats,
        ),
        if (isPhone)
          const TourStep(
            title: 'Your pages',
            body:
                'Open the menu for Attendance (your office QR code), Tasks '
                '(approve completed work) and Reports. To see this tour '
                'again, tap Take the tour at the bottom of the menu.',
            target: TourIds.menu,
          )
        else ...[
          TourStep(
            title: 'Attendance',
            body:
                'Show your office QR code here so assistants can clock in '
                'and out. You can also record attendance by hand.',
            target: TourIds.nav('attendance'),
          ),
          TourStep(
            title: 'Tasks',
            body:
                'Give tasks to your assistants and approve them when they '
                'are completed.',
            target: TourIds.nav('tasks'),
          ),
        ],
        const TourStep(
          title: 'Notifications',
          body: 'Completed tasks, reports and updates show up here.',
          target: TourIds.bell,
        ),
        if (!isPhone) _helpStep,
      ];
    case 'Student Assistant':
      return [
        const TourStep(
          title: 'Welcome to SAIS',
          body:
              'You are a Student Assistant. A short look around shows where '
              'things are. $_skipNote',
        ),
        const TourStep(
          title: 'Today',
          body:
              'Whether you are on duty, your hours so far, and when your '
              'session ends.',
          target: TourIds.today,
        ),
        if (isPhone)
          const TourStep(
            title: 'Your pages',
            body:
                'Open the menu for Attendance (scan your office QR code to '
                'clock in and out), Tasks, Reports and Schedule. To see this '
                'tour again, tap Take the tour at the bottom of the menu.',
            target: TourIds.menu,
          )
        else ...[
          TourStep(
            title: 'Attendance',
            body:
                'Scan your office QR code here to clock in and out. Clock '
                'out before your session ends, or it will not count.',
            target: TourIds.nav('attendance'),
          ),
          TourStep(
            title: 'Tasks',
            body:
                'Your tasks live here. Mark one Completed and your '
                'supervisor approves it.',
            target: TourIds.nav('tasks'),
          ),
        ],
        const TourStep(
          title: 'Notifications',
          body:
              'Reminders and updates show up here. You can turn on phone '
              'notifications on that page.',
          target: TourIds.bell,
        ),
        if (!isPhone) _helpStep,
      ];
    default:
      // Student (and anything unknown).
      return [
        const TourStep(
          title: 'Welcome to SAIS',
          body:
              'This is where you apply to become a Student Assistant and '
              'follow your application. $_skipNote',
        ),
        TourStep(
          title: 'Apply',
          body:
              'When the Head opens applications, apply here. You can apply '
              'once a school year.',
          target: TourIds.nav('announcements'),
        ),
        TourStep(
          title: 'Notifications',
          body:
              'Updates on your application show up here, such as being sent '
              'to screening.',
          target: TourIds.nav('notifications'),
        ),
        TourStep(
          title: 'Profile',
          body: isPhone
              ? 'Keep your details up to date. To see this tour again, tap '
                    'Take the tour on this page.'
              : 'Keep your details up to date.',
          target: TourIds.nav('profile'),
        ),
        if (!isPhone) _helpStep,
      ];
  }
}

/// Every id the steps for [role] point at (for tests and checks).
Set<String> tourTargetsFor(String role, {required bool isPhone}) => {
  for (final step in tourStepsFor(role, isPhone: isPhone))
    if (step.target != null) step.target!,
};
