import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/library.dart';
import 'package:photoline/src/scroll/snap/snap/position.dart';

class ScrollSnapPhysics extends ScrollPhysics {
  const ScrollSnapPhysics({super.parent, required this.controller});

  final ScrollController controller;

  // Eyeballed from observation to counter the effect of an unintended scroll
  // from the natural motion of lifting the finger after a scroll.
  @override
  double get dragStartDistanceMotionThreshold => 2;

  @override
  double get minFlingVelocity => 50;

  @override
  double get maxFlingVelocity => 8000;

  @override
  ScrollSnapPhysics applyTo(ScrollPhysics? ancestor) => ScrollSnapPhysics(parent: buildParent(ancestor), controller: controller);

  @override
  bool shouldAcceptUserOffset(ScrollMetrics position) => true;

  @override
  double adjustPositionForNewDimensions({
    required ScrollMetrics oldPosition,
    required ScrollMetrics newPosition,
    required bool isScrolling,
    required double velocity,
  }) {
    return 0;
  }

  /// [ScrollPosition] calc in [ScrollSnapPosition.applyBoundaryConditions]
  @override
  double applyBoundaryConditions(ScrollMetrics position, double value) => 0;

  /// [ClampingScrollPhysics.createBallisticSimulation]
  /// [BouncingScrollSimulation]
  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    //print('☢️ createBallisticSimulation | $velocity');
    final c = controller as ScrollSnapController;
    final vd = position.viewportDimension;
    final mw = c.boxConstraints!.maxWidth;
    final dim = SliverLayoutDimensions(
      scrollOffset: 0,
      precedingScrollExtent: 0,
      viewportMainAxisExtent: vd,
      crossAxisExtent: mw,
    );

    var snapCan = true;
    if (c.snapBuilder != null && c.snapCan != null) {
      for (var i = 0; i >= 0; i++) {
        final can = c.snapCan!(i, dim);
        if (can == false) {
          snapCan = false;
          break;
        }
        if (can == null) {
          break;
        }
      }
    }

    final ScrollSnapPosition? spos = position is ScrollSnapPosition ? position : null;
    final pp = position.pixels;

    final Tolerance tolerance = toleranceFor(position);
    if (position.outOfRange) {
      double? end;
      double springVelocity;
      if (pp > position.maxScrollExtent) {
        end = position.maxScrollExtent;
        // Heading back down (pixels decreasing) — clamp to 0 or negative.
        springVelocity = math.min(0.0, velocity);
      } else if (pp < position.minScrollExtent) {
        end = position.minScrollExtent;
        // Heading back up (pixels increasing) — clamp to 0 or positive.
        springVelocity = math.max(0.0, velocity);
      } else {
        end = pp;
        springVelocity = 0.0;
      }

      return ScrollSpringSimulation(
        spring,
        position.pixels,
        end,
        springVelocity,
        tolerance: tolerance,
      );
    }

    /// end scroll
    if (velocity.abs() < tolerance.velocity) {
      if (!snapCan) return null;


      /// snap box
      if (spos != null) {
        if (c.snapBuilder != null) {
          double so = -pp;
          double? target;

          if (c.snapArea) {
            double wH = 0;
            double area = double.infinity;

            for (var i = 0; i >= 0; i++) {
              final h = c.snapBuilder!(i, dim);
              if (h == null) break;
              final se = so + h;
              final a = math.min(se, vd) - math.max(so, 0);

              if (a > 0 && (area.isInfinite || a > area)) {
                area = a;
                wH = h;
                target = so + pp;
              }
              so = se;
            }

            if (wH > vd + c.snapGap + precisionErrorTolerance) {
              // Even when snapArea bails out, ensure the header snaps to an
              // extreme position if it is currently intermediate.
              if (c.headerHolder != null) {
                final hh = c.headerHolder!;
                final expanded = -hh.maxHeight;
                final collapsed = -hh.minHeight;
                if (pp > expanded && pp < collapsed) {
                  final mid = (expanded + collapsed) / 2;
                  final headerTarget = pp <= mid ? expanded : collapsed;
                  return ScrollSpringSimulation(
                    spring,
                    pp,
                    headerTarget,
                    0.0,
                    tolerance: tolerance,
                  );
                }
              }
              return null;
            }
          }

          if (c.snapTop) {
            double all = 0;
            double dist = double.infinity;

            // When a header is present, add both collapsed (-minHeight) and
            // fully-expanded (-maxHeight) as snap anchors so the header
            // settles to one extreme after the user releases.
            if (c.headerHolder != null) {
              final hh = c.headerHolder!;
              // Fully expanded anchor
              final expandedAnchor = -hh.maxHeight;
              final dExpanded = (expandedAnchor - pp).abs();
              if (dist.isInfinite || dExpanded < dist) {
                dist = dExpanded;
                target = expandedAnchor;
              }
              // Collapsed anchor
              final collapsedAnchor = -hh.minHeight;
              final dCollapsed = (collapsedAnchor - pp).abs();
              if (dCollapsed < dist) {
                dist = dCollapsed;
                target = collapsedAnchor;
              }
            }

            for (var i = 0; i >= 0; i++) {
              final h = c.snapBuilder!(i, dim);
              if (h == null) break;

              final d = (all - pp).abs();
              if (dist.isInfinite || d < dist) {
                dist = d;
                target = all;
              }
              all += h;
            }
          }

          if (target == null || target == pp) return null;

          // Final guard: if the computed target lands in the header
          // intermediate zone, push it to the nearest extreme.
          if (c.headerHolder != null) {
            final hh = c.headerHolder!;
            final expanded = -hh.maxHeight;
            final collapsed = -hh.minHeight;
            if (target > expanded && target < collapsed) {
              final mid = (expanded + collapsed) / 2;
              target = target <= mid ? expanded : collapsed;
            }
          }

          return ScrollSpringSimulation(
            spring,
            position.pixels,
            target,
            0.0,
            tolerance: tolerance,
          );
        }
      }

      /// snap photoline at end
      final target = spos?.photolinePhysicSnap(velocity, pp);

      if (target != null && target != pp) {
        return ScrollSpringSimulation(
          spring,
          pp,
          target,
          math.min(0.0, velocity),
          tolerance: tolerance,
        );
      }

      // Fallback: if the header is at an intermediate position, snap it to
      // the nearest extreme even when no other snap logic produced a target.
      if (c.headerHolder != null) {
        final hh = c.headerHolder!;
        final expanded = -hh.maxHeight;
        final collapsed = -hh.minHeight;
        if (pp > expanded && pp < collapsed) {
          final mid = (expanded + collapsed) / 2;
          final headerTarget = pp <= mid ? expanded : collapsed;
          return ScrollSpringSimulation(
            spring,
            pp,
            headerTarget,
            0.0,
            tolerance: tolerance,
          );
        }
      }

      return null;
    }

