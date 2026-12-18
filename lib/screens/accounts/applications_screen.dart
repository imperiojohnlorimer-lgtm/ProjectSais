import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/app_state.dart';
import '../../documents/document_format.dart';
import '../../models/models.dart';
import '../../services/endorsement_document_service.dart';
import '../../theme/app_snackbar.dart';
import '../../theme/app_theme.dart';
import '../../utils/csv_export.dart';
import '../../utils/philippine_dates.dart';
import '../../utils/save_file.dart';
import '../../widgets/application_form_actions.dart';
import '../../widgets/application_status.dart';
import '../../widgets/class_schedule_summary.dart';
import '../../widgets/document_preview.dart';
import '../../widgets/focus_highlight.dart';
import '../../utils/list_print.dart';
import '../../widgets/export_list_button.dart';
import '../../widgets/shared_widgets.dart';
import '../../widgets/word_copy_menu.dart';

/// The spreadsheet rows for [apps] as listed (filters and order applied).
/// Department and campus come from the applicant's profile and are blank when
/// it isn't loaded; "Matching requests" is how many open Supervisor requests
/// the applicant's skills fit.
@visibleForTesting
List<List<Object?>> applicationsCsvRows(
  AppState state,
  List<Application> apps,
  Map<String, List<SkillMatch>> matches,
) {
  User? profile(Application a) =>
      state.users.where((u) => u.id == a.applicantId).firstOrNull;
  return [
    [
      'Applicant',
      'Status',
      'Applied',
      'Academic year',
      'Department',
      'Campus',
      'Skills',
      'Matching requests',
    ],
    for (final a in apps)
      [
        a.applicantName,
        a.status,
        a.appliedAt.split('T').first,
        a.academicYear ?? '',
        profile(a)?.department ?? '',
        profile(a)?.campus ?? '',
        state.applicantSkills(a).join('; '),
        matches[a.id]?.length ?? 0,
      ],
  ];
}

/// The applicants on the Head's Applications & Screening page
/// ([ApplicantScreeningScreen]). Each applicant's skills are matched
/// against the supervisors' open requests; the match only filters and
/// sorts, so nobody is left out. The Head ticks who goes to screening,
/// rejects an application with a wrong document (the student can apply
/// again), and opens the interview and assessment form from here.
class ApplicationsPanel extends StatefulWidget {
  /// What the page's search box holds: part of a name or a skill.
  final String search;

  /// Opens the interview and assessment form for an application.
  final ValueChanged<Application> onAssess;

  const ApplicationsPanel({
    super.key,
    this.search = '',
    required this.onAssess,
  });

  @override
  State<ApplicationsPanel> createState() => _ApplicationsPanelState();
}

class _ApplicationsPanelState extends State<ApplicationsPanel> {
  static const _statuses = [
    Application.pending,
    Application.forScreening,
    Application.approved,
    Application.waitlisted,
  ];
  String statusFilter = 'All';

  /// The status filter's last choice: the Head's archived applications.
  static const _archived = 'Archived';
  String departmentFilter = 'All';
  String campusFilter = 'All';

  /// [_anyMatch], [_hasMatch], [_noMatch], or the id of one request.
  String _matchFilter = _anyMatch;
  static const _anyMatch = 'All';
  static const _hasMatch = 'Matches a request';
  static const _noMatch = 'No match';

  /// Pending applications ticked to send to screening.
  final _selected = <String>{};
  bool _sending = false;

  /// The application a tapped notification is about: opened and
  /// highlighted (under Archived when it was archived).
  String? _focusId;

