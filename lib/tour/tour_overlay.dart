import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';
import 'tour_steps.dart';
import 'tour_targets.dart';

/// The tour on screen: the page dimmed, a cut-out with a gold ring around the
/// thing a step is about, and a bubble pointing at it with Back, Next and
/// Skip. A step with no target (or whose target never shows up) puts its
/// bubble in the middle instead, so the tour can't get stuck.
///
/// It measures the target after a frame, when the step changes, when the
/// window changes size and when a target registers late. Nothing animates,
/// so it also suits people who turn motion off, and a test can settle.
class TourOverlay extends StatefulWidget {
  const TourOverlay({
    super.key,
    required this.steps,
    required this.registry,
    required this.onClose,
  });

  final List<TourStep> steps;
  final TourTargetRegistry registry;

  /// Called on Done and on Skip (or Escape).
  final VoidCallback onClose;

  @override
  State<TourOverlay> createState() => _TourOverlayState();
}

class _TourOverlayState extends State<TourOverlay> {
  static const _arrow = 14.0;
  static const _gap = 16.0;
  static const _margin = 16.0;

  /// A guess at the bubble's height, for choosing which side of the target
  /// it fits on. Only the side depends on it, never where it is drawn.
  static const _bubbleHeight = 290.0;

  int _index = 0;

  /// The target's rectangle in this overlay's coordinates, once measured.
  Rect? _target;

  /// A step with a target waits (bubble hidden) until the target is found,
  /// or is given up on after [_tries] tries.
  bool _settling = true;
  int _tries = 0;
  Timer? _retry;
  bool _measureQueued = false;

  /// Owned here, and asked for focus after the first frame: an autofocus
  /// does nothing when something else (the Help button just tapped) holds
  /// focus, and then Escape and the arrow keys would never reach the tour.
  final _focus = FocusNode(debugLabel: 'tour');

  TourStep get _step => widget.steps[_index];
  bool get _isLast => _index == widget.steps.length - 1;

