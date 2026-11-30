import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/app_state.dart';
import '../models/models.dart';
import '../models/rehire_answer.dart';
import '../theme/app_theme.dart';
import 'dashboard_widgets.dart';
import 'shared_widgets.dart';

/// The Student Assistant's dashboard card asking whether they want to
/// continue next term. The Head reads the answer on the Rehiring page, and
/// can't rehire someone who said no. It can be changed at any time.
class NextTermCard extends StatefulWidget {
  const NextTermCard({super.key});

  @override
  State<NextTermCard> createState() => _NextTermCardState();
}

class _NextTermCardState extends State<NextTermCard> {
  final _note = TextEditingController();

  /// Asking (or asking again) instead of showing the saved answer.
  bool _changing = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _answer(AppState state, bool wantsToContinue) async {
    if (_busy) return;
    // A "no" stops the Head from rehiring them, so it's asked twice; a "yes"
    // costs nothing (the Head still decides). Saying no again (a new note)
    // isn't asked again.
    if (!wantsToContinue && state.myRehireAnswer?.declined != true) {
      final term = state.defaultRehireTerm;
      final termLabel = RehireRecord.termLabelFor(
        term.academicYear,
        term.semester,
      );
      final sure = await showConfirmDialog(
        context,
        title: "Don't continue next term?",
        message:
            "You won't be rehired for $termLabel unless you change your "
            'answer before the term starts. The Head will be told.',
        confirmLabel: "Yes, I don't want to continue",
      );
      if (!sure || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final problem = await state.answerRehireQuestion(
      wantsToContinue: wantsToContinue,
      note: _note.text,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = problem;
      if (problem == null) _changing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final user = state.currentUser;
    // The term comes from the academic year settings: until they arrive, or
    // if they couldn't be read, it could name the wrong one.
    if (user == null ||
        user.role != 'Student Assistant' ||
        !state.isLoaded('Academic settings') ||
        state.failedLoads.contains('Academic settings') ||
        !state.isLoaded('My rehire answers') ||
        state.failedLoads.contains('My rehire answers')) {
      return const SizedBox.shrink();
    }

    final term = state.defaultRehireTerm;
    final termLabel = RehireRecord.termLabelFor(
      term.academicYear,
      term.semester,
    );
    final saved = state.myRehireAnswer;
    final asking = saved == null || _changing;

    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: DashboardSectionCard(
        title: 'Next Term',
        subtitle: termLabel,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (asking) ..._question(state) else ..._savedAnswer(state, saved),
            const SizedBox(height: 10),
            const Text(
              "Saying yes doesn't guarantee a place: the Head decides "
              'who is rehired.',
              style: TextStyle(fontSize: 11.5, color: AppTheme.slate500),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _question(AppState state) => [
    const Text(
      'Do you want to continue as a Student Assistant?',
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppTheme.slate800,
      ),
    ),
    const SizedBox(height: 10),
    TextField(
      controller: _note,
      enabled: !_busy,
      maxLength: RehireAnswer.maxNoteLength,
      maxLines: 2,
      minLines: 1,
      style: const TextStyle(
        fontFamily: 'Inter',
        fontSize: 13,
        color: AppTheme.slate800,
      ),
      decoration: const InputDecoration(
        hintText: 'A note for the Head (optional)',
        isDense: true,
        border: OutlineInputBorder(),
      ),
    ),
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ElevatedButton.icon(
          onPressed: _busy ? null : () => _answer(state, true),
          icon: _busy
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_rounded, size: 16),
          label: const Text('I want to continue'),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.maroon,
            foregroundColor: Colors.white,
            elevation: 0,
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
            ),
          ),
        ),
        OutlinedButton.icon(
          onPressed: _busy ? null : () => _answer(state, false),
          icon: const Icon(Icons.close_rounded, size: 16),
          label: const Text("I don't want to continue"),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.red500,
            side: const BorderSide(color: AppTheme.red500, width: 1.3),
            textStyle: const TextStyle(
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(11),
            ),
          ),
        ),
        if (_changing)
          TextButton(
            onPressed: _busy ? null : () => setState(() => _changing = false),
            child: const Text('Cancel'),
          ),
      ],
    ),
    if (_error != null) ...[
      const SizedBox(height: 8),
      Text(
        _error!,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: AppTheme.red500,
        ),
      ),
    ],
  ];

  List<Widget> _savedAnswer(AppState state, RehireAnswer saved) {
    final yes = saved.wantsToContinue;
    final color = yes ? AppTheme.emerald500 : AppTheme.red500;
    return [
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            yes ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: 18,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              yes
                  ? 'You told the Head you want to continue.'
                  : "You told the Head you don't want to continue.",
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      ),
      if (saved.note.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text(
          'Your note: ${saved.note}',
          style: const TextStyle(fontSize: 12.5, color: AppTheme.slate600),
        ),
      ],
      const SizedBox(height: 4),
      TextButton(
        onPressed: () => setState(() {
          _note.text = saved.note;
          _error = null;
          _changing = true;
        }),
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        child: const Text('Change my answer'),
      ),
    ];
  }
}