  /// The highlight has run: a card shown again later isn't opened again.
  void _focusShown() {
    if (mounted) setState(() => _focusId = null);
  }

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _focusId = state.focusFor('applications');
    if (_focusId != null) {
      final archived = state.currentApplications.any(
        (a) => a.id == _focusId && a.isArchived,
      );
      if (archived) statusFilter = _archived;
      WidgetsBinding.instance.addPostFrameCallback((_) => state.clearFocus());
    }
  }

  User? _applicantFor(AppState state, Application app) {
    for (final user in state.users) {
      if (user.id == app.applicantId) return user;
    }
    return null;
  }

  void _export(
    AppState state,
    List<Application> apps,
    Map<String, List<SkillMatch>> matches,
  ) => saveCsv('applications.csv', applicationsCsvRows(state, apps, matches));

  /// The same list on paper, with the filters in use.
  void _print(
    AppState state,
    List<Application> apps,
    Map<String, List<SkillMatch>> matches,
    Announcement? chosenRequest,
  ) => printList(
    context,
    PrintableList(
      title: 'Applications',
      details: [
        ?filtersLine({
          'Search': widget.search,
          'Status': statusFilter == 'All' ? null : statusFilter,
          'Skill match': chosenRequest != null
              ? chosenRequest.title
              : (_matchFilter == _anyMatch ? null : _matchFilter),
          'Department': departmentFilter == 'All' ? null : departmentFilter,
          'Campus': campusFilter == 'All' ? null : campusFilter,
        }),
      ],
      rows: applicationsCsvRows(state, apps, matches),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    // Archived applications are only listed under "Archived".
    final current = state.currentApplications;
    final liveApps = current.where((a) => !a.isArchived).toList();
    final archivedApps = current.where((a) => a.isArchived).toList();
    final viewingArchived = statusFilter == _archived;
    final allApps = viewingArchived ? archivedApps : liveApps;
    int count(bool Function(Application) test) => liveApps.where(test).length;
    final statusCounts = <String, int>{
      'All': liveApps.length,
      _archived: archivedApps.length,
      Application.pending: count((a) => a.status == Application.pending),
      Application.forScreening: count(
        (a) => a.status == Application.forScreening,
      ),
      Application.approved: count((a) => a.isApproved),
      Application.waitlisted: count((a) => a.status == Application.waitlisted),
      Application.rejected: count((a) => a.status == Application.rejected),
    };
    final pendingApps = statusCounts[Application.pending]!;
    // Rejected is only on applications decided before screening replaced it.
    final statusOptions = [
      'All',
      ..._statuses,
      if (statusCounts[Application.rejected]! > 0) Application.rejected,
      if (archivedApps.isNotEmpty) _archived,
    ];
    if (!statusOptions.contains(statusFilter)) statusFilter = 'All';
    final pickedFraction = allApps.isEmpty
        ? 0.0
        : (allApps.length - pendingApps) / allApps.length;

    final requests = state.openOfficeRequests;
    if (![_anyMatch, _hasMatch, _noMatch].contains(_matchFilter) &&
        !requests.any((r) => r.id == _matchFilter)) {
      _matchFilter = _anyMatch;
    }
    final chosenRequest = requests
        .where((r) => r.id == _matchFilter)
        .firstOrNull;
    final matches = {for (final a in allApps) a.id: state.skillMatchesFor(a)};

    final departmentOptions = [
      'All',
      ...{
        for (final a in allApps)
          if ((_applicantFor(state, a)?.department ?? '').trim().isNotEmpty)
            _applicantFor(state, a)!.department!.trim(),
      }.toList()..sort(),
    ];
    final campusOptions = [
      'All',
      ...{
        for (final a in allApps)
          if ((_applicantFor(state, a)?.campus ?? '').trim().isNotEmpty)
            _applicantFor(state, a)!.campus!.trim(),
      }.toList()..sort(),
    ];
    if (!departmentOptions.contains(departmentFilter)) departmentFilter = 'All';
    if (!campusOptions.contains(campusFilter)) campusFilter = 'All';

    final query = widget.search.trim().toLowerCase();
    final apps = allApps.where((a) {
      if (!viewingArchived &&
          (statusFilter == Application.approved
              ? !a.isApproved
              : statusFilter != 'All' && a.status != statusFilter)) {
        return false;
      }
      if (query.isNotEmpty &&
          !a.applicantName.toLowerCase().contains(query) &&
          !state
              .applicantSkills(a)
              .any((skill) => skill.toLowerCase().contains(query))) {
        return false;
      }
      final applicant = _applicantFor(state, a);
      if (departmentFilter != 'All' &&
          (applicant?.department ?? '').trim() != departmentFilter) {
        return false;
      }
      if (campusFilter != 'All' &&
          (applicant?.campus ?? '').trim() != campusFilter) {
        return false;
      }
      if (_matchFilter == _hasMatch && matches[a.id]!.isEmpty) return false;
      if (_matchFilter == _noMatch && matches[a.id]!.isNotEmpty) return false;
      // A request picked shows who matches it; everyone else is still under
      // All and No match.
      if (chosenRequest != null &&
          !matches[a.id]!.any((m) => m.request.id == chosenRequest.id)) {
        return false;
      }
      return true;
    }).toList();
    // Best match first when matching is what the Head is looking at; a
    // request picked ranks by its own match. Ties keep their order.
    if (_matchFilter != _anyMatch && _matchFilter != _noMatch) {
      int score(Application a) => chosenRequest != null
          ? SkillMatch.of(chosenRequest, state.applicantSkills(a)).count
          : (matches[a.id]!.firstOrNull?.count ?? 0);
      final order = {for (final (i, a) in apps.indexed) a.id: i};
      apps.sort((a, b) {
        final byScore = score(b).compareTo(score(a));
        return byScore != 0 ? byScore : order[a.id]!.compareTo(order[b.id]!);
      });
    }

    // Only Pending applications can be ticked; drop any that moved on.
    _selected.removeWhere(
      (id) =>
          !allApps.any((a) => a.id == id && a.status == Application.pending),
    );
    final pendingShown = [
      for (final a in apps)
        if (a.status == Application.pending) a.id,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _HiringCallStrip(state: state),
        const SizedBox(height: 14),
        if (allApps.isNotEmpty) ...[
          ProgressStrip(
            label: 'Picked for screening or decided',
            icon: Icons.fact_check_rounded,
            progress: pickedFraction,
            trailing: '${allApps.length - pendingApps}/${allApps.length}',
          ),
          const SizedBox(height: 14),
        ],
        // ── Filters ─────────────────────────────────
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.slate200),
            boxShadow: [
              BoxShadow(
                color: AppTheme.slate900.withValues(alpha: 0.03),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              _filterGroup(
                'Status',
                Icons.flag_outlined,
                statusFilter,
                statusOptions,
                (value) => setState(() => statusFilter = value),
                counts: statusCounts,
              ),
              _filterGroup(
                'Skill match',
                Icons.join_inner_rounded,
                chosenRequest == null ? _matchFilter : '',
                const [_anyMatch, _hasMatch, _noMatch],
                (value) => setState(() => _matchFilter = value),
              ),
              _requestFilter(requests, chosenRequest),
              _dropdownFilterGroup(
                'Department',
                Icons.apartment_outlined,
                departmentFilter,
                departmentOptions,
                (value) => setState(() => departmentFilter = value ?? 'All'),
              ),
              _dropdownFilterGroup(
                'Campus',
                Icons.location_city_outlined,
                campusFilter,
                campusOptions,
                (value) => setState(() => campusFilter = value ?? 'All'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Flexible(
              child: StatusGuideLink(
                label: 'What the statuses mean',
                onTap: () =>
                    showApplicationStatusGuide(context, forStudent: false),
              ),
            ),
            const Spacer(),
            ExportListButton(
              onSaveCsv: apps.isEmpty
                  ? null
                  : () => _export(state, apps, matches),
              onPrint: apps.isEmpty
                  ? null
                  : () => _print(state, apps, matches, chosenRequest),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (pendingShown.isNotEmpty) ...[
          _selectionBar(state, pendingShown),
          const SizedBox(height: 8),
        ],
        if (apps.isEmpty && !state.isLoaded('Applications'))
          const LoadingState()
        else if (apps.isEmpty)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 60),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: const BoxDecoration(
                      color: AppTheme.slate100,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.assignment_outlined,
                      size: 36,
                      color: AppTheme.slate300,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    allApps.isEmpty
                        ? 'No applications received yet'
                        : 'No applications match these filters',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.slate500,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          ...apps.map(
            (a) => FocusHighlight(
              key: ValueKey(a.id),
              active: a.id == _focusId,
              onDone: _focusShown,
              // The card's own space above (its folder tab) and below.
              inset: const EdgeInsets.only(top: 22, bottom: 14),
              child: _AdminApplicationCard(
                focused: a.id == _focusId,
                app: a,
                state: state,
                ctx: context,
                matches: matches[a.id]!,
                chosenRequest: chosenRequest,
                onAssess: widget.onAssess,
                selectable: a.status == Application.pending,
                selected: _selected.contains(a.id),
                onSelected: _sending
                    ? null
                    : (value) => setState(
                        () => value
                            ? _selected.add(a.id)
                            : _selected.remove(a.id),
                      ),
              ),
            ),
          ),
      ],
    );
  }

  /// "Request": all, or one open supervisor request to rank applicants by.
  Widget _requestFilter(List<Announcement> requests, Announcement? chosen) {
    String label(Announcement r) {
      final office = r.officeName?.trim() ?? '';
      final skills = r.skills.isEmpty
          ? 'no skills listed'
          : r.skills.join(', ');
      return office.isEmpty
          ? '${r.title} ($skills)'
          : '$office · ${r.title} ($skills)';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.campaign_outlined, size: 13, color: AppTheme.slate400),
            SizedBox(width: 5),
            Text(
              'Office request',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.slate500,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          constraints: const BoxConstraints(minWidth: 160, maxWidth: 360),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: chosen == null ? AppTheme.slate100 : AppTheme.maroon50,
            borderRadius: BorderRadius.circular(10),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: chosen?.id ?? '',
              isDense: true,
              isExpanded: true,
              icon: const Icon(
                Icons.expand_more,
                size: 16,
                color: AppTheme.slate400,
              ),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.slate700,
              ),
              borderRadius: BorderRadius.circular(10),
              items: [
                DropdownMenuItem<String>(
                  value: '',
                  child: Text(
                    requests.isEmpty
                        ? 'No open requests'
                        : 'Any request (${requests.length} open)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                for (final r in requests)
                  DropdownMenuItem<String>(
                    value: r.id,
                    child: Text(label(r), overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (value) => setState(
                () => _matchFilter = value == null || value.isEmpty
                    ? _anyMatch
                    : value,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Tick all / send the ticked Pending applications to screening.
  Widget _selectionBar(AppState state, List<String> pendingShown) {
    final allTicked = pendingShown.every(_selected.contains);
    final count = _selected.length;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
      decoration: BoxDecoration(
        color: count > 0 ? AppTheme.maroon50 : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: count > 0 ? AppTheme.maroon200 : AppTheme.slate200,
        ),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        spacing: 12,
        runSpacing: 6,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value: count == 0 ? false : (allTicked ? true : null),
                tristate: true,
                activeColor: AppTheme.maroon,
                onChanged: _sending
                    ? null
                    : (_) => setState(() {
                        if (allTicked) {
                          _selected.removeAll(pendingShown);
                        } else {
                          _selected.addAll(pendingShown);
                        }
                      }),
              ),
              // Wraps on a phone instead of running past the edge.
              Flexible(
                child: Text(
                  count == 0
                      ? 'Tick the applicants to screen '
                            '(${pendingShown.length} pending shown)'
                      : '$count selected for screening',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.slate700,
                  ),
                ),
              ),
            ],
          ),
          FilledButton.icon(
            onPressed: count == 0 || _sending
                ? null
                : () => _sendSelected(state),
            icon: _sending
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.how_to_reg_outlined, size: 16),
            label: Text(
              _sending
                  ? 'Sending...'
                  : count == 0
                  ? 'Send to Screening'
                  : 'Send $count to Screening',
            ),
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.violet500,
              disabledBackgroundColor: _sending
                  ? AppTheme.violet500.withValues(alpha: 0.7)
                  : null,
              disabledForegroundColor: _sending ? Colors.white : null,
              textStyle: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _sendSelected(AppState state) async {
    // Only applicants whose Student ID was checked against their school ID
    // can go; the rest stay ticked and Pending.
    final picked = _selected.toList();
    final ids = [
      for (final id in picked)
        if (state.applications
                .where((a) => a.id == id)
                .firstOrNull
                ?.isStudentIdChecked ==
            true)
          id,
    ];
    final unchecked = picked.length - ids.length;
    final messenger = ScaffoldMessenger.of(context);
    if (ids.isEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            unchecked == 1
                ? 'Check this applicant\'s Student ID first ("Student ID '
                      'checked" on their card).'
                : 'Check these applicants\' Student IDs first ("Student ID '
                      'checked" on their cards).',
          ),
          backgroundColor: AppTheme.amber500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
      return;
    }
    final confirmed = await showConfirmDialog(
      context,
      title:
          'Send ${ids.length} applicant${ids.length == 1 ? '' : 's'} to '
          'screening?',
      message:
          'They will be told they were selected for screening and will show '
          'in Applicant Screening. Everyone else stays Pending.'
          '${unchecked == 0 ? '' : ' $unchecked ticked applicant${unchecked == 1 ? '' : 's'} '
                    'whose Student ID is not checked yet will stay Pending.'}',
      confirmLabel: 'Send to Screening',
      confirmColor: AppTheme.violet500,
    );
    if (!confirmed || !mounted) return;
    setState(() => _sending = true);
    final sent = await state.sendToScreening(ids);
    if (!mounted) return;
    setState(() {
      _sending = false;
      _selected.removeAll(ids);
    });
    final failed = ids.length - sent;
    final waiting = unchecked == 0
        ? ''
        : ' $unchecked still need${unchecked == 1 ? 's' : ''} the Student ID '
              'check.';
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          failed == 0
              ? '$sent sent to screening.$waiting'
              : '$sent sent to screening; $failed could not be saved. '
                    'Try those again.$waiting',
        ),
        backgroundColor: failed == 0 ? AppTheme.violet500 : AppTheme.amber500,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Widget _filterGroup(
    String label,
    IconData icon,
    String selected,
    List<String> options,
    ValueChanged<String> onChanged, {
    Map<String, int>? counts,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: AppTheme.slate400),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.slate500,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: options.map((option) {
            final active = selected == option;
            return InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => onChanged(option),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: active ? AppTheme.maroon : AppTheme.slate100,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      option,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: active ? Colors.white : AppTheme.slate600,
                      ),
                    ),
                    if (counts != null && (counts[option] ?? 0) > 0) ...[
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: active
                              ? Colors.white.withValues(alpha: 0.25)
                              : AppTheme.maroon.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${counts[option]}',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: active ? Colors.white : AppTheme.maroon,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _dropdownFilterGroup(
    String label,
    IconData icon,
    String selected,
    List<String> options,
    ValueChanged<String?> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: AppTheme.slate400),
            const SizedBox(width: 5),
            Text(
              label,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: AppTheme.slate500,
                letterSpacing: 0.3,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // A long department name is cut short rather than running off a
        // phone.
        Container(
          constraints: const BoxConstraints(minWidth: 160, maxWidth: 300),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppTheme.slate100,
            borderRadius: BorderRadius.circular(10),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: selected,
              isDense: true,
              isExpanded: true,
              icon: const Icon(
                Icons.expand_more,
                size: 16,
                color: AppTheme.slate400,
              ),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.slate700,
              ),
              borderRadius: BorderRadius.circular(10),
              items: options
                  .map(
                    (option) => DropdownMenuItem<String>(
                      value: option,
                      child: Text(option, overflow: TextOverflow.ellipsis),
                    ),
                  )
                  .toList(),
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}

/// "Endorsement Summary": one letter listing every approved Student
/// Assistant, for the VP for Student Affairs and Services.
class EndorsementSummaryButton extends StatelessWidget {
  const EndorsementSummaryButton({super.key});

  @override
  Widget build(BuildContext context) {
    return AsyncButton(
      kind: AsyncButtonKind.outlined,
      onPressed: () {
        final state = context.read<AppState>();
        return _showEndorsementSummaryDialog(
          context,
          state,
          state.applications,
        );
      },
      icon: Icons.picture_as_pdf_outlined,
      iconSize: 15,
      label: 'Endorsement Summary',
      busyLabel: 'Preparing…',
      style: OutlinedButton.styleFrom(
        foregroundColor: AppTheme.maroon,
        side: const BorderSide(color: AppTheme.maroon),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w700,
          fontSize: 13,
        ),
      ),
    );
  }

  User? _applicantFor(AppState state, Application app) {
    for (final user in state.users) {
      if (user.id == app.applicantId) return user;
    }
    return null;
  }

  Announcement? _announcementFor(AppState state, Application app) {
    for (final ann in state.announcements) {
      if (ann.id == app.announcementId) return ann;
    }
    return null;
  }

  /// The office a student is placed in (via the Head's Offices roster). An
  /// older application made to an office's posting falls back to that
  /// office; otherwise it's blank for the Head to fill in, since approved
  /// applicants have no office until they're placed.
  String _assignedOfficeFor(AppState state, Application app, User? applicant) {
    if (applicant != null) {
      final offices = state.officesForUser(applicant);
      if (offices.isNotEmpty) return offices.first.name;
    }
    final ann = _announcementFor(state, app);
    return ann?.isSupervisorRequest == true ? ann!.officeName ?? '' : '';
  }

  /// The supervisors of the office [applicant] is placed in, else the
  /// supervisor whose posting an older application was made to.
  String _supervisorFor(AppState state, Application app, User? applicant) {
    if (applicant != null) {
      final offices = state.officesForUser(applicant);
      if (offices.isNotEmpty) return offices.first.headNames.join(', ');
    }
    final ann = _announcementFor(state, app);
    return ann?.isSupervisorRequest == true ? ann!.postedBy : '';
  }

  Future<void> _showEndorsementSummaryDialog(
    BuildContext context,
    AppState state,
    List<Application> allApps,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    void say(String text, Color color) => messenger.showSnackBar(
      SnackBar(
        content: Text(text),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.all(16),
      ),
    );

    final approved = allApps
        .where((a) => a.status == 'Approved' || a.status == 'Accepted')
        .toList();

    if (approved.isEmpty) {
      say('No approved applicants to endorse yet.', AppTheme.amber500);
      return;
    }

    // Every approved applicant gets a permanent, unique SA ID the first
    // time they're endorsed — assigned automatically (sequential "SA 001",
    // "SA 002", ...), never typed in by hand, and reused on every future
    // endorsement letter once assigned.
    final saIds = <String>[];
    // Applicants whose account isn't there (deleted, or not loaded yet)
    // can't be given an ID, and the letter would print theirs blank: they
    // are left off it, and the Head is told.
    final noProfile = <Application>[];
    try {
      for (final app in approved) {
        final id = (await state.ensureStudentAssistantId(
          app.applicantId,
        ))?.trim();
        if (id == null || id.isEmpty) {
          noProfile.add(app);
        } else {
          saIds.add(id);
        }
      }
    } catch (e) {
      say(
        'Could not prepare the Endorsement Summary: $e. IDs already given '
        'are kept; try again.',
        AppTheme.red500,
      );
      return;
    }
    // The officials the Head named last time (or the defaults).
    final signatories = await state.loadEndorsementSignatories();
    // Left the page while the IDs were being given out: no dialog now.
    if (!context.mounted) return;
    if (noProfile.isNotEmpty) {
      approved.removeWhere(noProfile.contains);
      say(
        'Left off the letter, no account found: '
        '${noProfile.map((a) => a.applicantName).join(', ')}.',
        AppTheme.amber500,
      );
      if (approved.isEmpty) return;
    }

    final today = DateTime.now();
    const months = [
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
    String longDate(DateTime d) => '${months[d.month - 1]} ${d.day}, ${d.year}';
    // The term the new Student Assistants serve: the same dates their
    // contracts and endorsement letters carry.
    final period = state.appointmentPeriod();
    final dateCtrl = TextEditingController(text: longDate(today));
    final semesterCtrl = TextEditingController(text: period.semester);
    final academicYearCtrl = TextEditingController(
      text: period.academicYear.replaceAll('-', '–'),
    );
    final effectivePeriodCtrl = TextEditingController(
      text: '${longDate(period.start)}, to ${longDate(period.end)}',
    );
    final batchLabelCtrl = TextEditingController(text: 'BATCH 1');
    final vpNameCtrl = TextEditingController(text: signatories.vpName);
    final vpSurnameCtrl = TextEditingController(text: signatories.vpSurname);
    // A new VP name brings its surname along, unless the Head typed a
    // different one for the old name.
    var lastVpName = vpNameCtrl.text;
    vpNameCtrl.addListener(() {
      if (vpNameCtrl.text == lastVpName) return;
      if (vpSurnameCtrl.text.trim() ==
          EndorsementSignatories.surnameOf(lastVpName)) {
        vpSurnameCtrl.text = EndorsementSignatories.surnameOf(vpNameCtrl.text);
      }
      lastVpName = vpNameCtrl.text;
    });
    final campusDirectorCtrl = TextEditingController(
      text: signatories.campusDirectorName,
    );
    final headSwsCtrl = TextEditingController(text: signatories.headSwsName);
    final preparedByNameCtrl = TextEditingController(
      text: state.currentUser?.name ?? '',
    );
    final preparedByTitleCtrl = TextEditingController(
      text: signatories.preparedByTitle,
    );

    final officeCtrls = <TextEditingController>[];
    final supervisorCtrls = <TextEditingController>[];
    for (final app in approved) {
      final applicant = _applicantFor(state, app);
      officeCtrls.add(
        TextEditingController(text: _assignedOfficeFor(state, app, applicant)),
      );
      supervisorCtrls.add(
        TextEditingController(text: _supervisorFor(state, app, applicant)),
      );
    }

    // Why the last try failed, shown in the dialog itself: a snackbar
    // would sit behind it.
    String? generateError;

    // The letter's details as filled in, or null (and the reason shown)
    // when something it can't go without is blank.
    EndorsementData? collect(StateSetter setDialog) {
      if (generateError != null) setDialog(() => generateError = null);
      // A letter with a blank addressee or date can't be sent.
      final missing = [
        if (dateCtrl.text.trim().isEmpty) 'Date',
        if (effectivePeriodCtrl.text.trim().isEmpty) 'Effective Period',
        if (vpNameCtrl.text.trim().isEmpty) 'VP Name',
        if (campusDirectorCtrl.text.trim().isEmpty) 'Campus Director Name',
        if (headSwsCtrl.text.trim().isEmpty) 'Head, Student Welfare Services',
        if (preparedByNameCtrl.text.trim().isEmpty) 'Prepared By (Name)',
      ];
      if (missing.isNotEmpty) {
        setDialog(() => generateError = 'Fill in: ${missing.join(', ')}.');
        return null;
      }
      final entries = <EndorsementEntry>[
        for (var i = 0; i < approved.length; i++)
          EndorsementEntry(
            saNumber: saIds[i],
            name: approved[i].applicantName,
            office: officeCtrls[i].text.trim(),
            supervisor: supervisorCtrls[i].text.trim(),
          ),
      ];
      return EndorsementData(
        date: dateCtrl.text.trim(),
        semester: semesterCtrl.text.trim(),
        academicYear: academicYearCtrl.text.trim(),
        effectivePeriod: effectivePeriodCtrl.text.trim(),
        batchLabel: batchLabelCtrl.text.trim(),
        vpName: vpNameCtrl.text.trim(),
        campusDirectorName: campusDirectorCtrl.text.trim(),
        headSwsName: headSwsCtrl.text.trim(),
        preparedByName: preparedByNameCtrl.text.trim(),
        preparedByTitle: preparedByTitleCtrl.text.trim(),
        entries: entries,
        vpSurname: vpSurnameCtrl.text.trim().isNotEmpty
            ? vpSurnameCtrl.text.trim()
            : EndorsementSignatories.surnameOf(vpNameCtrl.text),
      );
    }

    // The Head on the website may take a Word copy of the letter as filled
    // in, to correct something the form itself needs.
    WordCopy? wordCopy(StateSetter setDialog) => state.canUseWordCopies
        ? WordCopy(() async {
            final data = collect(setDialog);
            if (data == null) {
              throw StateError('Fill in the letter first.');
            }
            return const EndorsementDocumentService().generateEndorsement(
              data: data,
              format: DocumentFormat.word,
            );
          }, note: 'Made from the details as filled in')
        : null;

    Future<void> generate(
      BuildContext dialogContext,
      StateSetter setDialog,
    ) async {
      void fail(Object e) {
        final text = 'Could not generate document: $e';
        if (dialogContext.mounted) {
          setDialog(() => generateError = text);
        } else {
          say(text, AppTheme.red500);
        }
      }

      final data = collect(setDialog);
      if (data == null) return;
      try {
        final doc = await const EndorsementDocumentService()
            .generateEndorsement(data: data);
        final bytes = doc.bytes;
        if (bytes == null || bytes.isEmpty) {
          throw Exception('Failed to generate the endorsement document.');
        }

        // The letter is made: remember the names for next time (a failed
        // save doesn't matter here).
        state.saveEndorsementSignatories(
          EndorsementSignatories(
            vpName: vpNameCtrl.text.trim(),
            campusDirectorName: campusDirectorCtrl.text.trim(),
            headSwsName: headSwsCtrl.text.trim(),
            preparedByTitle: preparedByTitleCtrl.text.trim(),
            vpSurname: vpSurnameCtrl.text.trim(),
          ),
        );

        if (!dialogContext.mounted) return;
        final outcome = await saveGeneratedFile(
          dialogContext,
          fileName: doc.fileName,
          bytes: bytes,
        );

        // Closes this dialog only: not whatever is on top if it was
        // dismissed while the file was being made.
        if (dialogContext.mounted &&
            ModalRoute.of(dialogContext)?.isCurrent == true) {
          Navigator.pop(dialogContext);
        }
        if (outcome == SaveOutcome.downloaded) {
          say('Generated ${doc.fileName}', AppTheme.emerald500);
        }
      } catch (e) {
        fail(e);
      }
    }

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialog) => Dialog(
          insetPadding: const EdgeInsets.all(16),
          backgroundColor: Colors.transparent,
          child: Container(
            width: 640,
            constraints: const BoxConstraints(maxHeight: 780),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                LightDialogHeader(
                  icon: Icons.description_outlined,
                  title: 'Generate Endorsement Summary',
                  subtitle:
                      'One letter listing every Approved Student Assistant, '
                      'for the VP for Student Affairs and Services.',
                  onClose: () => Navigator.pop(dialogContext),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 12,
                          runSpacing: 12,
                          children: [
                            _endorsementField('Date', dateCtrl, width: 190),
                            _endorsementField(
                              'Semester',
                              semesterCtrl,
                              width: 150,
                            ),
                            _endorsementField(
                              'Academic Year',
                              academicYearCtrl,
                              width: 150,
                            ),
                            _endorsementField(
                              'Batch Label',
                              batchLabelCtrl,
                              width: 120,
                            ),
                            _endorsementField(
                              'Effective Period (e.g. "January 5, 2026, to April 30, 2026")',
                              effectivePeriodCtrl,
                              width: 600,
                            ),
                            _endorsementField(
                              'VP Name',
                              vpNameCtrl,
                              width: 290,
                            ),
                            _endorsementField(
                              'VP surname in "Dear VP …"',
                              vpSurnameCtrl,
                              width: 290,
                            ),
                            _endorsementField(
                              'Campus Director Name',
                              campusDirectorCtrl,
                              width: 290,
                            ),
                            _endorsementField(
                              'Head, Student Welfare Services',
                              headSwsCtrl,
                              width: 290,
                            ),
                            _endorsementField(
                              'Prepared By (Name)',
                              preparedByNameCtrl,
                              width: 290,
                            ),
                            _endorsementField(
                              'Prepared By (Title)',
                              preparedByTitleCtrl,
                              width: 600,
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Text(
                          'Approved Student Assistants (${approved.length})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.slate500,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        for (var i = 0; i < approved.length; i++)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: AppTheme.slate50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppTheme.slate200),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppTheme.maroon.withValues(
                                          alpha: 0.08,
                                        ),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        saIds[i],
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: AppTheme.maroon,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      approved[i].applicantName,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.slate800,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 10,
                                  runSpacing: 8,
                                  children: [
                                    _endorsementField(
                                      'Office/Department',
                                      officeCtrls[i],
                                      width: 260,
                                    ),
                                    _endorsementField(
                                      'Immediate Supervisor',
                                      supervisorCtrls[i],
                                      width: 260,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: AppTheme.slate100)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (generateError != null) ...[
                        Text(
                          generateError!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.red500,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 50,
                              child: AsyncButton(
                                onPressed: () => generate(dialogContext, setDialog),
                                icon: Icons.download_rounded,
                                label: 'Generate & Download',
                                busyLabel: 'Generating…',
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.maroon,
                                  foregroundColor: Colors.white,
                                  textStyle: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  elevation: 0,
                                ),
                              ),
                            ),
                          ),
                          if (wordCopy(setDialog) case final copy?)
                            WordCopyMenu(copy: copy, color: AppTheme.maroon),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _endorsementField(
    String label,
    TextEditingController controller, {
    required double width,
  }) {
    return SizedBox(
      width: width,
      child: TextField(
        controller: controller,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(fontSize: 11.5, color: AppTheme.slate500),
          isDense: true,
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppTheme.slate200),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppTheme.slate200),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppTheme.maroon, width: 1.5),
          ),
        ),
      ),
    );
  }
}

/// The class schedule sent with an application, beside its file.
class _ClassScheduleSection extends StatefulWidget {
  final ClassScheduleSubmission schedule;
  const _ClassScheduleSection({required this.schedule});

  @override
  State<_ClassScheduleSection> createState() => _ClassScheduleSectionState();
}

class _ClassScheduleSectionState extends State<_ClassScheduleSection> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final schedule = widget.schedule;
    final count = ClassScheduleSummary.grouped(schedule.subjects).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'CLASS SCHEDULE',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: AppTheme.slate500,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '$count ${count == 1 ? 'subject' : 'subjects'}, read from the file. '
          'Compare them with it: approved, they become the student\'s '
          'schedule on the Calendar and in the DTR.',
          style: const TextStyle(fontSize: 12, color: AppTheme.slate600),
        ),
        if (classRuleUnits(schedule.subjects) case final units
            when units.total > 0) ...[
          const SizedBox(height: 4),
          Text(
            units.total > maxApplicationUnits
                ? '${unitsLabel(units.total)} units this term: more than '
                      '$maxApplicationUnits, the most that may apply.'
                : units.missing.isEmpty && units.invalid.isEmpty
                ? '${unitsLabel(units.total)} units this term.'
                : '${unitsLabel(units.total)} units this term, not counting '
                      '${units.missing.length + units.invalid.length} '
                      'subject(s) sent without units.',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: units.total > maxApplicationUnits
                  ? AppTheme.red500
                  : AppTheme.slate700,
            ),
          ),
        ],
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: schedule.filePath.isEmpty
                  ? null
                  : () => showDocumentPreview(
                      context,
                      fileName: schedule.fileName,
                      storagePath: schedule.filePath,
                    ),
              icon: const Icon(Icons.image_outlined, size: 16),
              label: const Text('View file'),
            ),
            OutlinedButton.icon(
              onPressed: () => setState(() => _open = !_open),
              icon: Icon(
                _open ? Icons.expand_less : Icons.expand_more,
                size: 16,
              ),
              label: Text(_open ? 'Hide classes' : 'See classes'),
            ),
          ],
        ),
        if (_open) ...[
          const SizedBox(height: 10),
          ClassScheduleSummary(subjects: schedule.subjects),
        ],
      ],
    );
  }
}

