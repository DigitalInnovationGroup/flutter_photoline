/// Time since the previous tick of a ticker, measured in frames of 60 Hz,
/// so a step per tick gives the same speed on any screen.
class PhotolineFrames {
  Duration _last = Duration.zero;

  /// After a stall the step stays short instead of jumping to the end.
  static const double _max = 4;

  double next(Duration elapsed) {
    // A smaller time means that the ticker has been restarted.
    final delta = elapsed < _last ? elapsed : elapsed - _last;
    _last = elapsed;
    return (delta.inMicroseconds * 60 / Duration.microsecondsPerSecond).clamp(0, _max);
  }
}
