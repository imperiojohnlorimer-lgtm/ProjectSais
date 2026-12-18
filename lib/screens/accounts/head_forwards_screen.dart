import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/app_state.dart';
import '../../models/models.dart';
import '../../theme/app_snackbar.dart';
import '../../theme/app_theme.dart';
import '../../widgets/document_preview.dart';
import '../../widgets/focus_highlight.dart';
import 'payroll_requirements_screen.dart' show askForPayrollNote;
import '../../widgets/shared_widgets.dart';

/// Head-only screen listing everything supervisors have forwarded — approved
/// reports, submitted performance evaluations, and generated DTR/
/// Accomplishment reports — grouped by student instead of mixed into the
/// general notification feed.
class HeadForwardsScreen extends StatefulWidget {
  const HeadForwardsScreen({super.key});

  @override
  State<HeadForwardsScreen> createState() => _HeadForwardsScreenState();
}

class _HeadForwardsScreenState extends State<HeadForwardsScreen> {
  // 'All' | 'report' | 'evaluation' | 'dtr_report'
  String _typeFilter = 'All';
  // 'All' | 'Unreviewed' | 'Reviewed'
  String _statusFilter = 'All';
  String _search = '';

  /// The forward a tapped notification is about: its student's group
  /// opens and it glows. Filters start cleared, so it's listed.
  String? _focusId;