class _AdminApplicationCard extends StatefulWidget {
  final Application app;
  final AppState state;
  final BuildContext ctx;

  /// How the applicant's skills match the open supervisor requests, best
  /// first; empty when they match none.
  final List<SkillMatch> matches;

  /// The request the list is filtered by, whose match is shown instead.
  final Announcement? chosenRequest;

  /// Opens the interview and assessment form for this application.
  final ValueChanged<Application>? onAssess;

  /// Whether the card has a tick box for sending it to screening.
  final bool selectable;
  final bool selected;
  final ValueChanged<bool>? onSelected;

  /// A tapped notification is about it: starts open.
  final bool focused;

  const _AdminApplicationCard({
    required this.app,
    this.focused = false,
    required this.state,
    required this.ctx,
    this.matches = const [],
    this.chosenRequest,
    this.onAssess,
    this.selectable = false,
    this.selected = false,
    this.onSelected,
  });

  @override
  State<_AdminApplicationCard> createState() => _AdminApplicationCardState();
}

class _AdminApplicationCardState extends State<_AdminApplicationCard> {
  Application get app => widget.app;
  AppState get state => widget.state;

  /// The documents other than the school ID photo and filled Application Form,
  /// which each have their own section on the card.
  List<ApplicationDocument> get _otherDocuments => app.submittedDocuments
      .where(
        (d) =>
            !Application.isSchoolIdRequirement(d.requirementName) &&
            !Application.isApplicationFormRequirement(d.requirementName),
      )
      .toList();
  BuildContext get ctx => widget.ctx;