  @override
  void initState() {
    super.initState();
    widget.registry.addListener(_queueMeasure);
    _enterStep();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void didUpdateWidget(TourOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.registry != widget.registry) {
      oldWidget.registry.removeListener(_queueMeasure);
      widget.registry.addListener(_queueMeasure);
    }
    // The page redrawing hands over the same steps again: nothing to do but
    // measure. A phone turned sideways hands over different ones.
    final before = _index < oldWidget.steps.length
        ? oldWidget.steps[_index].target
        : null;
    if (_index >= widget.steps.length) _index = widget.steps.length - 1;
    if (before != _step.target ||
        oldWidget.steps.length != widget.steps.length) {
      _enterStep();
    } else {
      _queueMeasure();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The window changed size: the target has moved.
    _queueMeasure();
  }

  @override
  void dispose() {
    _retry?.cancel();
    widget.registry.removeListener(_queueMeasure);
    _focus.dispose();
    super.dispose();
  }

  void _enterStep() {
    _retry?.cancel();
    _tries = 0;
    final id = _step.target;
    // The last ring stays until the new one is measured (a frame), so the
    // screen doesn't flash dark between steps; but a target that isn't on
    // screen clears it.
    if (id == null || !widget.registry.has(id)) _target = null;
    _settling = id != null && _target == null;
    if (id != null) widget.registry.reveal(id);
    _queueMeasure();
  }

  void _queueMeasure() {
    if (_measureQueued) return;
    _measureQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _measureQueued = false;
      if (mounted) _measure();
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _measure() {
    final id = _step.target;
    if (id == null) {
      if (_settling || _target != null) {
        setState(() {
          _settling = false;
          _target = null;
        });
      }
      return;
    }
    final ancestor = context.findRenderObject();
    final rect = ancestor == null ? null : widget.registry.rectIn(id, ancestor);
    if (rect != null) {
      _retry?.cancel();
      if (_settling || rect != _target) {
        setState(() {
          _target = rect;
          _settling = false;
        });
      }
      return;
    }
    // Not on screen (yet): the page may still be building.
    if (_tries++ < 10) {
      _retry?.cancel();
      _retry = Timer(const Duration(milliseconds: 150), _queueMeasure);
    } else if (_settling || _target != null) {
      setState(() {
        _settling = false;
        _target = null;
      });
    }
  }

  void _go(int index) {
    if (index < 0 || index >= widget.steps.length) return;
    setState(() => _index = index);
    _enterStep();
  }

  void _next() => _isLast ? widget.onClose() : _go(_index + 1);

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      widget.onClose();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      _next();
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _go(_index - 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final hole = _target?.inflate(6);
    final waiting = _settling && _step.target != null;

    // BlockSemantics: a screen reader hears the tour, not the page behind it.
    return BlockSemantics(
      child: Material(
        type: MaterialType.transparency,
        child: Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: _onKey,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Takes every tap and scroll, so nothing behind the tour moves.
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {},
                  child: CustomPaint(painter: _ScrimPainter(hole)),
                ),
              ),
              if (!waiting) _placedBubble(size, hole),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placedBubble(Size size, Rect? hole) {
    final width = math.min(340.0, size.width - 2 * _margin);
    final step = _step;

    Widget card(_Side? side, double offset) => Semantics(
      container: true,
      liveRegion: true,
      child: _Bubble(
        width: width,
        maxHeight: size.height - 2 * _margin,
        side: side,
        arrowOffset: offset,
        title: step.title,
        body: step.body,
        index: _index,
        count: widget.steps.length,
        onBack: _index == 0 ? null : () => _go(_index - 1),
        onNext: _next,
        onSkip: widget.onClose,
      ),
    );

    if (hole == null) {
      return Center(child: card(null, 0));
    }

    final wide = size.width >= 900;
    // The sidebar is on the left of a wide screen: point from its right.
    if (wide &&
        hole.center.dx < 320 &&
        hole.right + _gap + _arrow + width + _margin <= size.width) {
      final top = (hole.center.dy - 80)
          .clamp(
            _margin,
            math.max(_margin, size.height - _margin - _bubbleHeight),
          )
          .toDouble();
      return Positioned(
        left: hole.right + _gap + _arrow / 2,
        top: top,
        child: card(
          _Side.right,
          (hole.center.dy - top).clamp(28.0, 150.0).toDouble(),
        ),
      );
    }

    final left = (hole.center.dx - width / 2)
        .clamp(_margin, math.max(_margin, size.width - _margin - width))
        .toDouble();
    final arrowX = (hole.center.dx - left).clamp(28.0, width - 28).toDouble();
    if (hole.bottom + _gap + _arrow + _bubbleHeight <= size.height) {
      return Positioned(
        left: left,
        top: hole.bottom + _gap + _arrow / 2,
        child: card(_Side.below, arrowX),
      );
    }
    if (hole.top - _gap - _arrow - _bubbleHeight >= 0) {
      return Positioned(
        left: left,
        bottom: size.height - hole.top + _gap + _arrow / 2,
        child: card(_Side.above, arrowX),
      );
    }
    // A target too big to put the bubble beside: the far edge, no arrow.
    final inTopHalf = hole.center.dy < size.height / 2;
    return Positioned(
      left: left,
      top: inTopHalf ? null : _margin + MediaQuery.viewPaddingOf(context).top,
      bottom: inTopHalf
          ? _margin + MediaQuery.viewPaddingOf(context).bottom
          : null,
      child: card(null, 0),
    );
  }
}

/// Which side of the bubble the target is on (where its arrow points from).
enum _Side { above, below, right }

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.width,
    required this.maxHeight,
    required this.side,
    required this.arrowOffset,
    required this.title,
    required this.body,
    required this.index,
    required this.count,
    required this.onBack,
    required this.onNext,
    required this.onSkip,
  });

  final double width;

