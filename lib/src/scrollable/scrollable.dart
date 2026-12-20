import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Answers what to do with a wheel step of [delta] logical pixels, or null when
/// there is nothing to scroll and the step belongs to the parent.
typedef PhotolineWheelAction = VoidCallback? Function(double delta);

class PhotolineScrollable extends Scrollable {
  const PhotolineScrollable({
    super.key,
    super.controller,
    super.physics,
    super.axisDirection,
    required super.viewportBuilder,
    this.wheelAction,
  });

  /// Replaces the wheel handling of [Scrollable]: a horizontal one ignores a
  /// vertical wheel. The [physics] must then refuse the user offset, otherwise
  /// [Scrollable] handles the same event as well.
  final PhotolineWheelAction? wheelAction;

  @override
  ScrollableState createState() => ScrollableExState();
}

class ScrollableExState extends ScrollableState {
  /// The resolver gives the event to the first who registers, and the deepest
  /// scrollable is asked first, so only one of the nested ones moves.
  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    final Offset(:dx, :dy) = event.scrollDelta;
    // A trackpad always adds a little of the other axis.
    final delta = dx.abs() > dy.abs() ? dx : dy;
    if (delta == 0) return;

    final action = (widget as PhotolineScrollable).wheelAction!(delta);
    if (action == null) return;

    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      action();
      event.respond(allowPlatformDefault: false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final child = super.build(context);
    if ((widget as PhotolineScrollable).wheelAction == null) return child;
    return Listener(onPointerSignal: _onPointerSignal, child: child);
  }
}