  bool generatingContract = false;
  bool generatingEndorsement = false;

  /// Cards start closed (name, status and date only), so a long list
  /// isn't a wall of details; the Head opens the one they're working on.
  late bool _open = widget.focused;

  void _toggle() => setState(() => _open = !_open);

  /// 'approve', 'reject', 'screen' or 'unscreen' while that change is
  /// saving.
  String? _deciding;

  /// The decision button's icon, or a spinner while that decision saves.
  Widget _decisionIcon(String action, IconData icon, Color spinnerColor) =>
      _deciding == action
      ? SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2, color: spinnerColor),
        )
      : Icon(icon, size: 14);

  @override
  Widget build(BuildContext context) {
    User? applicant;
    for (final user in state.users) {
      if (user.id == app.applicantId) {
        applicant = user;
        break;
      }
    }
    final screening = state.screeningRecords
        .where((r) => r.applicationId == app.id)
        .firstOrNull;
    final offices = applicant == null
        ? const <Office>[]
        : state.officesForUser(applicant);
    final appliedFor =
        app.announcementTitle.isEmpty ||
            app.announcementTitle == Application.generalTitle
        ? 'Applying to be a Student Assistant'
        : app.announcementTitle;

    final statusColor = applicationStatusColor(app.status);
    final statusBg = statusColor.withValues(alpha: 0.1);

    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 14),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Folder tab — colored by status, pokes out above the card
          Positioned(
            top: -20,
            left: 20,
            child: Container(
              height: 26,
              constraints: const BoxConstraints(minWidth: 84),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: statusColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(8),
                  topRight: Radius.circular(8),
                ),
                boxShadow: [
                  BoxShadow(
                    color: statusColor.withValues(alpha: 0.35),
                    blurRadius: 8,
                    offset: const Offset(0, -2),
                  ),
                ],
              ),
              child: Text(
                app.status.toUpperCase(),
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
          // Folder body
          Container(
            margin: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(
              color: widget.selected
                  ? AppTheme.maroon50
                  : app.status == Application.pending
                  ? AppTheme.slate50
                  : Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(2),
                topRight: Radius.circular(14),
                bottomLeft: Radius.circular(14),
                bottomRight: Radius.circular(14),
              ),
              border: Border.all(
                color: widget.selected ? AppTheme.maroon200 : AppTheme.slate200,
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    onTap: _toggle,
                    borderRadius: BorderRadius.circular(10),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (widget.selectable) ...[
                          Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: Checkbox(
                              value: widget.selected,
                              activeColor: AppTheme.maroon,
                              onChanged: widget.onSelected == null
                                  ? null
                                  : (value) =>
                                        widget.onSelected!(value ?? false),
                            ),
                          ),
                          const SizedBox(width: 4),
                        ],
                        // Avatar
                        UserAvatar(
                          avatarUrl: applicant?.avatar,
                          initials:
                              applicant?.initials ??
                              (app.applicantName.isNotEmpty
                                  ? app.applicantName[0].toUpperCase()
                                  : '?'),
                          size: 56,
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                app.applicantName,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.slate900,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                appliedFor,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.slate600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Applied ${app.appliedAt}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppTheme.slate500,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: statusBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            app.status,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: statusColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          onPressed: _toggle,
                          tooltip: _open ? 'Hide details' : 'Show details',
                          visualDensity: VisualDensity.compact,
                          icon: AnimatedRotation(
                            turns: _open ? 0.5 : 0,
                            duration: const Duration(milliseconds: 180),
                            child: const Icon(
                              Icons.expand_more_rounded,
                              color: AppTheme.slate500,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_open) ...[
                    const SizedBox(height: 16),
                    _skillMatchSection(),
                    const SizedBox(height: 16),
                    if (app.skills.isNotEmpty ||
                        applicant != null ||
                        screening != null ||
                        app.remarks?.isNotEmpty == true) ...[
                      const Text(
                        'APPLICATION DETAILS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.slate500,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (app.skills.isNotEmpty) ...[
                        const Text(
                          'Skills / Qualifications',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.slate700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: app.skills
                              .map(
                                (skill) => Chip(
                                  label: Text(skill),
                                  labelStyle: const TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.maroon,
                                  ),
                                  backgroundColor: AppTheme.maroon50,
                                  side: BorderSide(
                                    color: AppTheme.maroon.withValues(
                                      alpha: 0.2,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      if (applicant != null) ...[
                        if (app.skills.isNotEmpty) const SizedBox(height: 8),
                        Wrap(
                          spacing: 20,
                          runSpacing: 6,
                          children: [
                            if (applicant.email.isNotEmpty)
                              _applicationDetail('Email', applicant.email),
                            if (applicant.phone?.isNotEmpty == true)
                              _applicationDetail('Phone', applicant.phone!),
                            if (applicant.department?.isNotEmpty == true)
                              _applicationDetail(
                                'Department',
                                applicant.department!,
                              ),
                            if (applicant.campus?.isNotEmpty == true)
                              _applicationDetail('Campus', applicant.campus!),
                            if (app.isApproved)
                              _applicationDetail(
                                'Office',
                                offices.isEmpty
                                    ? 'Not placed yet'
                                    : offices.map((o) => o.name).join(', '),
                              ),
                            if (app.isApproved &&
                                philippineDayText(applicant.acceptedAt) != null)
                              _applicationDetail(
                                'Accepted',
                                philippineDayText(applicant.acceptedAt)!,
                              ),
                          ],
                        ),
                      ],
                      if (screening != null) ...[
                        const SizedBox(height: 8),
                        _applicationDetail(
                          'Screening score',
                          '${screening.averageScore.toStringAsFixed(1)}/5 · '
                              '${screening.recommendation}',
                        ),
                      ],
                      if (app.remarks?.isNotEmpty == true) ...[
                        const SizedBox(height: 8),
                        _applicationDetail('Remarks', app.remarks!),
                      ],
                      const SizedBox(height: 16),
                    ],
                    // The Student ID next to the photo of the school ID, to
                    // check one against the other before screening.
                    _studentIdSection(applicant),
                    const SizedBox(height: 16),
                    // The filled official Application Form, ready to view or
                    // download.
                    if (app.applicationFormDoc != null ||
                        app.applicationForm != null) ...[
                      _applicationFormSection(),
                      const SizedBox(height: 16),
                    ],
                    // The class schedule: the classes read from the file,
                    // to compare with it. They become the student's schedule
                    // when the application is approved.
                    if (app.classSchedule != null) ...[
                      _ClassScheduleSection(schedule: app.classSchedule!),
                      const SizedBox(height: 16),
                    ],
                    // Documents
                    if (_otherDocuments.isNotEmpty) ...[
                      const Text(
                        'SUBMITTED DOCUMENTS',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.slate500,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ..._otherDocuments.asMap().entries.map((e) {
                        final index = e.key;
                        final doc = e.value;
                        return Padding(
                          padding: EdgeInsets.only(
                            bottom: index < _otherDocuments.length - 1 ? 10 : 0,
                          ),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AppTheme.emerald500,
                                width: 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.check_circle,
                                  color: AppTheme.emerald500,
                                  size: 18,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // What it was uploaded as, so a wrong
                                      // file is easy to spot.
                                      if (doc.requirementName.trim().isNotEmpty)
                                        Text(
                                          RequirementSpec.parse(
                                            doc.requirementName,
                                          ).label,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppTheme.slate500,
                                          ),
                                        ),
                                      Text(
                                        doc.fileName,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: AppTheme.slate900,
                                        ),
                                      ),
                                      if (doc.fileSize != null)
                                        Text(
                                          '${doc.fileSize!.toStringAsFixed(2)} MB',
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: AppTheme.slate500,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                ElevatedButton.icon(
                                  onPressed: _canOpen(doc)
                                      ? () => _openDocument(doc)
                                      : null,
                                  icon: const Icon(
                                    Icons.visibility_outlined,
                                    size: 13,
                                  ),
                                  label: Text(
                                    _canOpen(doc) ? 'Preview' : 'Unavailable',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.emerald500,
                                    foregroundColor: Colors.white,
                                    disabledBackgroundColor: AppTheme.slate200,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    elevation: 0,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      const SizedBox(height: 16),
                    ],
                    // Full width, so the buttons sit at the right.
                    SizedBox(
                      width: double.infinity,
                      child: _actions(context, offices, screening != null),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerRight,
                      child: _archiveButton(context),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The typed Student ID and name beside the photo of the school ID, and
  /// the Head's check. Nobody goes to screening or is approved unchecked.
  Widget _studentIdSection(User? applicant) {
    final photo = app.schoolIdPhoto;
    final typed =
        app.studentNumber ??
        ((applicant?.studentId ?? '').trim().isEmpty
            ? null
            : applicant!.studentId!.trim());
    final clash = state.studentIdClashFor(app);
    final checked = app.isStudentIdChecked;
    final canCheck =
        !checked &&
        (app.status == Application.pending ||
            app.status == Application.forScreening ||
            app.status == Application.waitlisted);
    final checkedOn = philippineDayText(app.studentIdCheckedAt);
    final tone = checked ? AppTheme.emerald500 : AppTheme.amber500;
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label  ',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.slate500,
              ),
            ),
            TextSpan(
              text: value,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.slate900,
              ),
            ),
          ],
        ),
      ),
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.badge_outlined, size: 14, color: AppTheme.maroon),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'STUDENT ID',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.slate500,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          line('Name', app.applicantName),
          line('Student ID', typed ?? 'Not given'),
          const SizedBox(height: 6),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (photo != null)
                OutlinedButton.icon(
                  onPressed: _canOpen(photo)
                      ? () => _openDocument(photo)
                      : null,
                  icon: const Icon(Icons.image_outlined, size: 15),
                  label: const Text('Open school ID photo'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.maroon,
                    side: const BorderSide(color: AppTheme.maroon200),
                  ),
                )
              else
                const Text(
                  'No school ID photo (sent before it was asked for).',
                  style: TextStyle(fontSize: 12, color: AppTheme.slate600),
                ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: tone.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  checked
                      ? 'Checked by ${app.studentIdCheckedBy ?? 'the Head'}'
                            '${checkedOn == null ? '' : ' on $checkedOn'}'
                      : 'Not checked yet',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: tone,
                  ),
                ),
              ),
              if (canCheck)
                FilledButton.icon(
                  onPressed: _deciding != null
                      ? null
                      : () => _checkStudentId(photo != null),
                  icon: _decisionIcon(
                    'check_id',
                    Icons.verified_outlined,
                    Colors.white,
                  ),
                  label: Text(
                    _deciding == 'check_id'
                        ? 'Saving...'
                        : 'Student ID checked',
                  ),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.emerald500,
                    textStyle: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          if (clash != null) ...[
            const SizedBox(height: 10),
            Text(
              'This Student ID is also used by $clash. Sort that out before '
              'approving.',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.red500,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _applicationFormSection() {
    final form = app.applicationForm;
    final wordCopy = state.wordCopyForApplicationForm(app);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.assignment_outlined, size: 14, color: AppTheme.maroon),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'APPLICATION FORM',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.slate500,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (form != null) ...[
            Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                if (form.programAndYear.isNotEmpty)
                  _applicationDetail('Program & Year', form.programAndYear),
                if (form.gwa.isNotEmpty) _applicationDetail('GWA', form.gwa),
                if (form.dateSubmitted.isNotEmpty)
                  _applicationDetail('Submitted', form.dateSubmitted),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => previewFilledApplicationForm(
                  context,
                  app,
                  wordCopy: wordCopy,
                ),
                icon: const Icon(Icons.visibility_outlined, size: 15),
                label: const Text('View Filled Form'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.maroon,
                  side: const BorderSide(color: AppTheme.maroon200),
                ),
              ),
              AsyncButton(
                kind: AsyncButtonKind.outlined,
                onPressed: () => downloadFilledApplicationForm(context, app),
                icon: Icons.download_rounded,
                label: 'Download',
                busyLabel: 'Downloading…',
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.slate700,
                  side: const BorderSide(color: AppTheme.slate300),
                ),
              ),
              if (wordCopy != null)
                WordCopyMenu(copy: wordCopy, color: AppTheme.slate700),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _checkStudentId(bool hasPhoto) async {
    final confirmed = await showConfirmDialog(
      context,
      title: hasPhoto
          ? 'Mark the Student ID as checked?'
          : 'No school ID photo. Mark it checked anyway?',
      message: hasPhoto
          ? 'Confirm that the photo shows ${app.applicantName}\'s school ID '
                'and that its Student ID matches '
                '${app.studentNumber ?? 'the one given'}.'
          : '${app.applicantName} applied before the photo was asked for. '
                'Mark it checked only if you have seen their school ID '
                'another way; otherwise reject it with "No school ID photo" '
                'so they apply again with the photo.',
      confirmLabel: 'Student ID checked',
      confirmColor: AppTheme.emerald500,
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _deciding = 'check_id');
    try {
      await state.markStudentIdChecked(app.id);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Could not save the check. Try again.'),
          backgroundColor: AppTheme.red500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    } finally {
      if (mounted) setState(() => _deciding = null);
    }
  }

  /// How the applicant's skills meet what supervisors asked for. Everyone
  /// is listed whatever their match; this only helps the Head choose.
  Widget _skillMatchSection() {
    final chosen = widget.chosenRequest;
    final rows = chosen != null
        ? [SkillMatch.of(chosen, state.applicantSkills(app))]
        : widget.matches.take(3).toList();
    final noRequests = state.openOfficeRequests.isEmpty;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.join_inner_rounded,
                size: 14,
                color: AppTheme.maroon,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'SKILL MATCH WITH OFFICE REQUESTS',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.slate500,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              if (chosen == null && widget.matches.length > 3)
                Text(
                  '+${widget.matches.length - 3} more',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.slate500,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (noRequests)
            const Text(
              'No approved supervisor requests are open to match against.',
              style: TextStyle(fontSize: 12, color: AppTheme.slate500),
            )
          else if (rows.isEmpty)
            const Text(
              'No match with the open requests. They can still be screened '
              'and placed in any office.',
              style: TextStyle(fontSize: 12, color: AppTheme.slate500),
            )
          else
            for (final match in rows) _matchRow(match),
        ],
      ),
    );
  }

  Widget _matchRow(SkillMatch match) {
    final request = match.request;
    final color = match.hasMatch ? AppTheme.emerald500 : AppTheme.slate400;
    final place = request.officeName?.trim().isNotEmpty == true
        ? request.officeName!
        : request.title;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '${match.count}/${match.total}',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: const TextStyle(fontSize: 12, color: AppTheme.slate600),
                children: [
                  TextSpan(
                    text: place,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.slate800,
                    ),
                  ),
                  if (match.hasMatch)
                    TextSpan(text: ' · has ${match.matched.join(', ')}'),
                  if (match.missing.isNotEmpty)
                    TextSpan(
                      text: ' · lacks ${match.missing.join(', ')}',
                      style: const TextStyle(color: AppTheme.slate500),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Archives the card (after asking), or puts an archived one back.
  Widget _archiveButton(BuildContext context) {
    final archived = app.isArchived;
    return TextButton.icon(
      onPressed: _deciding != null
          ? null
          : () async {
              if (!archived) {
                final confirmed = await showConfirmDialog(
                  context,
                  title: 'Archive application?',
                  message:
                      '${app.applicantName}\'s application leaves this list and '
                      'is kept under "Archived", where you can restore it. '
                      'Nothing else changes: the student sees it as before'
                      '${app.isUndecided ? ' (still waiting on you)' : ''}.',
                  confirmLabel: 'Archive',
                  confirmColor: AppTheme.slate700,
                );
                if (!confirmed || !context.mounted) return;
              }
              setState(() => _deciding = 'archive');
              final problem = await state.setApplicationArchived(
                app.id,
                !archived,
              );
              if (mounted) setState(() => _deciding = null);
              if (!context.mounted) return;
              AppSnackBar.show(
                context,
                problem ??
                    (archived
                        ? '${app.applicantName}\'s application is back in the list.'
                        : '${app.applicantName}\'s application was archived.'),
                type: problem == null ? SnackType.success : SnackType.error,
              );
            },
      icon: _decisionIcon(
        'archive',
        archived ? Icons.unarchive_outlined : Icons.archive_outlined,
        AppTheme.slate600,
      ),
      label: Text(
        _deciding == 'archive'
            ? (archived ? 'Restoring...' : 'Archiving...')
            : (archived ? 'Restore' : 'Archive'),
      ),
      style: TextButton.styleFrom(foregroundColor: AppTheme.slate600),
    );
  }

  Widget _actions(BuildContext context, List<Office> offices, bool screened) {
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 10);
    Widget assess({required bool primary}) {
      // Only an interview not held yet is "conducted"; a decided
      // application's form is reviewed, saved assessment or not.
      final label = app.status == Application.forScreening && !screened
          ? 'Conduct Interview & Assessment'
          : 'Review / Edit Assessment';
      final icon = const Icon(Icons.person_search_outlined, size: 14);
      void open() => widget.onAssess?.call(app);
      return primary
          ? ElevatedButton.icon(
              onPressed: open,
              icon: icon,
              label: Text(label),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.maroon,
                foregroundColor: Colors.white,
                padding: padding,
                elevation: 0,
              ),
            )
          : OutlinedButton.icon(
              onPressed: open,
              icon: icon,
              label: Text(label),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.maroon,
                side: const BorderSide(color: AppTheme.maroon200),
                padding: padding,
              ),
            );
    }

    final reject = OutlinedButton.icon(
      onPressed: _deciding != null ? null : () => _reject(context),
      icon: _decisionIcon('reject', Icons.block_rounded, AppTheme.red500),
      label: Text(_deciding == 'reject' ? 'Rejecting...' : 'Reject'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppTheme.red500,
        side: const BorderSide(color: AppTheme.red500),
        padding: padding,
      ),
    );
    final waitingOnCheck =
        !app.isStudentIdChecked &&
        (app.status == Application.pending ||
            app.status == Application.forScreening ||
            app.status == Application.waitlisted);
    Widget buttons(List<Widget> children) => Wrap(
      alignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: [
        if (waitingOnCheck)
          const Text(
            'Check the Student ID first',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.amber500,
            ),
          ),
        ...children,
      ],
    );

    switch (app.status) {
      case Application.pending:
        return buttons([
          reject,
          ElevatedButton.icon(
            // Not before the Student ID is checked (the card's STUDENT ID
            // part says so).
            onPressed: _deciding != null || !app.isStudentIdChecked
                ? null
                : _sendToScreening,
            icon: _decisionIcon(
              'screen',
              Icons.how_to_reg_outlined,
              Colors.white,
            ),
            label: Text(
              _deciding == 'screen' ? 'Sending...' : 'Send to Screening',
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.violet500,
              foregroundColor: Colors.white,
              padding: padding,
              elevation: 0,
            ),
          ),
        ]);
      case Application.forScreening:
        return buttons([
          reject,
          OutlinedButton.icon(
            onPressed: _deciding != null ? null : _backToPending,
            icon: _decisionIcon(
              'unscreen',
              Icons.undo_rounded,
              AppTheme.slate600,
            ),
            label: Text(
              _deciding == 'unscreen' ? 'Moving...' : 'Back to Pending',
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.slate600,
              side: const BorderSide(color: AppTheme.slate300),
              padding: padding,
            ),
          ),
          assess(primary: true),
        ]);
      case Application.waitlisted:
        return buttons([
          assess(primary: false),
          ElevatedButton.icon(
            onPressed: _deciding != null || !app.isStudentIdChecked
                ? null
                : () => _approveApplication(context, offices),
            icon: _decisionIcon(
              'approve',
              Icons.how_to_reg_outlined,
              Colors.white,
            ),
            label: Text(
              _deciding == 'approve' ? 'Approving...' : 'Approve Anyway',
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.emerald500,
              foregroundColor: Colors.white,
              // Stays green, slightly faded, while approving instead of
              // turning grey like a dead button.
              disabledBackgroundColor: _deciding == 'approve'
                  ? AppTheme.emerald500.withValues(alpha: 0.75)
                  : null,
              disabledForegroundColor: _deciding == 'approve'
                  ? Colors.white
                  : null,
              padding: padding,
              elevation: 0,
            ),
          ),
        ]);
    }
    if (!app.isApproved) return const SizedBox.shrink();
    // The contract and endorsement letter name the office and its
    // supervisor, so they wait for the placement.
    if (offices.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.amber50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppTheme.amber500.withValues(alpha: 0.4),
              ),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 10,
              children: [
                const Text(
                  'Not in an office yet. Place them from Offices, then '
                  'generate their Contract of Appointment and Endorsement '
                  'Letter here.',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.slate700,
                    height: 1.45,
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => state.setTab('offices'),
                  icon: const Icon(Icons.account_balance_outlined, size: 14),
                  label: const Text('Open Offices'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.maroon,
                    side: const BorderSide(color: AppTheme.maroon200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          buttons([assess(primary: false)]),
        ],
      );
    }
    return buttons([
      assess(primary: false),
      OutlinedButton.icon(
        onPressed: generatingContract
            ? null
            : () => _generate(
                'Contract of Appointment',
                () => state.generateContractOfAppointmentDocument(app.id),
                (busy) => generatingContract = busy,
              ),
        icon: generatingContract
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation(AppTheme.maroon),
                ),
              )
            : const Icon(Icons.description_outlined, size: 14),
        label: Text(
          generatingContract
              ? 'Generating Contract...'
              : 'Generate Contract of Appointment',
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTheme.maroon,
          side: const BorderSide(color: AppTheme.maroon200),
          padding: padding,
        ),
      ),
      ElevatedButton.icon(
        onPressed: generatingEndorsement
            ? null
            : () => _generate(
                'Endorsement Letter',
                () => state.generateEndorsementLetterDocument(app.id),
                (busy) => generatingEndorsement = busy,
              ),
        icon: generatingEndorsement
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  valueColor: AlwaysStoppedAnimation(Colors.white),
                ),
              )
            : const Icon(Icons.mail_outline, size: 14),
        label: Text(
          generatingEndorsement
              ? 'Generating Letter...'
              : 'Generate Endorsement Letter',
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.maroon,
          foregroundColor: Colors.white,
          padding: padding,
          elevation: 0,
        ),
      ),
    ]);
  }

  /// Rejects the application with a reason the student sees, so they can
  /// fix it (a wrong document, usually) and apply again.
  Future<void> _reject(BuildContext context) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _RejectDialog(application: app),
    );
    if (reason == null || !mounted) return;
    await _decide(
      'reject',
      () => state.updateApplicationStatus(
        app.id,
        Application.rejected,
        remarks: reason,
      ),
      success:
          "${app.applicantName}'s application was rejected. They were told "
          'why and can apply again.',
      color: AppTheme.red500,
    );
  }

  /// Generates [requirementName] with [run] while [setBusy] shows it
  /// working, after asking before replacing a copy already on file.
  Future<void> _generate(
    String requirementName,
    Future<void> Function() run,
    void Function(bool) setBusy,
  ) async {
    final messenger = ScaffoldMessenger.of(ctx);
    if (!await _confirmReplace(requirementName)) return;
    setState(() => setBusy(true));
    try {
      await run();
      messenger.showSnackBar(
        SnackBar(
          content: Text('$requirementName generated.'),
          backgroundColor: AppTheme.emerald500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Unable to generate: $e'),
          backgroundColor: AppTheme.amber500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    } finally {
      if (mounted) setState(() => setBusy(false));
    }
  }

  Widget _applicationDetail(String label, String value) {
    return RichText(
      text: TextSpan(
        style: const TextStyle(fontSize: 12, color: AppTheme.slate600),
        children: [
          TextSpan(
            text: '$label: ',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          TextSpan(text: value),
        ],
      ),
    );
  }

  /// Whether there is a stored copy to open: its bytes, its storage path, or
  /// (older records) a saved link.
  bool _canOpen(ApplicationDocument doc) =>
      (doc.bytes?.isNotEmpty ?? false) ||
      (doc.storagePath?.isNotEmpty ?? false) ||
      (doc.downloadUrl?.isNotEmpty ?? false);

  /// Shows the file over the page to read first; the viewer has Download.
  Future<void> _openDocument(ApplicationDocument doc) => showDocumentPreview(
    ctx,
    fileName: doc.fileName,
    storagePath: doc.storagePath,
    storedUrl: doc.downloadUrl,
    bytes: doc.bytes,
    wordCopy: state.wordCopyForApplicationDocument(app, doc),
  );

  /// Generating a document again replaces the copy already on file, so ask
  /// first when there is one. Returns whether to go ahead.
  Future<bool> _confirmReplace(String requirementName) async {
    final exists = app.submittedDocuments.any(
      (doc) => doc.requirementName == requirementName,
    );
    if (!exists) return true;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Replace the $requirementName?',
      message:
          'A $requirementName was already generated for '
          '${app.applicantName}. Generating it again replaces that copy with '
          'a new one.',
      confirmLabel: 'Replace',
      confirmColor: AppTheme.maroon,
    );
    return confirmed && mounted;
  }

  Future<void> _sendToScreening() async {
    await _decide(
      'screen',
      () async {
        if (await state.sendToScreening([app.id]) == 0) {
          throw StateError('it was not saved');
        }
      },
      success: '${app.applicantName} was sent to screening',
      color: AppTheme.violet500,
    );
  }

  Future<void> _backToPending() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Take them off the screening list?',
      message:
          "${app.applicantName}'s application goes back to Pending. They "
          'were already told they were selected for screening.',
      confirmLabel: 'Back to Pending',
      confirmColor: AppTheme.slate600,
    );
    if (!confirmed || !mounted) return;
    await _decide(
      'unscreen',
      () => state.updateApplicationStatus(app.id, Application.pending),
      success: "${app.applicantName}'s application is Pending again",
      color: AppTheme.slate600,
    );
  }

  Future<void> _approveApplication(
    BuildContext context,
    List<Office> offices,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Approve application?',
      message: offices.isEmpty
          ? '${app.applicantName} will become a Student Assistant and get an '
                'SA ID, with no office yet: place them from Offices, then '
                'generate their Contract of Appointment and Endorsement '
                'Letter here. They will be notified.'
          : '${app.applicantName} will become a Student Assistant and get an '
                'SA ID, and their Contract of Appointment and Endorsement '
                'Letter will be generated. They will be notified.',
      confirmLabel: 'Approve',
      confirmColor: AppTheme.emerald500,
    );
    if (!confirmed || !mounted) return;
    await _decide(
      'approve',
      () => state.updateApplicationStatus(
        app.id,
        Application.approved,
        remarks:
            'Approved from the waitlist by ${state.currentUser?.name ?? 'the Head'}.',
      ),
      success: "${app.applicantName}'s application approved",
      color: AppTheme.emerald500,
    );
  }

  /// Saves a change while its button shows a spinner, and only then says
  /// how it went.
  Future<void> _decide(
    String action,
    Future<void> Function() save, {
    required String success,
    required Color color,
  }) async {
    final messenger = ScaffoldMessenger.of(ctx);
    setState(() => _deciding = action);
    try {
      await save();
      messenger.showSnackBar(
        SnackBar(
          content: Text(success),
          backgroundColor: color,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Could not update ${app.applicantName}\'s application: $error',
          ),
          backgroundColor: AppTheme.red500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.all(16),
        ),
      );
    } finally {
      if (mounted) setState(() => _deciding = null);
    }
  }
}

