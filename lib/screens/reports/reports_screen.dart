import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb_auth;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../utils/file_names.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/app_state.dart';
import '../../models/models.dart';
import '../../services/supabase_storage_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/focus_highlight.dart';
import '../../widgets/shared_widgets.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  String _filterStatus = 'All';
  String? _reportYear;

  /// The report a tapped notification is about: it glows (filters start
  /// at All, so it's listed).
  String? _focusId;

  /// The highlight has run: a card shown again later doesn't glow again.
  void _focusShown() {
    if (mounted) setState(() => _focusId = null);
  }

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _focusId = state.focusFor('reports');
    if (_focusId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => state.clearFocus());
    }
  }

  static const Map<String, IconData> _filterIcons = {
    'All': Icons.apps_rounded,
    'Pending': Icons.hourglass_top_rounded,
    'Approved': Icons.check_circle_rounded,
    'Rejected': Icons.cancel_rounded,
  };

  Color _filterColor(String s) {
    switch (s) {
      case 'Pending':
        return AppTheme.amber500;
      case 'Approved':
        return AppTheme.emerald500;
      case 'Rejected':
        return AppTheme.red500;
      default:
        return AppTheme.maroon;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final role = state.role;

    final reports = state.filteredReports.where((r) {
      if (_reportYear != null && r.academicYear != _reportYear) return false;
      if (role == 'Student Assistant') {
        return r.studentName == state.currentUser?.name &&
            (_filterStatus == 'All' || r.status == _filterStatus);
      }
      return _filterStatus == 'All' || r.status == _filterStatus;
    }).toList();

    final baseReports = state.filteredReports
        .where((r) => _reportYear == null || r.academicYear == _reportYear)
        .where(
          (r) =>
              role != 'Student Assistant' ||
              r.studentName == state.currentUser?.name,
        )
        .toList();
    final pendingCount = baseReports.where((r) => r.status == 'Pending').length;
    final approvedCount = baseReports
        .where((r) => r.status == 'Approved')
        .length;
    final rejectedCount = baseReports
        .where((r) => r.status == 'Rejected')
        .length;
    final statusCounts = <String, int>{
      'All': baseReports.length,
      'Pending': pendingCount,
      'Approved': approvedCount,
      'Rejected': rejectedCount,
    };
    final reviewedFraction = baseReports.isEmpty
        ? 0.0
        : (baseReports.length - pendingCount) / baseReports.length;

    final isStudent = role == 'Student Assistant';

    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 700;
        final hPad = isMobile ? 16.0 : 20.0;

        final page = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Header ──────────────────────────────────────────
            Padding(
              padding: EdgeInsets.fromLTRB(hPad, 24, hPad, 0),
              child: HeroBanner(
                isMobile: isMobile,
                icon: Icons.description_rounded,
                title: 'Reports',
                subtitle: isStudent
                    ? 'Send your own accomplishment reports and follow their review (the monthly DTR form is made by your supervisor)'
                    : 'Review the accomplishment reports students send (the monthly form is under DTR/Accomplishment Report)',
                addLabel: isStudent ? 'Submit' : null,
                onAdd: isStudent
                    ? () => _showSubmitDialog(context, state)
                    : null,
                filters: [if (!isStudent) _yearFilter(state)],
                stats: [
                  HeroStatData(
                    label: 'Total',
                    value: '${baseReports.length}',
                    icon: Icons.inbox_rounded,
                  ),
                  HeroStatData(
                    label: 'Pending',
                    value: '$pendingCount',
                    icon: Icons.hourglass_top_rounded,
                  ),
                  HeroStatData(
                    label: 'Approved',
                    value: '$approvedCount',
                    icon: Icons.check_circle_rounded,
                  ),
                  HeroStatData(
                    label: 'Rejected',
                    value: '$rejectedCount',
                    icon: Icons.cancel_rounded,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // ── Content ─────────────────────────────────────────
            Padding(
              padding: EdgeInsets.symmetric(horizontal: hPad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (baseReports.isNotEmpty) ...[
                    ProgressStrip(
                      label: 'Reviewed',
                      icon: Icons.fact_check_rounded,
                      progress: reviewedFraction,
                      trailing:
                          '${baseReports.length - pendingCount}/'
                          '${baseReports.length}',
                    ),
                    const SizedBox(height: 14),
                  ],
                  _statusFilters(statusCounts),
                  const SizedBox(height: 16),
                  if (reports.isEmpty && !state.isLoaded('Reports'))
                    const LoadingState()
                  else if (reports.isEmpty)
                    _emptyState(baseReports.isEmpty, isStudent)
                  else
                    for (final report in reports) ...[
                      FocusHighlight(
                        key: ValueKey(report.id),
                        active: report.id == _focusId,
                        onDone: _focusShown,
                        child: _ReportCard(
                          report: report,
                          role: role,
                          onReview: role == 'Supervisor'
                              ? () => _showReviewDialog(context, state, report)
                              : null,
                          onResubmit:
                              role == 'Student Assistant' &&
                                  report.status == 'Rejected'
                              ? () => _showSubmitDialog(
                                  context,
                                  state,
                                  corrects: report,
                                )
                              : null,
                          onSendToHead: role == 'Supervisor'
                              ? () => _showSendToHeadDialog(
                                  context,
                                  state,
                                  report,
                                )
                              : null,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                ],
              ),
            ),
          ],
        );

        // The whole page scrolls, header and filters too: pinned, they took
        // half a phone screen and left the list a strip at the bottom.
        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 28),
          child: page,
        );
      },
    );
  }

  /// Academic-year picker, sized to sit in the header toolbar beside the
  /// other controls. Each year is listed once, even while the active year
  /// also has an archive, and the selected year stays listed after the
  /// Admin moves the settings on — a dropdown whose value matches no item,
  /// or two, throws.
  Widget _yearFilter(AppState state) {
    final years = <String>{
      state.academicYear,
      for (final archive in state.academicYearArchives)
        if (archive['academicYear'] != null) archive['academicYear'].toString(),
      ?_reportYear,
    };
    return Container(
      height: 40,
      constraints: const BoxConstraints(minWidth: 200, maxWidth: 250),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.slate200),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String?>(
          value: _reportYear,
          isDense: true,
          isExpanded: true,
          borderRadius: BorderRadius.circular(12),
          icon: const Icon(
            Icons.expand_more_rounded,
            size: 18,
            color: AppTheme.slate400,
          ),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.slate700,
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('All academic years'),
            ),
            for (final year in years)
              DropdownMenuItem<String?>(
                value: year,
                child: Text(
                  year == state.academicYear
                      ? 'Active: $year'
                      : 'Archived: $year',
                ),
              ),
          ],
          onChanged: (value) => setState(() => _reportYear = value),
        ),
      ),
    );
  }

  /// Status filter row. The selected chip carries its own status colour —
  /// amber, emerald or red — so the active filter reads at a glance instead
  /// of every state looking alike.
  Widget _statusFilters(Map<String, int> counts) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
    child: Row(
      children: [
        const Icon(
          Icons.filter_list_rounded,
          size: 14,
          color: AppTheme.slate400,
        ),
        const SizedBox(width: 6),
        const Text(
          'STATUS',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: AppTheme.slate500,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final status in _filterIcons.keys)
                  _statusChip(status, counts[status] ?? 0),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _statusChip(String status, int count) {
    final selected = _filterStatus == status;
    final color = _filterColor(status);
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => setState(() => _filterStatus = status),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? color : AppTheme.slate100,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _filterIcons[status],
                size: 12,
                color: selected ? Colors.white : AppTheme.slate400,
              ),
              const SizedBox(width: 5),
              Text(
                status,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppTheme.slate600,
                ),
              ),
              if (count > 0) ...[
                const SizedBox(width: 5),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? Colors.white.withValues(alpha: 0.25)
                        : color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: selected ? Colors.white : color,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState(bool noneAtAll, bool isStudent) => Center(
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
              Icons.description_outlined,
              size: 36,
              color: AppTheme.slate300,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            noneAtAll
                ? (isStudent
                      ? 'You have not submitted a report yet'
                      : 'No reports submitted yet')
                : 'No reports match these filters',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppTheme.slate500,
            ),
          ),
          if (!noneAtAll) ...[
            const SizedBox(height: 4),
            const Text(
              'Try a different status or academic year.',
              style: TextStyle(fontSize: 12.5, color: AppTheme.slate500),
            ),
          ],
        ],
      ),
    ),
  );

  /// Renders the currently-checked approved tasks as a bullet list, e.g.
  /// "• Finished the report (General)" — this is what gets written into
  /// the Content / Accomplishments field.
  String _composeAccomplishments(
    List<Task> completed,
    Set<String> includedIds,
  ) {
    final chosen = completed.where((t) => includedIds.contains(t.id));
    return chosen
        .map((t) {
          final desc = t.description.trim();
          final suffix = desc.isEmpty || desc == t.title ? '' : ' — $desc';
          return '• ${t.title}$suffix';
        })
        .join('\n');
  }

  /// [corrects] is a rejected report the student is sending again: its
  /// title and text start the new one, so only what was wrong is fixed.
  void _showSubmitDialog(
    BuildContext context,
    AppState state, {
    Report? corrects,
  }) {
    final titleCtrl = TextEditingController(text: corrects?.title ?? '');
    final contentCtrl = TextEditingController();
    final List<ReportAttachment> attachments = [];
    // Set while the report saves, so a second tap can't submit it twice.
    var submitting = false;
    // Why the last try failed, shown in the sheet: what was typed stays.
    String? submitError;

    // Only work the supervisor approved, and only once: a task already in
    // a report isn't offered again unless that report is rejected.
    final completedTasks = state.reportableTasks;
    // A corrected report takes the tasks of the report it corrects (they
    // were freed when it was rejected), not whatever else has been
    // approved since. An older report that recorded none starts with all.
    final earlier = {
      for (final task in completedTasks)
        if (corrects != null && corrects.taskIds.contains(task.id)) task.id,
    };
    final includedTaskIds = earlier.isNotEmpty
        ? earlier
        : completedTasks.map((t) => t.id).toSet();
    final awaitingApproval = state.filteredTasks
        .where((t) => !t.isArchived && t.awaitingApproval)
        .length;
    if (corrects != null && corrects.content.isNotEmpty) {
      contentCtrl.text = corrects.content;
    } else if (completedTasks.isNotEmpty) {
      contentCtrl.text = _composeAccomplishments(
        completedTasks,
        includedTaskIds,
      );
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      // The controllers go when the sheet has finished closing.
      builder: (sheetContext) => DisposeWhenGone(
        notifiers: [titleCtrl, contentCtrl],
        child: StatefulBuilder(
          builder: (context, setState) => Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                24,
                14,
                24,
                MediaQuery.of(context).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: AppTheme.slate200,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: AppTheme.maroon50,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(
                            Icons.note_add_rounded,
                            color: AppTheme.maroon,
                            size: 19,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Submit Report',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.slate900,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Close',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(context),
                          style: IconButton.styleFrom(
                            backgroundColor: AppTheme.slate100,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: titleCtrl,
                      decoration: InputDecoration(
                        labelText: 'Report Title',
                        filled: true,
                        fillColor: AppTheme.slate50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppTheme.slate200,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppTheme.slate200,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppTheme.maroon,
                            width: 1.6,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: contentCtrl,
                      maxLines: 5,
                      decoration: InputDecoration(
                        labelText: 'Content / Accomplishments',
                        alignLabelWithHint: true,
                        filled: true,
                        fillColor: AppTheme.slate50,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppTheme.slate200,
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppTheme.slate200,
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: AppTheme.maroon,
                            width: 1.6,
                          ),
                        ),
                      ),
                    ),
                    if (completedTasks.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppTheme.emerald50,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  size: 15,
                                  color: AppTheme.emerald500,
                                ),
                                const SizedBox(width: 6),
                                const Expanded(
                                  child: Text(
                                    'APPROVED TASKS — INCLUDED ABOVE',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppTheme.slate500,
                                      letterSpacing: 0.4,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ...completedTasks.map((task) {
                              final checked = includedTaskIds.contains(task.id);
                              return InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () {
                                  setState(() {
                                    if (checked) {
                                      includedTaskIds.remove(task.id);
                                    } else {
                                      includedTaskIds.add(task.id);
                                    }
                                    contentCtrl.text = _composeAccomplishments(
                                      completedTasks,
                                      includedTaskIds,
                                    );
                                  });
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 3,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        checked
                                            ? Icons.check_box_rounded
                                            : Icons
                                                  .check_box_outline_blank_rounded,
                                        size: 18,
                                        color: checked
                                            ? AppTheme.emerald500
                                            : AppTheme.slate300,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          task.title,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: checked
                                                ? AppTheme.slate700
                                                : AppTheme.slate500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),
                          ],
                        ),
                      ),
                    ],
                    if (awaitingApproval > 0) ...[
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 1),
                            child: Icon(
                              Icons.hourglass_top_rounded,
                              size: 14,
                              color: AppTheme.amber500,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              awaitingApproval == 1
                                  ? '1 completed task is waiting for your '
                                        "supervisor's approval. You can add it "
                                        'to a report once it is approved.'
                                  : '$awaitingApproval completed tasks are '
                                        "waiting for your supervisor's approval. "
                                        'You can add them to a report once they '
                                        'are approved.',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.slate500,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 18),
                    const Text(
                      'ATTACHMENTS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.slate500,
                        letterSpacing: 0.6,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppTheme.slate200),
                        borderRadius: BorderRadius.circular(14),
                        color: AppTheme.slate50,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (attachments.isEmpty)
                            Row(
                              children: const [
                                Icon(
                                  Icons.insert_drive_file_outlined,
                                  size: 15,
                                  color: AppTheme.slate400,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'No document attached yet',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppTheme.slate500,
                                  ),
                                ),
                              ],
                            )
                          else
                            ...attachments.map(
                              (attachment) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(6),
                                      decoration: BoxDecoration(
                                        color: AppTheme.maroon50,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Icon(
                                        Icons.attach_file_rounded,
                                        size: 14,
                                        color: AppTheme.maroon,
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        attachment.fileName,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppTheme.slate700,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          const SizedBox(height: 6),
                          AsyncButton(
                            kind: AsyncButtonKind.outlined,
                            onPressed: () async {
                              try {
                                final result = await FilePicker.platform
                                    .pickFiles(
                                      type: FileType.any,
                                      allowMultiple: false,
                                      withData: true,
                                    );
                                if (result == null || result.files.isEmpty)
                                  return;

                                final file = result.files.single;
                                final bytes = file.bytes;
                                if (bytes == null) {
                                  throw Exception(
                                    'This file type is not available for upload in the current browser session.',
                                  );
                                }

                                final timestamp =
                                    DateTime.now().millisecondsSinceEpoch;
                                final storagePath =
                                    'reports/${fb_auth.FirebaseAuth.instance.currentUser?.uid ?? state.currentUser?.id ?? 'user'}/$timestamp/${randomObjectName(file.name)}';
                                final downloadUrl = await SupabaseStorageService
                                    .instance
                                    .uploadDocument(
                                      bytes: bytes,
                                      path: storagePath,
                                      contentType: file.extension == null
                                          ? null
                                          : _contentType(file.extension!),
                                    );

                                setState(() {
                                  attachments.clear();
                                  attachments.add(
                                    ReportAttachment(
                                      id: 'att_$timestamp',
                                      fileName: file.name,
                                      storagePath: storagePath,
                                      downloadUrl: downloadUrl,
                                      fileSize: file.size,
                                    ),
                                  );
                                });

                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Document uploaded: ${file.name}',
                                      ),
                                      backgroundColor: AppTheme.emerald500,
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      margin: const EdgeInsets.all(16),
                                    ),
                                  );
                                }
                              } catch (e) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Error uploading document: $e',
                                      ),
                                      backgroundColor: AppTheme.red500,
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      margin: const EdgeInsets.all(16),
                                    ),
                                  );
                                }
                              }
                            },
                            icon: Icons.upload_file_rounded,
                            label: 'Upload Document',
                            busyLabel: 'Uploading…',
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.maroon,
                              side: const BorderSide(
                                color: AppTheme.maroon,
                                width: 1.3,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (submitError != null) ...[
                      const SizedBox(height: 14),
                      Text(
                        submitError!,
                        style: const TextStyle(
                          color: AppTheme.red500,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(13),
                          boxShadow: [
                            BoxShadow(
                              color: AppTheme.maroon.withValues(alpha: 0.3),
                              blurRadius: 14,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: ElevatedButton(
                          onPressed: submitting
                              ? null
                              : () async {
                                  if (titleCtrl.text.trim().isEmpty) return;
                                  setState(() {
                                    submitting = true;
                                    submitError = null;
                                  });
                                  final messenger = ScaffoldMessenger.of(
                                    context,
                                  );
                                  final now = DateTime.now();
                                  final report = Report(
                                    id: 'r_${now.millisecondsSinceEpoch}',
                                    applicantId: state.currentUser?.id,
                                    title: titleCtrl.text.trim(),
                                    content: contentCtrl.text.trim(),
                                    studentName: state.currentUser?.name ?? '',
                                    status: 'Pending',
                                    submittedAt:
                                        '${now.month}/${now.day}/${now.year}',
                                    attachments: attachments,
                                    academicYear: state.academicYear,
                                    taskIds: [
                                      for (final task in completedTasks)
                                        if (includedTaskIds.contains(task.id))
                                          task.id,
                                    ],
                                  );
                                  final ok = await state.submitReport(report);
                                  if (!ok && context.mounted) {
                                    // Kept open with what was typed, to try
                                    // again.
                                    setState(() {
                                      submitting = false;
                                      submitError =
                                          "The report couldn't be submitted. "
                                          'Check your connection and try again.';
                                    });
                                    return;
                                  }
                                  if (context.mounted) _closeSheet(context);
                                  if (ok) {
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Report submitted successfully!',
                                        ),
                                        backgroundColor: AppTheme.emerald500,
                                        behavior: SnackBarBehavior.floating,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        margin: const EdgeInsets.all(16),
                                      ),
                                    );
                                  } else {
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Failed to submit report. Please try again.',
                                        ),
                                        backgroundColor: AppTheme.red500,
                                        behavior: SnackBarBehavior.floating,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        margin: const EdgeInsets.all(16),
                                      ),
                                    );
                                  }
                                },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.maroon,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 15),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(13),
                            ),
                          ),
                          child: Text(
                            submitting ? 'Submitting...' : 'Submit Report',
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _contentType(String extension) {
    switch (extension.toLowerCase()) {
      case 'pdf':
        return 'application/pdf';
      case 'doc':
        return 'application/msword';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      default:
        return 'application/octet-stream';
    }
  }

  /// Closes the bottom sheet [sheetContext] belongs to, only if it is still
  /// the one on top: not another route, if it was dismissed while saving.
  void _closeSheet(BuildContext sheetContext) {
    if (sheetContext.mounted &&
        ModalRoute.of(sheetContext)?.isCurrent == true) {
      Navigator.pop(sheetContext);
    }
  }

  void _showReviewDialog(BuildContext context, AppState state, Report report) {
    final feedbackCtrl = TextEditingController(text: report.feedback ?? '');
    // Set while an approval or rejection saves: the other does nothing, so
    // the two can't race.
    var deciding = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            14,
            24,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppTheme.slate200,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: AppTheme.maroon50,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.rate_review_rounded,
                      color: AppTheme.maroon,
                      size: 19,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'Review Report',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.slate900,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.pop(context),
                    style: IconButton.styleFrom(
                      backgroundColor: AppTheme.slate100,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      report.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                        color: AppTheme.slate800,
                      ),
                    ),
                  ),
                  StatusBadge.fromStatus(report.status),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  const Icon(
                    Icons.person_rounded,
                    size: 13,
                    color: AppTheme.slate400,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'By ${report.studentName}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.slate500,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.slate50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.slate200),
                ),
                child: Text(
                  report.content,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.slate700,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: feedbackCtrl,
                maxLines: 3,
                decoration: InputDecoration(
                  labelText: 'Feedback (optional)',
                  alignLabelWithHint: true,
                  filled: true,
                  fillColor: AppTheme.slate50,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppTheme.slate200),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppTheme.slate200),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: AppTheme.maroon,
                      width: 1.6,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: AsyncButton(
                      kind: AsyncButtonKind.outlined,
                      confirm: () async =>
                          !deciding &&
                          await showConfirmDialog(
                            context,
                            title: 'Reject this report?',
                            message:
                                '"${report.title}" by ${report.studentName} '
                                'will be marked as rejected'
                                '${feedbackCtrl.text.trim().isEmpty ? '' : ', with your feedback'}.'
                                ' It won\'t count toward their evaluation or '
                                'payroll.',
                            confirmLabel: 'Reject',
                          ),
                      onPressed: () async {
                        if (!context.mounted || deciding) return;
                        deciding = true;
                        final bool ok;
                        try {
                          ok = await state.updateReportStatus(
                            report.id,
                            'Rejected',
                            feedback: feedbackCtrl.text.trim(),
                          );
                        } finally {
                          deciding = false;
                        }
                        _closeSheet(sheetContext);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? 'Report rejected'
                                  : 'Failed to reject report',
                            ),
                            backgroundColor: ok
                                ? AppTheme.red500
                                : AppTheme.red500,
                            duration: const Duration(seconds: 2),
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            margin: const EdgeInsets.all(16),
                          ),
                        );
                      },
                      icon: Icons.close_rounded,
                      iconSize: 17,
                      label: 'Reject',
                      busyLabel: 'Rejecting…',
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.red500,
                        side: const BorderSide(
                          color: AppTheme.red500,
                          width: 1.4,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.emerald500.withValues(alpha: 0.3),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: AsyncButton(
                        confirm: () async =>
                            !deciding &&
                            await showConfirmDialog(
                              context,
                              title: 'Approve this report?',
                              message:
                                  '"${report.title}" by ${report.studentName} '
                                  'will count as an approved accomplishment '
                                  'report for their evaluation and payroll.',
                              confirmLabel: 'Approve',
                              confirmColor: AppTheme.emerald500,
                            ),
                        onPressed: () async {
                          if (!context.mounted || deciding) return;
                          deciding = true;
                          final bool ok;
                          try {
                            ok = await state.updateReportStatus(
                              report.id,
                              'Approved',
                              feedback: feedbackCtrl.text.trim(),
                            );
                          } finally {
                            deciding = false;
                          }
                          _closeSheet(sheetContext);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Report approved'
                                    : 'Failed to approve report',
                              ),
                              backgroundColor: ok
                                  ? AppTheme.emerald500
                                  : AppTheme.red500,
                              duration: const Duration(seconds: 2),
                              behavior: SnackBarBehavior.floating,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              margin: const EdgeInsets.all(16),
                            ),
                          );
                        },
                        icon: Icons.check_rounded,
                        iconSize: 18,
                        label: 'Approve',
                        busyLabel: 'Approving…',
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.emerald500,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showSendToHeadDialog(
    BuildContext context,
    AppState state,
    Report report,
  ) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              24,
              14,
              24,
              MediaQuery.of(context).viewInsets.bottom + 24,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppTheme.slate200,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: AppTheme.maroon50,
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(
                        Icons.send_rounded,
                        color: AppTheme.maroon,
                        size: 19,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'Send to Head',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.slate900,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(context),
                      style: IconButton.styleFrom(
                        backgroundColor: AppTheme.slate100,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Forward the approved report "${report.title}" by ${report.studentName} to the Head'
                  '${report.attachments.isNotEmpty ? ', along with its attached document${report.attachments.length > 1 ? 's' : ''}' : ''}.'
                  '\n\nTo also send the evaluated file or the DTR/Accomplishment report, use the "Send to Head" option on the Performance Evaluation or DTR/Accomplishment Report screens — no need to re-upload them here.',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.slate500,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.maroon.withValues(alpha: 0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: AsyncButton(
                      onPressed: () async {
                        bool ok = false;
                        String? errorText;
                        try {
                          ok = await state.sendReportToHead(report.id);
                        } catch (e) {
                          errorText = '$e';
                        }
                        _closeSheet(context);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Report sent to Head'
                                    : 'Failed to send report to Head'
                                          '${errorText != null ? ': $errorText' : ''}',
                              ),
                              backgroundColor: ok
                                  ? AppTheme.emerald500
                                  : AppTheme.red500,
                              duration: const Duration(seconds: 4),
                              behavior: SnackBarBehavior.floating,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              margin: const EdgeInsets.all(16),
                            ),
                          );
                        }
                      },
                      icon: Icons.send_rounded,
                      iconSize: 17,
                      label: 'Send to Head',
                      busyLabel: 'Sending…',
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.maroon,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: AppTheme.slate200,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ReportCard extends StatefulWidget {
  final Report report;
  final String role;
  final VoidCallback? onReview;
  final VoidCallback? onSendToHead;
  final VoidCallback? onResubmit;

  const _ReportCard({
    required this.report,
    required this.role,
    this.onReview,
    this.onSendToHead,
    this.onResubmit,
  });

  @override
  State<_ReportCard> createState() => _ReportCardState();
}

