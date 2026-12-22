import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:motor/motor.dart';

/// Staggered spring entrance widget powered by `motor`, used by summary modals
/// to fade and optionally slide sections cleanly into view.
class MotionEntrance extends StatefulWidget {
  /// Creates a [MotionEntrance] wrapping [child].
  const MotionEntrance({
    required this.child,
    this.delay = Duration.zero,
    this.slideY = 0,
    this.duration = const Duration(milliseconds: 400),
    super.key,
  });

  /// Content revealed by the entrance spring.
  final Widget child;

  /// Optional stagger delay before triggering the spring.
  final Duration delay;

  /// Fractional vertical offset at the start of the motion (e.g. `0.1` slides
  /// up by 10% of the widget's height; `0` fades in place).
  final double slideY;

  /// Perceptual duration of the smooth spring motion.
  final Duration duration;

  @override
  State<MotionEntrance> createState() => _MotionEntranceState();
}

class _MotionEntranceState extends State<MotionEntrance> {
  Timer? _delayTimer;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    if (widget.delay == Duration.zero) {
      _visible = true;
    } else {
      _delayTimer = Timer(widget.delay, () {
        if (mounted) {
          setState(() => _visible = true);
        }
      });
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SingleMotionBuilder(
      from: 0,
      value: _visible ? 1 : 0,
      motion: Motion.smoothSpring(duration: widget.duration),
      child: widget.child,
      builder: (BuildContext context, double progress, Widget? child) {
        final double clamped = progress.clamp(0.0, 1.0);
        Widget result = Opacity(opacity: clamped, child: child);
        if (widget.slideY != 0) {
          result = FractionalTranslation(
            translation: Offset(0, widget.slideY * (1 - progress)),
            child: result,
          );
        }
        return result;
      },
    );
  }
}

/// Convenience extension mirroring a fluent `.motionEntrance(...)` API on any
/// widget without requiring third-party wrapper chains.
extension MotionEntranceExtension on Widget {
  /// Wraps this widget in a `motor`-driven [MotionEntrance].
  Widget motionEntrance({
    Duration delay = Duration.zero,
    double slideY = 0,
    Duration duration = const Duration(milliseconds: 400),
  }) {
    return MotionEntrance(
      delay: delay,
      slideY: slideY,
      duration: duration,
      child: this,
    );
  }
}
