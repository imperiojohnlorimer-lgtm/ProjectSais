import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_state.dart';
import '../models/models.dart';
import '../services/supabase_storage_service.dart';
import '../theme/app_snackbar.dart';
import '../theme/app_theme.dart';
import '../utils/file_names.dart';
import 'dashboard_widgets.dart';
import 'document_preview.dart';

// ─── Student Assistant: My Pay ─────────────────────────
// On the dashboard (with a link) and on the My Pay page.

/// This month's verified hours against the monthly minimum, what the Head
/// has checked or returned among the requirements that hold up pay, and the
/// latest payout. Everything on it is the student's own.
class MyPayCard extends StatelessWidget {
  /// Opens the My Pay page (the dashboard's card links to it); null on the
  /// page itself.
  final VoidCallback? onOpenPage;

  const MyPayCard({super.key, this.onOpenPage});

  @override
  Widget build(BuildContext context) {
    final pay = context.watch<AppState>().myPay;
    if (pay == null) return const SizedBox.shrink();

    final progress = (pay.hoursThisMonth / pay.minimumHours).clamp(0.0, 1.0);
    final hours = pay.hoursThisMonth.toStringAsFixed(1);
    final minimum = pay.minimumHours.toStringAsFixed(0);

    return DashboardSectionCard(
      title: 'My Pay',
      subtitle: pay.monthLabel,
      actionLabel: onOpenPage == null ? null : 'Open My Pay',
      onAction: onOpenPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            pay.reachedMinimum
                ? '$hours hours verified · the $minimum-hour minimum is met'
                : '$hours of $minimum hours verified · ${pay.hoursToGo.toStringAsFixed(1)} to go',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.slate800,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: progress,
              minHeight: 8,
              backgroundColor: AppTheme.slate100,
              color: pay.reachedMinimum ? AppTheme.emerald500 : AppTheme.maroon,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Pay is for 25 to 40 hours a month. Hours from missed time-outs '
            'and archived records don\'t count.',
            style: const TextStyle(fontSize: 11.5, color: AppTheme.slate500),
          ),
          if (pay.showsEstimate) ...[
            const SizedBox(height: 10),
            Text(
              'Estimated pay so far: ₱${pay.estimatedPay.toStringAsFixed(2)}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.slate800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              // Two decimals, so the sum shown adds up to the amount.
              '${pay.overMaximum ? '${pay.maximumHours.toStringAsFixed(2)} of ${pay.payHoursThisMonth.toStringAsFixed(2)} hours counted' : '${pay.payHoursThisMonth.toStringAsFixed(2)} hours'}'
              ' × ₱${PayrollRecord.ratePerHour.toStringAsFixed(2)} an hour. '
              'The final amount is set when the payroll is approved.',
              style: const TextStyle(fontSize: 11.5, color: AppTheme.slate500),
            ),
            if (pay.semesterLabel.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'This semester so far: '
                '₱${pay.estimatedSemesterPay.toStringAsFixed(2)}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.slate800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${pay.semesterPayableHours.toStringAsFixed(2)} hours in the '
                '${pay.semesterLabel} (at most '
                '${pay.maximumHours.toStringAsFixed(0)} a month) × '
                '₱${PayrollRecord.ratePerHour.toStringAsFixed(2)}. The payroll '
                'pays the whole semester at once.',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.slate500,
                ),
              ),
            ],
          ] else if (pay.leftOut) ...[
            const SizedBox(height: 10),
            const Text(
              'The Head left you out of this term\'s payroll, so no pay is '
              'estimated.',
              style: TextStyle(fontSize: 12, color: AppTheme.slate600),
            ),
          ],
          const SizedBox(height: 14),
          const Text(
            'Checked by the Head before your pay is approved',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppTheme.slate600,
            ),
          ),
          const SizedBox(height: 6),
          for (final item in pay.items) _MyPayItemRow(item: item),
          if (pay.approved != null || pay.lastReleased != null) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Divider(height: 1, color: AppTheme.slate100),
            ),
            if (pay.approved != null)
              _payLine(
                Icons.hourglass_top_rounded,
                AppTheme.amber500,
                'Approved, being released: ${pay.approved!.periodLabel} · '
                '₱${pay.approved!.grossPay.toStringAsFixed(2)}',
              ),
            if (pay.lastReleased != null)
              _payLine(
                Icons.payments_rounded,
                AppTheme.emerald500,
                'Last pay: ${pay.lastReleased!.periodLabel} · '
                '₱${pay.lastReleased!.grossPay.toStringAsFixed(2)}'
                '${pay.lastReleased!.releasedAt == null ? '' : ', released ${pay.lastReleased!.releasedAt}'}',
              ),
          ],
        ],
      ),
    );
  }

  static Widget _payLine(IconData icon, Color color, String text) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(fontSize: 12.5, color: AppTheme.slate700),
          ),
        ),
      ],
    ),
  );
}

