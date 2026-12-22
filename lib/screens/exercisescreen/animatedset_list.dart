import 'package:material_ui/material_ui.dart';
import 'package:motor/motor.dart';

/// Scrollable reversed set list shared by Strength, Cardio, and Stretch
/// exercise screens that animates newly logged sets sliding in from the top
/// using `motor`'s spring physics while pushing previous sets smoothly down.
///
/// Only genuinely new sets added while the list is mounted animate in; opening
/// an exercise or switching superset cards displays existing sets immediately
/// without replaying entrance motions.
class AnimatedSetList<T> extends StatefulWidget {
  /// Creates an [AnimatedSetList].
  const AnimatedSetList({
    required this.exerciseId,
    required this.items,
    required this.itemBuilder,
    this.padding = const EdgeInsets.fromLTRB(16, 0, 16, 16),
    super.key,
  });

  /// Identifier of the active exercise; changing it resets seen-set tracking
  /// so switching between exercises or superset cards never replays animations.
  final int exerciseId;

  /// Chronological list of logged sets (rendered newest-first).
  final List<T> items;

  /// Builds the card widget for a set given its 1-based `displayIndex` and
  /// chronological `originalIndex`.
  final Widget Function(
    BuildContext context,
    T item,
    int displayIndex,
    int originalIndex,
  )
  itemBuilder;

  /// Padding applied to the underlying [ListView].
  final EdgeInsetsGeometry padding;

  @override
  State<AnimatedSetList<T>> createState() => _AnimatedSetListState<T>();
}

class _AnimatedSetListState<T> extends State<AnimatedSetList<T>> {
  int _nextId = 0;
  List<int> _itemIds = <int>[];
  final Set<int> _animatedIds = <int>{};

  @override
  void initState() {
    super.initState();
    _resetTracking(widget.items.length);
  }

  void _resetTracking(int count) {
    _animatedIds.clear();
    _itemIds = List<int>.generate(count, (_) => _nextId++);
  }

  @override
  void didUpdateWidget(covariant AnimatedSetList<T> oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Switched to another exercise or superset partner: show existing sets
    // statically without replaying entrance springs.
    if (widget.exerciseId != oldWidget.exerciseId) {
      _resetTracking(widget.items.length);
      return;
    }

    final int newLen = widget.items.length;
    final int oldLen = _itemIds.length;

    if (newLen > oldLen) {
      // One or more sets were appended: assign fresh IDs and mark them for
      // the spring slide-in animation.
      for (int i = oldLen; i < newLen; i++) {
        final int id = _nextId++;
        _itemIds.add(id);
        _animatedIds.add(id);
      }
    } else if (newLen < oldLen) {
      // A set was deleted: trim excess IDs without re-animating remaining rows.
      _itemIds = _itemIds.sublist(0, newLen);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: widget.padding,
      itemCount: widget.items.length,
      itemBuilder: (BuildContext context, int index) {
        final int displayIndex = widget.items.length - index;
        final int originalIndex = widget.items.length - 1 - index;
        final T item = widget.items[originalIndex];
        final int itemId = _itemIds[originalIndex];
        final bool shouldAnimate = _animatedIds.contains(itemId);

        final Widget card = widget.itemBuilder(
          context,
          item,
          displayIndex,
          originalIndex,
        );

        return _SetEntranceItem(
          key: ValueKey<String>('ex_${widget.exerciseId}_set_$itemId'),
          animate: shouldAnimate,
          child: card,
        );
      },
    );
  }
}

class _SetEntranceItem extends StatelessWidget {
  const _SetEntranceItem({
    required this.animate,
    required this.child,
    super.key,
  });

  final bool animate;
  final Widget child;

  static const Motion _insertMotion = Motion.snappySpring(
    duration: Duration(milliseconds: 360),
    extraBounce: 0.1,
  );

  @override
  Widget build(BuildContext context) {
    if (!animate) return child;

    return SingleMotionBuilder(
      from: 0,
      value: 1,
      motion: _insertMotion,
      child: child,
      builder: (BuildContext context, double value, Widget? builtChild) {
        final double clamped = value.clamp(0.0, 1.0);
        return ClipRect(
          child: Align(
            alignment: Alignment.bottomCenter,
            heightFactor: clamped,
            child: Opacity(
              opacity: clamped,
              child: Transform.translate(
                // Slide smoothly down from above as the card expands,
                // physically pushing older sets downward.
                offset: Offset(0, (1 - value) * -28),
                child: builtChild,
              ),
            ),
          ),
        );
      },
    );
  }
}
