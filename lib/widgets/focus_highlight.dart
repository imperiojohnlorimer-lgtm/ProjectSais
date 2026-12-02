import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Wraps the card a tapped notification is about: when [active], it scrolls
/// the card into view once it's laid out and lets a maroon glow around it
/// fade away, so the eye lands on it.
class FocusHighlight extends StatefulWidget {
  final bool active;
  final Widget child;

  /// The corner radius of the glow, matching the card's.
  final double radius;

  /// The space between the child's edge and the card's (a margin the card
  /// keeps inside itself), so the glow follows the card.
  final EdgeInsets inset;

  /// Called when the glow has faded: the page lets go of the item, so it
  /// isn't opened and highlighted again when its card is rebuilt.
  final VoidCallback? onDone;

  const FocusHighlight({
    super.key,
    required this.active,
    required this.child,
    this.radius = 14,
    this.inset = EdgeInsets.zero,
    this.onDone,
  });

  /// How long the glow takes to fade.
  static const fadeDuration = Duration(milliseconds: 2600);

  @override
  State<FocusHighlight> createState() => _FocusHighlightState();
}

class _FocusHighlightState extends State<FocusHighlight>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: FocusHighlight.fadeDuration,
    value: 1,
  );

  @override
  void initState() {
    super.initState();
    _glow.addStatusListener((status) {
      if (status == AnimationStatus.completed) widget.onDone?.call();
    });
    if (widget.active) _show();
  }

  @override
  void didUpdateWidget(FocusHighlight old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _show();
  }

  void _show() {
    _glow.value = 0;
    // A frame for the card (and one opened by the same tap) to lay out.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await Scrollable.ensureVisible(
        context,
        alignment: 0.1,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
      if (!mounted) return;
      _glow.forward(from: 0);
    });
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The child is never rebuilt or moved by the glow: the card keeps its
    // state (opened, typed text) while it fades.
    return CustomPaint(
      painter: _GlowPainter(_glow, widget.radius, widget.inset, shadow: true),
      foregroundPainter: _GlowPainter(
        _glow,
        widget.radius,
        widget.inset,
        shadow: false,
      ),
      child: widget.child,
    );
  }
}

/// The glow behind the card ([shadow]) or its outline in front.
class _GlowPainter extends CustomPainter {
  final Animation<double> glow;
  final double radius;
  final EdgeInsets inset;
  final bool shadow;

  _GlowPainter(this.glow, this.radius, this.inset, {required this.shadow})
    : super(repaint: glow);

  /// Full strength for the first part, then fading out.
  double get _strength {
    final t = glow.value;
    return (t < 0.35 ? 1.0 : 1 - (t - 0.35) / 0.65).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final strength = _strength;
    if (strength <= 0) return;
    final rect = RRect.fromRectAndRadius(
      inset.deflateRect(Offset.zero & size),
      Radius.circular(radius),
    );
    if (shadow) {
      canvas.drawRRect(
        rect.inflate(1),
        Paint()
          ..color = AppTheme.maroon.withValues(alpha: 0.30 * strength)
          ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 12),
      );
    } else {
      canvas.drawRRect(
        rect.deflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = AppTheme.maroon.withValues(alpha: 0.85 * strength),
      );
    }
  }

  @override
  bool shouldRepaint(_GlowPainter old) =>
      old.radius != radius || old.inset != inset || old.shadow != shadow;
}