/// Which hiring call students apply through, or why they can't apply, so
/// the Head knows whether applications can come in.
class _HiringCallStrip extends StatelessWidget {
  final AppState state;
  const _HiringCallStrip({required this.state});

  @override
  Widget build(BuildContext context) {
    final call = state.currentHiringCall;
    final open = state.hiringCallTakesApplications(call);
    final message = call == null
        ? "No hiring call yet, so students can't apply. Post one from "
              'Announcements with "Open Student Assistant applications" on.'
        : !state.allowAcademicApplications
        ? "Applications are closed for this academic year in the Admin's "
              'settings.'
        : call.isPastDeadline()
        ? '"${call.title}" closed on ${call.deadline}. Post a new hiring '
              'call to take more applications.'
        : !call.isOpen
        ? '"${call.title}" is closed. Re-open it or post a new one to take '
              'applications.'
        : 'Students apply through "${call.title}"'
              '${call.deadline == null ? '' : ' until ${call.deadline}'}.';
    final color = open ? AppTheme.emerald500 : AppTheme.amber500;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            open ? Icons.campaign_rounded : Icons.campaign_outlined,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                color: AppTheme.slate700,
                height: 1.4,
              ),
            ),
          ),
          TextButton(
            onPressed: () => state.setTab('announcements_admin'),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.maroon,
              textStyle: const TextStyle(
                fontFamily: 'Inter',
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const Text('Announcements'),
          ),
        ],
      ),
    );
  }
}

