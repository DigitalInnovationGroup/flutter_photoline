import 'package:flutter/animation.dart';

/// Time since the previous tick of an animation, measured in frames of 60 Hz,
/// so a step per tick gives the same speed on any screen.
class PhotolineFrames {
  Duration _last = Duration.zero;

  /// After a stall the step stays short instead of jumping to the end.
  static const double _max = 4;

  double next(AnimationController controller) {
    final now = controller.lastElapsedDuration ?? Duration.zero;
    // The animation has been restarted.
    final delta = now < _last ? now : now - _last;
    _last = now;
    return (delta.inMicroseconds * 60 / Duration.microsecondsPerSecond).clamp(0, _max);
  }
}