class _MyPayItemRow extends StatelessWidget {
  final MyPayItem item;
  const _MyPayItemRow({required this.item});

  @override
  Widget build(BuildContext context) {
    final (icon, color, status) = item.isChecked
        ? (Icons.check_circle_rounded, AppTheme.emerald500, 'Checked')
        : item.isReturned
        ? (Icons.undo_rounded, AppTheme.red500, 'Returned')
        : (Icons.radio_button_unchecked, AppTheme.slate400, 'Not checked yet');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  item.label,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.slate800,
                  ),
                ),
              ),
              Text(
                status,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
          if (item.isReturned && (item.note ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 24, top: 2),
              child: Text(
                'Reason: ${item.note}',
                style: const TextStyle(fontSize: 12, color: AppTheme.red500),
              ),
            ),
          if (item.studentSends && item.isReturned)
            Padding(
              padding: const EdgeInsets.only(left: 24, top: 6),
              child: item.sentCorrection
                  ? const _SentCopyLine()
                  : const _SendCorrectionButton(),
            ),
        ],
      ),
    );
  }
}

/// Sends a corrected copy of the application requirements the Head
/// returned: picks a file, uploads it to the student's own folder, and
/// tells the Head (AppState.sendPayrollCorrection).
class _SendCorrectionButton extends StatefulWidget {
  const _SendCorrectionButton();

  @override
  State<_SendCorrectionButton> createState() => _SendCorrectionButtonState();
}

class _SendCorrectionButtonState extends State<_SendCorrectionButton> {
  bool _sending = false;

  Future<void> _send() async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'docx', 'doc', 'jpg', 'jpeg', 'png'],
        withData: true,
      );
    } catch (_) {
      picked = null;
    }
    final file = picked == null || picked.files.isEmpty
        ? null
        : picked.files.single;
    final bytes = file?.bytes;
    if (file == null || bytes == null || bytes.isEmpty) return;
    if (!mounted) return;
    // Make sure it's the right file before it goes.
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Send this file?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              file.name,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              '${(bytes.length / 1024).toStringAsFixed(0)} KB',
              style: const TextStyle(fontSize: 12, color: AppTheme.slate500),
            ),
            const SizedBox(height: 10),
            const Text(
              'It goes to the Head as your corrected application '
              'requirements. Preview it first to make sure it\'s the right one.',
              style: TextStyle(fontSize: 12.5, color: AppTheme.slate600),
            ),
          ],
        ),
        actions: [
          TextButton.icon(
            onPressed: () => showDocumentPreview(
              dialogContext,
              fileName: file.name,
              bytes: bytes,
            ),
            icon: const Icon(Icons.visibility_outlined, size: 16),
            label: const Text('Preview'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _sending = true);
    try {
      final uid = state.currentUser?.id ?? 'user';
      final path = payrollCorrectionPath(uid, file.name);
      await SupabaseStorageService.instance.uploadDocument(
        bytes: bytes,
        path: path,
        contentType: SupabaseStorageService.contentTypeForExtension(
          (file.extension ?? '').toLowerCase(),
        ),
      );
      final problem = await state.sendPayrollCorrection(
        fileName: file.name,
        storagePath: path,
      );
      AppSnackBar.showWithMessenger(
        messenger,
        problem ?? 'Sent. The Head will check your corrected copy.',
        type: problem == null ? SnackType.success : SnackType.error,
      );
    } catch (e) {
      AppSnackBar.showWithMessenger(
        messenger,
        e is FormatException
            ? e.message
            : 'Could not send the file. Check your connection and try again.',
        type: SnackType.error,
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: _sending ? null : _send,
    icon: _sending
        ? const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.upload_file_outlined, size: 16),
    label: Text(_sending ? 'Sending…' : 'Upload corrected copy'),
    style: OutlinedButton.styleFrom(
      foregroundColor: AppTheme.maroon,
      side: const BorderSide(color: AppTheme.maroon200),
      visualDensity: VisualDensity.compact,
    ),
  );
}

/// "Corrected copy sent", with View and Take back while the Head hasn't
/// decided on it.
class _SentCopyLine extends StatefulWidget {
  const _SentCopyLine();

  @override
  State<_SentCopyLine> createState() => _SentCopyLineState();
}

class _SentCopyLineState extends State<_SentCopyLine> {
  bool _working = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final copy = state.myPayrollCorrections.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          copy == null
              ? 'Corrected copy sent: waiting for the Head.'
              : 'Corrected copy sent (${copy.fileName}): waiting for the Head.',
          style: const TextStyle(
            fontSize: 12,
            color: AppTheme.blue500,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (copy != null)
          Wrap(
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: () => viewPayrollCorrection(context, copy),
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: const Text('View'),
              ),
              if (state.canWithdrawPayrollCorrection(copy))
                TextButton.icon(
                  onPressed: _working ? null : () => _takeBack(state, copy),
                  icon: const Icon(Icons.undo_rounded, size: 16),
                  label: Text(_working ? 'Taking back…' : 'Take back'),
                  style: TextButton.styleFrom(foregroundColor: AppTheme.red500),
                ),
            ],
          ),
      ],
    );
  }

  Future<void> _takeBack(AppState state, PayrollCorrection copy) async {
    final messenger = ScaffoldMessenger.of(context);
    final sure = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Take this copy back?'),
        content: Text(
          '${copy.fileName} is withdrawn and the Head no longer sees it. You '
          'can then send the right file.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Take back'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _working = true);
    final problem = await state.withdrawPayrollCorrection(copy);
    if (mounted) setState(() => _working = false);
    AppSnackBar.showWithMessenger(
      messenger,
      problem ?? 'Taken back. You can send the right file now.',
      type: problem == null ? SnackType.success : SnackType.error,
    );
  }
}