    if (velocity > 0.0 && pp >= position.maxScrollExtent) {
      return null;
    }
    if (velocity < 0.0 && pp <= position.minScrollExtent) {
      // When a header is present the scroll position can go further negative
      // (header can expand), so only bail if at the fully expanded limit.
      if (c.headerHolder == null) return null;
      if (pp <= -c.headerHolder!.maxHeight) return null;
    }

    if (position is ScrollSnapPosition) {
      double target = pp + 200 * math.exp(1.2 * math.log(.6 * velocity.abs() / 800)) * velocity.sign;
      if (controller is ScrollSnapController) {
        /// snap photoline
        final nT = snapCan ? spos?.photolinePhysicSnap(velocity, target) : target;
        if (nT != null) target = nT;
      }

      // If the fling target lands in the header zone, snap to the nearest
      // header extreme so the header never rests at an intermediate size.
      if (c.headerHolder != null) {
        final hh = c.headerHolder!;
        final expanded = -hh.maxHeight;
        final collapsed = -hh.minHeight;
        if (target > expanded && target < collapsed) {
          // Pick the extreme based on fling direction.
          target = velocity < 0 ? expanded : collapsed;
        }
      }

      return ScrollSnapSpringSimulation(
        spring,
        position.pixels,
        target,
        velocity,
      );
    }

    return ClampingScrollSimulation(
      position: position.pixels,
      velocity: velocity,

      tolerance: tolerance,
    );
  }

  @override
  bool get allowImplicitScrolling => true;

  // ================= bouncing

  @override
  double carriedMomentum(double existingVelocity) {
    return existingVelocity.sign *
        math.min(
          0.000816 * math.pow(existingVelocity.abs(), 1.967).toDouble(),
          40000.0,
        );
  }

  ScrollDecelerationRate get decelerationRate => ScrollDecelerationRate.normal;

  @override
  double applyPhysicsToUserOffset(ScrollMetrics position, double offset) {
    assert(offset != 0.0);
    assert(position.minScrollExtent <= position.maxScrollExtent);

    if (!position.outOfRange) return offset;

    final double overscrollPastStart = math.max(
      position.minScrollExtent - position.pixels,
      0.0,
    );
    final double overscrollPastEnd = math.max(
      position.pixels - position.maxScrollExtent,
      0.0,
    );
    final double overscrollPast = math.max(
      overscrollPastStart,
      overscrollPastEnd,
    );
    final bool easing = (overscrollPastStart > 0.0 && offset < 0.0) || (overscrollPastEnd > 0.0 && offset > 0.0);

    final double friction =
        easing
            // Apply less resistance when easing the overscroll vs tensioning.
            ? frictionFactor(
              (overscrollPast - offset.abs()) / position.viewportDimension,
            )
            : frictionFactor(overscrollPast / position.viewportDimension);
    final double direction = offset.sign;

    if (easing && decelerationRate == ScrollDecelerationRate.fast) {
      return direction * offset.abs();
    }
    return direction * _applyFriction(overscrollPast, offset.abs(), friction);
  }

  double frictionFactor(double overscrollFraction) {
    switch (decelerationRate) {
      case ScrollDecelerationRate.fast:
        return 0.26 * math.pow(1 - overscrollFraction, 2);
      case ScrollDecelerationRate.normal:
        return 0.52 * math.pow(1 - overscrollFraction, 2);
    }
  }

  static double _applyFriction(
    double extentOutside,
    double absDelta,
    double gamma,
  ) {
    assert(absDelta > 0);
    var total = 0.0;
    if (extentOutside > 0) {
      final double deltaToLimit = extentOutside / gamma;
      if (absDelta < deltaToLimit) {
        return absDelta * gamma;
      }
      total += extentOutside;
      absDelta -= deltaToLimit;
    }
    return total + absDelta;
  }
}
