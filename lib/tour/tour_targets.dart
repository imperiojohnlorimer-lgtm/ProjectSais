import 'package:flutter/material.dart';

/// Where the things the tour can point at are on screen.
///
/// A [TourTarget] puts its own `BuildContext` here under an id, and takes it
/// out again when it goes. Contexts rather than GlobalKeys, because a page
/// can be on screen twice for a moment (the old one fades out while the new
/// one fades in), and two widgets can't share a GlobalKey.
class TourTargetRegistry extends ChangeNotifier {
  final _targets = <String, BuildContext>{};

  void register(String id, BuildContext context) {
    _targets[id] = context;
    // A page that finishes building after the tour asked for it: the
    // overlay listens, and measures again after the frame.
    notifyListeners();
  }

  void unregister(String id, BuildContext context) {
    // A new widget may have taken the id before the old one is disposed.
    if (identical(_targets[id], context)) _targets.remove(id);
  }

  bool has(String id) => _targets[id]?.mounted ?? false;

  /// Scrolls the target to the middle of what it scrolls in (a long sidebar,
  /// a tall page) at once, unless it is already comfortably in the upper
  /// part of it: then nothing moves, so the sidebar doesn't jump on every
  /// step. (A target at the very bottom edge would leave no room for the
  /// bubble beside it.)
  void reveal(String id) {
    final context = _targets[id];
    if (context == null || !context.mounted) return;
    final scrollable = Scrollable.maybeOf(context);
    if (scrollable == null) return;
    final box = context.findRenderObject();
    final viewport = scrollable.context.findRenderObject();
    if (box is RenderBox &&
        box.attached &&
        viewport is RenderBox &&
        viewport.attached) {
      final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
      if (top >= 0 && top + box.size.height <= viewport.size.height * 0.7) {
        return;
      }
    }
    Scrollable.ensureVisible(context, alignment: 0.4);
  }

  /// The target's rectangle in [ancestor]'s coordinates, or null when it
  /// isn't built or laid out (or has no size).
  Rect? rectIn(String id, RenderObject ancestor) {
    final context = _targets[id];
    if (context == null || !context.mounted) return null;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    if (box.size.isEmpty) return null;
    final topLeft = box.localToGlobal(Offset.zero, ancestor: ancestor);
    return topLeft & box.size;
  }
}

/// Gives the widgets below it a [TourTargetRegistry] (see [TourHost]).
class TourTargets extends InheritedWidget {
  const TourTargets({super.key, required this.registry, required super.child});

  final TourTargetRegistry registry;

  /// The registry above [context], or null where there is no tour (a test
  /// that builds one page alone).
  static TourTargetRegistry? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TourTargets>()?.registry;

  @override
  bool updateShouldNotify(TourTargets oldWidget) =>
      registry != oldWidget.registry;
}

/// Marks [child] as something the tour can point at, under [id]. Without a
/// tour above it, it is just [child].
class TourTarget extends StatefulWidget {
  const TourTarget({super.key, required this.id, required this.child});

  final String id;
  final Widget child;

  @override
  State<TourTarget> createState() => _TourTargetState();
}

class _TourTargetState extends State<TourTarget> {
  TourTargetRegistry? _registry;

  @override
  void initState() {
    super.initState();
    _registry = TourTargets.maybeOf(context);
    _registry?.register(widget.id, context);
  }

  @override
  void didUpdateWidget(TourTarget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id != widget.id) {
      _registry?.unregister(oldWidget.id, context);
      _registry?.register(widget.id, context);
    }
  }

  @override
  void dispose() {
    _registry?.unregister(widget.id, context);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
