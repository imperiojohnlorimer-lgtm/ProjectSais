import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_state.dart';
import '../models/models.dart';
import '../theme/app_snackbar.dart';
import '../theme/app_theme.dart';
import 'shared_widgets.dart';

/// The Admin's "Clear unverified Student IDs": lists every account whose
/// Student ID the Head never checked, all ticked, and clears the ticked ones.
Future<void> showClearStudentIdsDialog(BuildContext context) =>
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ClearStudentIdsDialog(),
    );

class ClearStudentIdsDialog extends StatefulWidget {
  const ClearStudentIdsDialog({super.key});

  @override
  State<ClearStudentIdsDialog> createState() => _ClearStudentIdsDialogState();
}

class _ClearStudentIdsDialogState extends State<ClearStudentIdsDialog> {
  late final List<User> _accounts;
  late final Set<String> _ticked;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // Taken once: the list mustn't shift under the Admin's ticks.
    _accounts = context.read<AppState>().unverifiedStudentIdAccounts;
    _ticked = {for (final u in _accounts) u.id};
  }

  Future<void> _clear() async {
    final state = context.read<AppState>();
    // Only those still unverified are cleared (the Head may have checked
    // one meanwhile).
    final count = state.unverifiedStudentIdAccounts
        .where((u) => _ticked.contains(u.id))
        .length;
    setState(() {
      _busy = true;
      _error = null;
    });
    final problem = await state.clearUnverifiedStudentIds(_ticked);
    if (!mounted) return;
    if (problem != null) {
      setState(() {
        _busy = false;
        _error = problem;
      });
      return;
    }
    Navigator.pop(context);
    AppSnackBar.success(
      context,
      count == 1
          ? 'Cleared 1 Student ID.'
          : 'Cleared $count Student IDs.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final allTicked = _ticked.length == _accounts.length;
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 680),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LightDialogHeader(
              icon: Icons.badge_outlined,
              title: 'Clear unverified Student IDs',
              subtitle:
                  'A Student ID is verified when the Head checks it against '
                  'the school ID photo on an application. A cleared ID is '
                  'typed again on the student\'s next application. '
                  'Clearing can\'t be undone.',
              onClose: _busy ? null : () => Navigator.pop(context),
            ),
            if (_accounts.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Every Student ID on file has been checked.',
                  style: TextStyle(fontSize: 13.5, color: AppTheme.slate600),
                ),
              )
            else ...[
              CheckboxListTile(
                value: allTicked,
                onChanged: _busy
                    ? null
                    : (on) => setState(() {
                        _ticked
                          ..clear()
                          ..addAll(
                            on == true ? _accounts.map((u) => u.id) : [],
                          );
                      }),
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(
                  'Select all (${_accounts.length})',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Divider(height: 1, color: AppTheme.slate100),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final u in _accounts)
                      CheckboxListTile(
                        value: _ticked.contains(u.id),
                        onChanged: _busy
                            ? null
                            : (on) => setState(() {
                                on == true
                                    ? _ticked.add(u.id)
                                    : _ticked.remove(u.id);
                              }),
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          u.name,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          '${u.studentId!.trim()} • ${u.role}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.slate500,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: AppTheme.red500,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _busy ? null : () => Navigator.pop(context),
                    child: Text(_accounts.isEmpty ? 'Close' : 'Cancel'),
                  ),
                  if (_accounts.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: _busy || _ticked.isEmpty ? null : _clear,
                      icon: _busy
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.backspace_outlined, size: 16),
                      label: Text(
                        _busy
                            ? 'Clearing…'
                            : 'Clear ${_ticked.length} '
                                  '${_ticked.length == 1 ? 'ID' : 'IDs'}',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.red500,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