/// Asks why an application is rejected. The reason is required: the
/// student sees it and fixes that (a wrong or unreadable document, most
/// often) before applying again. Tapping a submitted document names it.
class _RejectDialog extends StatefulWidget {
  final Application application;
  const _RejectDialog({required this.application});

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _reason = TextEditingController();

  static const _quickReasons = [
    'A wrong document was uploaded',
    "A file can't be opened or read",
    'A requirement is incomplete',
    "The classes listed don't match the class schedule file",
    "The Student ID doesn't match the school ID photo",
  ];

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _add(String text) {
    final current = _reason.text.trim();
    setState(() {
      _reason.text = current.isEmpty ? text : '$current. $text';
      _reason.selection = TextSelection.collapsed(offset: _reason.text.length);
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.application;
    final documents = {
      for (final doc in app.submittedDocuments)
        RequirementSpec.parse(doc.requirementName).label,
    };
    final reason = _reason.text.trim();
    Widget chip(String label, String text) => ActionChip(
      label: Text(label),
      labelStyle: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 11.5,
        color: AppTheme.slate700,
      ),
      backgroundColor: AppTheme.slate100,
      side: const BorderSide(color: AppTheme.slate200),
      onPressed: () => _add(text),
    );
    return AlertDialog(
      title: const Text('Reject application?'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${app.applicantName} will be told why and can apply again '
                'with the right documents while applications are open.',
                style: const TextStyle(fontSize: 13, color: AppTheme.slate600),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final text in _quickReasons) chip(text, text),
                  for (final label in documents)
                    chip('Wrong file: $label', 'Wrong file for "$label"'),
                  // Sent before the photo was asked for.
                  if (app.schoolIdPhoto == null)
                    chip(
                      'No school ID photo',
                      'No photo of your school ID. Apply again with a photo '
                          'of its front',
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _reason,
                autofocus: true,
                maxLines: 3,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: 'Reason (the student sees this)',
                  hintText: 'e.g. Wrong file for "Certificate of Registration"',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: reason.isEmpty
              ? null
              : () => Navigator.pop(context, reason),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.red500,
            foregroundColor: Colors.white,
          ),
          child: const Text('Reject'),
        ),
      ],
    );
  }
}