  /// The highlight has run: a group shown again later isn't opened again.
  void _focusShown() {
    if (mounted) setState(() => _focusId = null);
  }

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _focusId = state.focusFor('head_forwards');
    if (_focusId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => state.clearFocus());
    }
  }

  static const Map<String, String> _typeLabels = {
    'All': 'All',
    'report': 'Reports',
    'evaluation': 'Evaluations',
    'dtr_report': 'DTR Reports',
  };

  static const Map<String, IconData> _typeIcons = {
    'All': Icons.apps_rounded,
    'report': Icons.description_outlined,
    'evaluation': Icons.fact_check_outlined,
    'dtr_report': Icons.event_note_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final query = _search.trim().toLowerCase();
    // Each DTR's payroll requirement, so a DTR is checked or returned here
    // as on Payroll Requirements (one decision, both pages).
    final dtrs = state.dtrRequirementsByForward();

    final forwards = state.headForwards.where((f) {
      if (_typeFilter != 'All' && f.type != _typeFilter) return false;
      if (_statusFilter == 'Unreviewed' && f.reviewed) return false;
      if (_statusFilter == 'Reviewed' && !f.reviewed) return false;
      if (query.isNotEmpty && !f.studentName.toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList()..sort((a, b) => b.sentAt.compareTo(a.sentAt));

    // One group per student: by their account (a DTR or evaluation names
    // the roster record, a report the account), so two students who share
    // a name stay apart; a forward with no id goes by the name.
    final accountOfRoster = {
      for (final s in state.students)
        if ((s.userId ?? '').isNotEmpty) s.id: s.userId!,
    };
    String groupOf(HeadForward f) {
      final id = f.studentId.trim();
      if (id.isEmpty) return 'name:${f.studentName.trim().toLowerCase()}';
      return 'id:${accountOfRoster[id] ?? id}';
    }

    final byStudent = <String, List<HeadForward>>{};
    for (final f in forwards) {
      byStudent.putIfAbsent(groupOf(f), () => []).add(f);
    }
    final studentNames = byStudent.keys.toList()
      ..sort(
        (a, b) => byStudent[a]!.first.studentName.compareTo(
          byStudent[b]!.first.studentName,
        ),
      );

    final totalUnreviewed = state.headForwards.where((f) => !f.reviewed).length;
    final reportCount = state.headForwards
        .where((f) => f.type == 'report')
        .length;
    final evalCount = state.headForwards
        .where((f) => f.type == 'evaluation')
        .length;
    final dtrCount = state.headForwards
        .where((f) => f.type == 'dtr_report')
        .length;
    final screenWidth = MediaQuery.of(context).size.width;
    final isCompact = screenWidth < 420;
    final horizontalPadding = isCompact ? 16.0 : 28.0;

    // The header, summary and filters scroll away with the list so the
    // content is not squeezed into a short viewport on small screens.
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              24,
              horizontalPadding,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HeroBanner(
                  isMobile: isCompact,
                  icon: Icons.forward_to_inbox_rounded,
                  title: 'Sent to Head',
                  subtitle:
                      'Reports, evaluations, and DTR files forwarded by supervisors',
                  searchHint: 'Search by student name...',
                  onSearch: (value) => setState(() => _search = value),
                  stats: [
                    HeroStatData(
                      label: 'Forwarded',
                      value: '${state.headForwards.length}',
                      icon: Icons.inbox_rounded,
                    ),
                    HeroStatData(
                      label: 'Unreviewed',
                      value: '$totalUnreviewed',
                      icon: Icons.mark_email_unread_rounded,
                    ),
                    HeroStatData(
                      label: 'Reports',
                      value: '$reportCount',
                      icon: Icons.description_outlined,
                    ),
                    HeroStatData(
                      label: 'Evaluations',
                      value: '$evalCount',
                      icon: Icons.fact_check_outlined,
                    ),
                    HeroStatData(
                      label: 'DTR',
                      value: '$dtrCount',
                      icon: Icons.event_note_outlined,
                    ),
                  ],
                ),
                if (state.headForwards.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  ProgressStrip(
                    label: 'Reviewed',
                    icon: Icons.fact_check_rounded,
                    progress: state.headForwards.isEmpty
                        ? 0
                        : (state.headForwards.length - totalUnreviewed) /
                              state.headForwards.length,
                    trailing:
                        '${state.headForwards.length - totalUnreviewed}/${state.headForwards.length}',
                  ),
                ],
                const SizedBox(height: 14),
                // Type and review-state filters.
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final t in _typeLabels.keys)
                        _chip(
                          label: _typeLabels[t]!,
                          icon: _typeIcons[t],
                          selected: _typeFilter == t,
                          color: AppTheme.maroon,
                          onTap: () => setState(() => _typeFilter = t),
                        ),
                      Container(
                        width: 1,
                        height: 22,
                        margin: const EdgeInsets.symmetric(horizontal: 6),
                        color: AppTheme.slate200,
                      ),
                      for (final s in const ['All', 'Unreviewed', 'Reviewed'])
                        _chip(
                          label: s,
                          selected: _statusFilter == s,
                          color: AppTheme.slate700,
                          onTap: () => setState(() => _statusFilter = s),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              0,
              horizontalPadding,
              28,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (forwards.isEmpty && !state.isLoaded('Head forwards'))
                  const LoadingState()
                else if (forwards.isEmpty)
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
                            child: Icon(
                              state.headForwards.isEmpty
                                  ? Icons.inbox_outlined
                                  : Icons.search_off_rounded,
                              size: 36,
                              color: AppTheme.slate300,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            state.headForwards.isEmpty
                                ? 'Nothing sent yet'
                                : 'No matches found',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.slate500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            state.headForwards.isEmpty
                                ? 'Approved reports, evaluations, and DTR reports that\n'
                                      'supervisors forward will appear here, per student.'
                                : 'Try a different search term or filter.',
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppTheme.slate500,
                            ),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  for (final group in studentNames)
                    _StudentGroup(
                      // Open/closed stays with its student as the list
                      // changes.
                      key: ValueKey(group),
                      studentName: byStudent[group]!.first.studentName,
                      items: byStudent[group]!,
                      state: state,
                      dtrs: dtrs,
                      focusId: _focusId,
                      onFocusShown: _focusShown,
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Compact filter chip used for the type and review-state rows.
  Widget _chip({
    required String label,
    required bool selected,
    required Color color,
    required VoidCallback onTap,
    IconData? icon,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.1) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? color.withValues(alpha: 0.5) : AppTheme.slate200,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 14, color: selected ? color : AppTheme.slate400),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                color: selected ? color : AppTheme.slate600,
                fontWeight: FontWeight.w700,
                fontSize: 12.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StudentGroup extends StatefulWidget {
  final String studentName;
  final List<HeadForward> items;
  final AppState state;
  final Map<String, ({PayrollRecord row, PayrollRequirement requirement})>
  dtrs;

  /// A forward to open the group on and highlight.
  final String? focusId;
  final VoidCallback? onFocusShown;

  const _StudentGroup({
    super.key,
    required this.studentName,
    required this.items,
    required this.state,
    required this.dtrs,
    this.focusId,
    this.onFocusShown,
  });

  @override
  State<_StudentGroup> createState() => _StudentGroupState();
}

class _StudentGroupState extends State<_StudentGroup> {
  late bool _expanded =
      widget.focusId != null &&
      widget.items.any((f) => f.id == widget.focusId);

  @override
  Widget build(BuildContext context) {
    final unreviewed = widget.items.where((f) => !f.reviewed).length;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.slate200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.maroon,
                          AppTheme.maroon.withValues(alpha: 0.7),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      widget.studentName.trim().isNotEmpty
                          ? widget.studentName.trim()[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.studentName,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.slate900,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (unreviewed > 0)
                    Container(
                      margin: const EdgeInsets.only(right: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.maroon50,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        '$unreviewed new',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.maroon,
                        ),
                      ),
                    ),
                  Text(
                    '${widget.items.length} item${widget.items.length == 1 ? '' : 's'}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.slate500,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: AppTheme.slate400,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(
                children: widget.items
                    .map(
                      (f) => Padding(
                        key: ValueKey(f.id),
                        padding: const EdgeInsets.only(top: 10),
                        child: FocusHighlight(
                          active: f.id == widget.focusId,
                          onDone: widget.onFocusShown,
                          radius: 12,
                          child: _ForwardTile(
                            item: f,
                            state: widget.state,
                            dtr: widget.dtrs[f.id],
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _ForwardTile extends StatefulWidget {
  final HeadForward item;
  final AppState state;

  /// For a DTR: its payroll requirement and the student's row, so it is
  /// checked or returned here. Null for reports and evaluations (and a DTR
  /// for a month with no hours), which are marked seen instead.
  final ({PayrollRecord row, PayrollRequirement requirement})? dtr;

  const _ForwardTile({
    required this.item,
    required this.state,
    this.dtr,
  });

  @override
  State<_ForwardTile> createState() => _ForwardTileState();
}

class _ForwardTileState extends State<_ForwardTile> {
  // Darker than emerald500, so the "Reviewed" label reads on its tint.
  static const _reviewedGreen = Color(0xFF047857);

  bool _opening = false;
  bool _saving = false;

  HeadForward get item => widget.item;

  IconData get _icon {
    switch (item.type) {
      case 'evaluation':
        return Icons.fact_check_outlined;
      case 'dtr_report':
        return Icons.event_note_outlined;
      default:
        return Icons.description_outlined;
    }
  }

  Color get _accent {
    switch (item.type) {
      case 'evaluation':
        return AppTheme.blue500;
      case 'dtr_report':
        return AppTheme.emerald500;
      default:
        return AppTheme.maroon;
    }
  }

  String get _typeLabel {
    switch (item.type) {
      case 'evaluation':
        return 'Performance Evaluation';
      case 'dtr_report':
        return 'DTR/Accomplishment Report';
      default:
        return 'Report';
    }
  }

  bool get _hasFile =>
      (item.downloadUrl ?? '').isNotEmpty ||
      (item.storagePath ?? '').isNotEmpty;

  // The saved downloadUrl is a signed link that expires after an hour, so
  // a fresh one is signed every time: from storagePath, or for older
  // forwards saved without one, from the path inside the saved link.
  // Shown in the preview first (Word files, PDFs and pictures are drawn
  // in SAIS); Download is in the preview. The file is fetched fresh, so the
  // saved link expiring doesn't matter.
  Future<void> _download() async {
    setState(() => _opening = true);
    try {
      await showDocumentPreview(
        context,
        fileName: previewFileName(
          item.fileName,
          storagePath: item.storagePath,
          storedUrl: item.downloadUrl,
        ),
        storagePath: item.storagePath,
        storedUrl: item.downloadUrl,
        wordCopy: widget.state.wordCopyForForward(item),
      );
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _toggleReviewed() async {
    setState(() => _saving = true);
    await widget.state.setHeadForwardReviewed(item.id, !item.reviewed);
    if (mounted) setState(() => _saving = false);
  }

  static Widget _spinner(Color color) => SizedBox(
    width: 14,
    height: 14,
    child: CircularProgressIndicator(strokeWidth: 2, color: color),
  );

  ButtonStyle _buttonStyle({
    required Color background,
    required Color foreground,
    BorderSide? side,
  }) => ButtonStyle(
    backgroundColor: WidgetStatePropertyAll(background),
    foregroundColor: WidgetStatePropertyAll(foreground),
    iconColor: WidgetStatePropertyAll(foreground),
    overlayColor: WidgetStatePropertyAll(foreground.withValues(alpha: 0.08)),
    side: side == null ? null : WidgetStatePropertyAll(side),
    elevation: const WidgetStatePropertyAll(0),
    minimumSize: const WidgetStatePropertyAll(Size(0, 36)),
    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 14)),
    iconSize: const WidgetStatePropertyAll(16),
    textStyle: const WidgetStatePropertyAll(
      TextStyle(
        fontFamily: 'Inter',
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
      ),
    ),
    shape: WidgetStatePropertyAll(
      RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    visualDensity: VisualDensity.standard,
  );

  Widget _downloadButton() {
    return FilledButton.icon(
      onPressed: _opening ? null : _download,
      icon: _opening
          ? _spinner(Colors.white)
          : const Icon(Icons.visibility_outlined),
      label: Text(_opening ? 'Opening…' : 'View'),
      style: _buttonStyle(
        background: _opening
            ? AppTheme.maroon.withValues(alpha: 0.75)
            : AppTheme.maroon,
        foreground: Colors.white,
      ),
    );
  }

  /// The DTR's payroll decision, the same one Payroll Requirements shows.
  Widget _dtrStatus(PayrollRequirement r) {
    final mark = r.mark;
    final (IconData icon, Color color, String text) = r.isChecked
        ? (
            Icons.check_circle_rounded,
            _reviewedGreen,
            'Checked for payroll by ${mark!.by}',
          )
        : r.isResent
        ? (
            Icons.autorenew_rounded,
            AppTheme.blue500,
            'A new copy came in after it was returned. Check it again.',
          )
        : r.isReturned
        ? (
            Icons.reply_rounded,
            AppTheme.red500,
            'Returned: "${mark!.note ?? ''}"',
          )
        : (
            Icons.hourglass_empty_rounded,
            AppTheme.amber500,
            'Waiting for your check (it counts for payroll).',
          );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 12, color: color, height: 1.35),
          ),
        ),
      ],
    );
  }

  /// Check / Return for a DTR (Undo once checked), as on Payroll
  /// Requirements.
  List<Widget> _dtrButtons(
    ({PayrollRecord row, PayrollRequirement requirement}) dtr,
  ) {
    final r = dtr.requirement;
    Future<void> run(Future<void> Function() action) async {
      setState(() => _saving = true);
      try {
        await action();
      } catch (e) {
        if (mounted) {
          AppSnackBar.show(
            context,
            'Could not save: $e',
            type: SnackType.error,
          );
        }
      } finally {
        if (mounted) setState(() => _saving = false);
      }
    }

    if (r.isChecked) {
      return [
        TextButton.icon(
          onPressed: _saving
              ? null
              : () => run(
                  () => widget.state.clearPayrollRequirement(dtr.row, r),
                ),
          icon: const Icon(Icons.undo_rounded, size: 16),
          label: const Text('Undo'),
          style: TextButton.styleFrom(foregroundColor: AppTheme.slate500),
        ),
      ];
    }
    return [
      FilledButton.icon(
        onPressed: _saving
            ? null
            : () => run(
                () => widget.state.checkPayrollRequirement(dtr.row, r),
              ),
        icon: _saving
            ? _spinner(Colors.white)
            : const Icon(Icons.check_rounded),
        label: const Text('Check'),
        style: _buttonStyle(
          background: _reviewedGreen,
          foreground: Colors.white,
        ),
      ),
      if (!r.isReturned || r.isResent)
        OutlinedButton.icon(
          onPressed: _saving
              ? null
              : () async {
                  final note = await askForPayrollNote(
                    context,
                    title: 'Return ${r.label}',
                    intro:
                        'The supervisor is asked to correct it and send it '
                        'again; ${dtr.row.studentName} is told too.',
                    label: 'What needs correcting',
                    hint:
                        'e.g. Sep 12 is missing its time-out; no supervisor '
                        'signature',
                    confirmLabel: 'Return',
                  );
                  if (note == null || !mounted) return;
                  await run(
                    () => widget.state.returnPayrollRequirement(
                      dtr.row,
                      r,
                      note,
                    ),
                  );
                },
          icon: const Icon(Icons.reply_rounded),
          label: const Text('Return'),
          style: _buttonStyle(
            background: Colors.white,
            foreground: AppTheme.red500,
            side: const BorderSide(color: AppTheme.slate300),
          ),
        ),
    ];
  }

  Widget _reviewedButton() {
    final reviewed = item.reviewed;
    final button = OutlinedButton.icon(
      onPressed: _saving ? null : _toggleReviewed,
      icon: _saving
          ? _spinner(reviewed ? _reviewedGreen : AppTheme.slate600)
          : Icon(
              reviewed
                  ? Icons.check_circle_rounded
                  : Icons.check_circle_outline_rounded,
            ),
      label: Text(reviewed ? 'Seen' : 'Mark as seen'),
      style: _buttonStyle(
        background: reviewed ? AppTheme.emerald50 : Colors.white,
        foreground: reviewed ? _reviewedGreen : AppTheme.slate700,
        side: BorderSide(
          color: reviewed
              ? AppTheme.emerald500.withValues(alpha: 0.35)
              : AppTheme.slate300,
        ),
      ),
    );
    return Tooltip(
      message: reviewed ? 'Mark as not seen' : 'Mark as seen',
      child: button,
    );
  }

  @override
  Widget build(BuildContext context) {
    // A BoxDecoration can't combine borderRadius with a Border whose sides
    // have different colors/widths (Flutter throws "A borderRadius can only
    // be given on borders with uniform colors" and fails to paint the whole
    // decoration+child) — so the maroon-accent left edge is a Positioned
    // overlay in a Stack instead of part of this Container's border.
    // (Deliberately not a stretched Row sibling either, to keep this tile's
    // height resolution simple and unambiguous regardless of the parent's
    // constraints.)
    final sideColor = item.reviewed
        ? AppTheme.slate200
        : _accent.withValues(alpha: 0.28);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: item.reviewed ? AppTheme.slate50 : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: sideColor),
        boxShadow: item.reviewed
            ? null
            : [
                BoxShadow(
                  color: _accent.withValues(alpha: 0.1),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: _accent.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(_icon, size: 15, color: _accent),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              _typeLabel,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: _accent,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                          if (!item.reviewed)
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: AppTheme.red500,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.title,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.slate800,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'From ${item.sentByName} · ${item.sentAt}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.slate500,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (_hasFile) _downloadButton(),
                          if (widget.dtr == null)
                            _reviewedButton()
                          else ...[
                            ..._dtrButtons(widget.dtr!),
                            // A copy sent after its month was checked (or one
                            // from before DTRs were checked here) can still be
                            // marked seen.
                            if (widget.dtr!.requirement.isChecked &&
                                !item.reviewed)
                              _reviewedButton(),
                          ],
                        ],
                      ),
                      if (widget.dtr != null) ...[
                        const SizedBox(height: 8),
                        _dtrStatus(widget.dtr!.requirement),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 4,
            child: Container(color: _accent),
          ),
        ],
      ),
    );
  }
}
