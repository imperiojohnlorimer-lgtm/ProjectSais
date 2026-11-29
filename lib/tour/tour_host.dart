import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/app_state.dart';
import 'tour_overlay.dart';
import 'tour_steps.dart';
import 'tour_targets.dart';

/// Wraps a shell's whole `Scaffold` (its drawer and bottom bar too, so the
/// tour can point at them): gives the page below it a place to register the
/// things the tour points at, opens the tour by itself for a new account,
/// and draws it over everything while [AppState.tourOpen].
///
/// It watches the tour's own flags, so the shell needn't.
class TourHost extends StatefulWidget {
  const TourHost({super.key, required this.child});

  final Widget child;

  @override
  State<TourHost> createState() => _TourHostState();
}

class _TourHostState extends State<TourHost> {
  final _registry = TourTargetRegistry();
  bool _startQueued = false;

  @override
  void dispose() {
    _registry.dispose();
    super.dispose();
  }

  /// A new account's tour opens once its first screen is up. After a frame:
  /// a build can't change state.
  void _startWhenDue() {
    if (_startQueued) return;
    _startQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startQueued = false;
      if (mounted) context.read<AppState>().startTourIfDue();
    });
  }

  @override
  Widget build(BuildContext context) {
    final open = context.select<AppState, bool>((s) => s.tourOpen);
    final due = context.select<AppState, bool>((s) => s.tourShouldStart);
    final role = context.select<AppState, String>((s) => s.role);
    if (due) _startWhenDue();

    final isPhone = MediaQuery.sizeOf(context).width < 900;
    return TourTargets(
      registry: _registry,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Tab can't reach what the tour covers.
          ExcludeFocus(excluding: open, child: widget.child),
          if (open)
            TourOverlay(
              steps: tourStepsFor(role, isPhone: isPhone),
              registry: _registry,
              onClose: context.read<AppState>().finishTour,
            ),
        ],
      ),
    );
  }
}
