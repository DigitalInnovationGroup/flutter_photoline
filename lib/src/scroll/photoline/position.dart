import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/src/photoline/controller.dart';
import 'package:photoline/src/utils/action.dart';

/// The album position: pages of different widths over the stock position, as
/// [PageView] does it.
class PhotolineScrollPosition extends ScrollPositionWithSingleContext {
  PhotolineScrollPosition({
    required this.controller,
    required super.physics,
    required super.context,
    super.oldPosition,
  }) : super(initialPixels: null, keepScrollOffset: false);

  final PhotolineController controller;

  bool get isIdle => activity is IdleScrollActivity;

  /// A tap on a moving album opens the photo under the finger.
  @override
  bool get shouldIgnorePointer => false;

  // === pages

  double get pageLast {
    final count = controller.getPhotoCount();
    return math.max(0, controller.action.value == PhotolineAction.close ? count - controller.countClose : count - 1).toDouble();
  }

  /// The page to return to when the viewport is back from the zero size.
  double? _cachedPage;

  double _preciesse(double actual) {
    final double round = actual.roundToDouble();
    return (actual - round).abs() < precisionErrorTolerance ? round : actual;
  }

  double pageAdd(double add) => ((page ?? 0) + add).clamp(0, pageLast).roundToDouble();

  /// Where the opened [page] stands: the first one at the left edge, the last
  /// one at the right, the others in the middle.
  double _getPixelsFromPageOpen(int page, double vd) {
    final open = vd * controller.openRatio;
    final side = (vd - open) * .5;
    if (page == 0) return 0;
    if (page == 1 && controller.getPagerIndexOffset > 0) return open;
    if (page == controller.getPhotoCount() - 1) return page * open - side * 2;
    return page * open - side;
  }

  double _getPageFromPixelsOpen(double pixels, [double? vd]) {
    vd ??= viewportDimension;
    final open = vd * controller.openRatio;
    final last = controller.getPhotoCount() - 1;
    if (last < 1 || open == 0) return open == 0 ? 0 : pixels / open;

    // A page stands at most `vd - open` to the left of `page * open`.
    var page = (pixels / open).floor().clamp(0, last - 1);
    if (page < last - 1 && pixels >= _getPixelsFromPageOpen(page + 1, vd)) page++;

    final start = _getPixelsFromPageOpen(page, vd);
    final end = _getPixelsFromPageOpen(page + 1, vd);
    return _preciesse(page + (pixels - start) / (end - start));
  }

  double getPageFromPixels(double pixels, [double? vd]) {
    vd ??= viewportDimension;
    if (controller.action.value == PhotolineAction.close) {
      final base = vd * controller.closeRatio;
      return _preciesse(pixels / base);
    }
    return _getPageFromPixelsOpen(pixels, vd);
  }

  double getPixelsFromPage(double page, [double? vd]) {
    vd ??= viewportDimension;

    if (controller.action.value == PhotolineAction.close) {
      final base = vd * controller.closeRatio;
      return base * page;
    }

    final from = page.floor();
    final start = _getPixelsFromPageOpen(from, vd);
    if (page == from) return start;
    return start + (_getPixelsFromPageOpen(from + 1, vd) - start) * (page - from);
  }

  double? get page {
    assert(
      !hasPixels || hasContentDimensions,
      'Page value is only available after content dimensions are established.',
    );
    return !hasPixels || !hasContentDimensions
        ? null
        : getPageFromPixels(
          clampDouble(pixels, minScrollExtent, maxScrollExtent),
          viewportDimension,
        );
  }

  double get pageOpen {
    return _getPageFromPixelsOpen(pixels);
  }

  void jumpToPage(int page) => jumpTo(getPixelsFromPage(page.toDouble()));

  // === layout

  @override
  bool applyViewportDimension(double viewportDimension) {
    final old = hasViewportDimension ? this.viewportDimension : null;
    if (viewportDimension == old) return true;

    final oldPixels = hasPixels ? pixels : null;
    final action = controller.action.value;
    final isClose = switch (action) {
      PhotolineAction.close || PhotolineAction.closing || PhotolineAction.upload => true,
      PhotolineAction.open || PhotolineAction.opening || PhotolineAction.drag => false,
    };
    final viewCount = controller.getViewCount(viewportDimension);

    final double page;
    if (oldPixels == null) {
      // The page the album had before it left the screen.
      page = math.min(controller.recreatePage.toDouble(), pageLast);
    } else if (old == 0) {
      page = _cachedPage!;
    } else if (isClose) {
      page = math.min(
        math.max(0, controller.getPhotoCount() - viewCount).toDouble(),
        (oldPixels / (old! / controller.getViewCount(old))).roundToDouble(),
      );
    } else {
      page = _getPageFromPixelsOpen(oldPixels, old).roundToDouble();
    }
    _cachedPage = viewportDimension == 0 ? page : null;

    super.applyViewportDimension(viewportDimension);
    correctPixels(isClose ? page * (viewportDimension / viewCount) : getPixelsFromPage(page, viewportDimension));
    return pixels == oldPixels;
  }

  @override
  bool applyContentDimensions(double minScrollExtent, double maxScrollExtent) {
    if (controller.action.value == PhotolineAction.open) {
      final offset = controller.getPagerIndexOffset;
      if (offset > 0 && controller.getPhotoCount() > offset) {
        // The first photo stands at the left edge even when it is the only one.
        final first = viewportDimension * controller.openRatio;
        maxScrollExtent = math.max(maxScrollExtent, first);
        if (controller.pageOpenInitial != 0) minScrollExtent = first;
      }
    }
    return super.applyContentDimensions(minScrollExtent, maxScrollExtent);
  }

  /// The drag is allowed here, as the physics refuses the user offset to keep
  /// [Scrollable] off the wheel.
  @override
  void applyNewDimensions() {
    super.applyNewDimensions();
    context.setCanDrag(true);
  }

  @override
  void absorb(ScrollPosition other) {
    super.absorb(other);
    if (other is PhotolineScrollPosition) _cachedPage = other._cachedPage;
  }
}