  /// The card scrolls rather than overflow a short screen or a large font.
  final double maxHeight;

  /// Where the target is relative to the bubble: the arrow sits on that edge.
  /// Null: no arrow.
  final _Side? side;

  /// Along the edge: from the bubble's left for above and below, from its
  /// top for right.
  final double arrowOffset;
  final String title;
  final String body;
  final int index;
  final int count;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final last = index == count - 1;
    const arrowSize = _TourOverlayState._arrow;

    final arrow = switch (side) {
      null => null,
      // The bubble is below the target, so the arrow sits on its top edge.
      _Side.below => Positioned(
        top: -arrowSize / 2,
        left: arrowOffset - arrowSize / 2,
        child: const _ArrowSquare(),
      ),
      _Side.above => Positioned(
        bottom: -arrowSize / 2,
        left: arrowOffset - arrowSize / 2,
        child: const _ArrowSquare(),
      ),
      _Side.right => Positioned(
        left: -arrowSize / 2,
        top: arrowOffset - arrowSize / 2,
        child: const _ArrowSquare(),
      ),
    };

    return SizedBox(
      width: width,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ?arrow,
          DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxHeight),
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Step ${index + 1} of $count',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.slate500,
                                  letterSpacing: 0.3,
                                ),
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                for (var i = 0; i < count; i++)
                                  Container(
                                    width: i == index ? 14 : 6,
                                    height: 6,
                                    margin: const EdgeInsets.only(left: 4),
                                    decoration: BoxDecoration(
                                      color: i == index
                                          ? AppTheme.maroon
                                          : AppTheme.slate200,
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.maroon,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          body,
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.45,
                            color: AppTheme.slate700,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            if (!last)
                              TextButton(
                                key: const Key('tour-skip'),
                                onPressed: onSkip,
                                style: TextButton.styleFrom(
                                  foregroundColor: AppTheme.slate600,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                child: const Text(
                                  'Skip',
                                  style: TextStyle(fontFamily: 'Inter'),
                                ),
                              ),
                            const Spacer(),
                            if (onBack != null)
                              OutlinedButton(
                                key: const Key('tour-back'),
                                onPressed: onBack,
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppTheme.maroon,
                                  side: const BorderSide(
                                    color: AppTheme.maroon200,
                                  ),
                                ),
                                child: const Text(
                                  'Back',
                                  style: TextStyle(fontFamily: 'Inter'),
                                ),
                              ),
                            const SizedBox(width: 8),
                            FilledButton(
                              key: const Key('tour-next'),
                              onPressed: onNext,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppTheme.maroon,
                                foregroundColor: Colors.white,
                              ),
                              child: Text(
                                last ? 'Done' : 'Next',
                                style: const TextStyle(fontFamily: 'Inter'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The bubble's pointer: a white square turned 45 degrees, half hidden behind
/// the card, so a point sticks out toward the target.
class _ArrowSquare extends StatelessWidget {
  const _ArrowSquare();

  @override
  Widget build(BuildContext context) {
    const size = _TourOverlayState._arrow;
    return Transform.rotate(
      angle: math.pi / 4,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
    );
  }
}

/// The dimmed page with a rounded hole over [hole] and a gold ring on it.
class _ScrimPainter extends CustomPainter {
  _ScrimPainter(this.hole);

  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    var scrim = Path()..addRect(Offset.zero & size);
    RRect? ring;
    if (hole != null) {
      ring = RRect.fromRectAndRadius(hole!, const Radius.circular(12));
      scrim = Path.combine(
        PathOperation.difference,
        scrim,
        Path()..addRRect(ring),
      );
    }
    canvas.drawPath(scrim, Paint()..color = const Color(0xB30F172A));
    if (ring != null) {
      canvas.drawRRect(
        ring,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..color = AppTheme.gold400,
      );
    }
  }

  @override
  bool shouldRepaint(_ScrimPainter oldDelegate) => oldDelegate.hole != hole;
}
