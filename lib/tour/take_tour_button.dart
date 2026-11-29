import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_state.dart';

/// "Take the tour" for a Profile page: the way back to the tour on a phone,
/// where a student's header has no room for a Help button. Reopening it
/// saves nothing.
class TakeTourButton extends StatelessWidget {
  const TakeTourButton({super.key});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: context.read<AppState>().startTour,
        icon: const Icon(Icons.help_outline_rounded, size: 17),
        label: const Text('Take the tour'),
      ),
    );
  }
}