/// Shows a corrected copy the student sent.
Future<void> viewPayrollCorrection(
  BuildContext context,
  PayrollCorrection copy,
) => showDocumentPreview(
  context,
  fileName: previewFileName(copy.fileName, storagePath: copy.storagePath),
  storagePath: copy.storagePath,
);

/// The files behind the Student Assistant's pay: what they were hired with
/// (their application's files) and the corrected copies they sent, each to
/// view. On the My Pay page.
class MyPayFilesCard extends StatelessWidget {
  const MyPayFilesCard({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final me = state.currentUser?.id;
    final hiredFrom = [
      for (final a in state.applications)
        if (a.applicantId == me && a.isApproved) a,
    ]..sort((a, b) => b.appliedAt.compareTo(a.appliedAt));
    // Only the files they uploaded: the Endorsement Letter and Contract
    // are kept in the Head's folder, which a student can't open.
    bool uploadedByMe(ApplicationDocument doc) {
      final path =
          doc.storagePath ??
          SupabaseStorageService.pathFromSignedUrl(doc.downloadUrl);
      if (path == null) return true;
      final parts = path.split('/');
      return parts.length > 1 && parts[1] == me;
    }

    final docs = [
      for (final doc
          in hiredFrom.firstOrNull?.submittedDocuments ??
              const <ApplicationDocument>[])
        if (uploadedByMe(doc)) doc,
    ];
    final copies = state.myPayrollCorrections;
    return DashboardSectionCard(
      title: 'Your files',
      subtitle: 'What the Head checks for your pay',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (copies.isNotEmpty) ...[
            const Text(
              'CORRECTED COPIES YOU SENT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppTheme.slate500,
                letterSpacing: 0.4,
              ),
            ),
            for (final copy in copies)
              _fileRow(
                context,
                icon: Icons.upload_file_outlined,
                title: copy.fileName,
                subtitle: copy.uploadedAt == null
                    ? 'Sending…'
                    : 'Sent ${state.philippineToday(copy.uploadedAt)}',
                onView: () => viewPayrollCorrection(context, copy),
                trailing: state.canWithdrawPayrollCorrection(copy)
                    ? const Text(
                        'Can be taken back',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.slate500,
                        ),
                      )
                    : null,
              ),
            const SizedBox(height: 12),
          ],
          const Text(
            'FROM YOUR APPLICATION',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.slate500,
              letterSpacing: 0.4,
            ),
          ),
          if (docs.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'No files from an approved application.',
                style: TextStyle(fontSize: 12.5, color: AppTheme.slate500),
              ),
            )
          else
            for (final doc in docs)
              _fileRow(
                context,
                icon: Icons.insert_drive_file_outlined,
                title: doc.requirementName.isNotEmpty
                    ? doc.requirementName.split('::').first
                    : doc.fileName,
                subtitle: doc.fileName,
                onView:
                    (doc.storagePath ?? '').isEmpty &&
                        (doc.downloadUrl ?? '').isEmpty
                    ? null
                    : () => showDocumentPreview(
                        context,
                        fileName: previewFileName(
                          doc.fileName,
                          storagePath: doc.storagePath,
                          storedUrl: doc.downloadUrl,
                        ),
                        storagePath: doc.storagePath,
                        storedUrl: doc.downloadUrl,
                      ),
              ),
        ],
      ),
    );
  }

  Widget _fileRow(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    VoidCallback? onView,
    Widget? trailing,
  }) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      children: [
        Icon(icon, size: 18, color: AppTheme.maroon),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.slate800,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppTheme.slate500,
                ),
              ),
            ],
          ),
        ),
        ?trailing,
        if (onView != null)
          TextButton.icon(
            onPressed: onView,
            icon: const Icon(Icons.visibility_outlined, size: 16),
            label: const Text('View'),
          ),
      ],
    ),
  );
}