class _ReportCardState extends State<_ReportCard> {
  bool _downloading = false;

  Report get report => widget.report;
  String get role => widget.role;
  VoidCallback? get onReview => widget.onReview;
  VoidCallback? get onSendToHead => widget.onSendToHead;
  VoidCallback? get onResubmit => widget.onResubmit;

  Color get _statusColor {
    switch (report.status) {
      case 'Approved':
        return AppTheme.emerald500;
      case 'Rejected':
        return AppTheme.red500;
      default:
        return AppTheme.amber500;
    }
  }

  IconData get _statusIcon {
    switch (report.status) {
      case 'Approved':
        return Icons.check_circle_rounded;
      case 'Rejected':
        return Icons.cancel_rounded;
      default:
        return Icons.hourglass_top_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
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
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        // A status rail down the side rather than a full-width bar across
        // the top: it reads just as fast in a stack of cards without
        // painting a saturated band over every one of them.
        //
        // The rail is positioned rather than a Row child, because the card
        // is laid out inside a scroll view: a Row that stretched its
        // children would hand the rail an unbounded height.
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(19, 16, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          report.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: AppTheme.slate900,
                            letterSpacing: -0.1,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _statusColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: _statusColor.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(_statusIcon, size: 12, color: _statusColor),
                            const SizedBox(width: 4),
                            Text(
                              report.status,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: _statusColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Name and date sit side by side when they fit, the date
                  // drops to the next line on a narrow phone.
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.person_rounded,
                            size: 13,
                            color: AppTheme.slate400,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              report.studentName,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.slate500,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (report.submittedAt != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.calendar_today_rounded,
                              size: 12,
                              color: AppTheme.slate400,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              report.submittedAt!,
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.slate500,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    report.content,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.slate500,
                      height: 1.35,
                    ),
                  ),
                  if (report.attachments.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: AppTheme.slate50,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: AppTheme.slate200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: report.attachments
                            .map(
                              (attachment) => Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(5),
                                      decoration: BoxDecoration(
                                        color: AppTheme.maroon50,
                                        borderRadius: BorderRadius.circular(7),
                                      ),
                                      child: const Icon(
                                        Icons.attach_file_rounded,
                                        size: 13,
                                        color: AppTheme.maroon,
                                      ),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(
                                        attachment.fileName,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AppTheme.slate600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    ElevatedButton.icon(
                                      onPressed: _downloading
                                          ? null
                                          : () async {
                                              setState(
                                                () => _downloading = true,
                                              );
                                              try {
                                                final url =
                                                    await SupabaseStorageService
                                                        .instance
                                                        .getDocumentUrl(
                                                          attachment
                                                              .storagePath,
                                                        );
                                                final opened = await launchUrl(
                                                  Uri.parse(url),
                                                  mode: LaunchMode
                                                      .externalApplication,
                                                );
                                                if (!opened &&
                                                    context.mounted) {
                                                  ScaffoldMessenger.of(
                                                    context,
                                                  ).showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        'Unable to open document',
                                                      ),
                                                      backgroundColor:
                                                          AppTheme.red500,
                                                      behavior: SnackBarBehavior
                                                          .floating,
                                                      shape: RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              10,
                                                            ),
                                                      ),
                                                      margin:
                                                          const EdgeInsets.all(
                                                            16,
                                                          ),
                                                    ),
                                                  );
                                                }
                                              } catch (error) {
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(
                                                    context,
                                                  ).showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        'Unable to open document: $error',
                                                      ),
                                                      backgroundColor:
                                                          AppTheme.red500,
                                                      behavior: SnackBarBehavior
                                                          .floating,
                                                      shape: RoundedRectangleBorder(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              10,
                                                            ),
                                                      ),
                                                      margin:
                                                          const EdgeInsets.all(
                                                            16,
                                                          ),
                                                    ),
                                                  );
                                                }
                                              } finally {
                                                if (mounted) {
                                                  setState(
                                                    () => _downloading = false,
                                                  );
                                                }
                                              }
                                            },
                                      icon: _downloading
                                          ? const SizedBox(
                                              width: 13,
                                              height: 13,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                valueColor:
                                                    AlwaysStoppedAnimation(
                                                      AppTheme.maroon,
                                                    ),
                                              ),
                                            )
                                          : const Icon(
                                              Icons.download_outlined,
                                              size: 13,
                                            ),
                                      label: Text(
                                        _downloading
                                            ? 'Downloading...'
                                            : 'Download',
                                      ),
                                      // Tonal, not solid: downloading an
                                      // attachment is a secondary action and
                                      // shouldn't outshout Review.
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppTheme.maroon50,
                                        foregroundColor: AppTheme.maroon,
                                        disabledBackgroundColor:
                                            AppTheme.slate100,
                                        disabledForegroundColor:
                                            AppTheme.slate400,
                                        elevation: 0,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                        textStyle: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 10,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ],
                  if (report.feedback != null &&
                      report.feedback!.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppTheme.gold50,
                            AppTheme.gold50.withValues(alpha: 0.5),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: AppTheme.gold100),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: const Icon(
                              Icons.comment_rounded,
                              size: 13,
                              color: AppTheme.gold400,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              report.feedback!,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: AppTheme.slate700,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (report.reviewSummary != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      report.reviewSummary!,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.slate500,
                      ),
                    ),
                  ],
                  if (onResubmit != null) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: onResubmit,
                      icon: const Icon(Icons.edit_note_rounded, size: 18),
                      label: const Text('Submit a corrected report'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.maroon,
                        side: const BorderSide(color: AppTheme.maroon),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                        textStyle: const TextStyle(
                          fontFamily: 'Inter',
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                  if (report.sentToHead && role != 'Student Assistant') ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: AppTheme.emerald500.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(
                          color: AppTheme.emerald500.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            size: 14,
                            color: AppTheme.emerald500,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            report.sentToHeadAt != null
                                ? 'Sent to Head on ${report.sentToHeadAt}'
                                : 'Sent to Head',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.emerald500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (onReview != null && report.status == 'Pending') ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: onReview,
                        icon: const Icon(Icons.rate_review_rounded, size: 16),
                        label: const Text('Review'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.maroon,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ],
                  if (onSendToHead != null &&
                      report.status == 'Approved' &&
                      !report.sentToHead) ...[
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: onSendToHead,
                        icon: const Icon(Icons.send_rounded, size: 16),
                        label: const Text('Send to Head'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.maroon,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(11),
                          ),
                          textStyle: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 3,
              child: ColoredBox(color: _statusColor),
            ),
          ],
        ),
      ),
    );
  }
}
