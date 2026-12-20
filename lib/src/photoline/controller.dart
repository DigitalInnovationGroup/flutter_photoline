import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/library.dart';
import 'package:photoline/src/scroll/photoline/position.dart';
import 'package:photoline/src/utils/drag.dart';
import 'package:photoline/src/utils/frames.dart';
import 'package:photoline/src/utils/mod.dart';
import 'package:photoline/src/utils/size.dart';

int _getViewCount(double? width) => 3;

Color _getPagerColor() => Colors.white;

int _getPhotoCount() => 0;

/// Photoline controller
/// [ClipRect]
abstract class PhotolineController extends ScrollController {
  PhotolineController({
    this.getViewCount = _getViewCount,
    //
    this.getBackside,
    this.getPhotoCount = _getPhotoCount,
    this.onAdd,
    this.onRemove,
    this.onReorder,
    this.getPagerSize,
    this.getPagerItem,
    this.getPagerColor = _getPagerColor,
    this.getTransferState,
    this.onTransfer,
    this.onDebugAdd,
    this.useOpenSimulation = true,
    this.useOpenSideResize = true,
    this.useOpenSideResizeScale = true,
    this.getLoader,
    this.getTile,
  }) {
    addListener(() {
      final p = position.page?.round();
      if (p != null) {
        recreatePage = p;
      }
    });
  }

  /// The page to stand on when the album comes back to the screen.
  int recreatePage = 0;

  PhotolineHolderDragController? dragController;

  int get getPagerIndexOffset => 0;

  ui.Image? getImage(int index) => null;

  final Widget Function(int index)? getTile;
  final PhotolineLoader? Function(int index)? getLoader;
  final Widget Function(int index, bool show)? getBackside;

  final ValueGetter<int> getPhotoCount;
  final int Function(double? width) getViewCount;
  final void Function(int index, Object data)? onAdd;
  final void Function(int index)? onRemove;
  final void Function(int oldIndex, int newIndex)? onReorder;
  final double Function()? getPagerSize;
  final List<Widget> Function(int index, Color color)? getPagerItem;

  final Color Function() getPagerColor;
  final State? Function()? getTransferState;
  final void Function(State from, int fi, State target, int ti)? onTransfer;
  final ValueSetter<int>? onDebugAdd;

  final bool useOpenSimulation;
  final bool useOpenSideResize;
  final bool useOpenSideResizeScale;

  double get openRatio => .8;

  double get closeRatio => 1 / getViewCount(photolineWidth);

  double? photolineWidth;

  late final fullScreenExpander = ValueNotifier<double>(0);

  final action = ValueNotifier<PhotolineAction>(PhotolineAction.close);
  final pageActivePaginator = ValueNotifier<int>(-1);
  final pageActiveOpen = ValueNotifier<int>(-1);
  final pageActiveOpenComplete = ValueNotifier<int>(-1);
  final pageTargetOpen = ValueNotifier<int>(-1);

  int pageOpenInitial = -1;

  final aspectRatio = ValueNotifier<double>(0);

  bool _disposed = false;

  /// Finishes a change of state whose animation has gone with the [photoline],
  /// otherwise the album would stay in the middle of it forever.
  void settle(int pageClose) {
    if (_disposed) return;
    final target = pageTargetOpen.value;
    switch (action.value) {
      case PhotolineAction.opening:
        recreatePage = target;
        action.value = PhotolineAction.open;
        fullScreenExpander.value = 1;
        pageActiveOpen.value = target;
        pageActiveOpenComplete.value = target;
        pageActivePaginator.value = target;
      case PhotolineAction.closing:
      case PhotolineAction.upload:
        recreatePage = action.value == PhotolineAction.closing ? math.max(0, pageClose) : 0;
        action.value = PhotolineAction.close;
        fullScreenExpander.value = 0;
        pageTargetOpen.value = -1;
      case PhotolineAction.open:
      case PhotolineAction.close:
      case PhotolineAction.drag:
        return;
    }
    if (hasClients && position.haveDimensions) position.jumpToPage(recreatePage);
  }

  @override
  void dispose() {
    _disposed = true;
    fullScreenExpander.dispose();
    action.dispose();
    pageActivePaginator.dispose();
    pageActiveOpen.dispose();
    pageActiveOpenComplete.dispose();
    pageTargetOpen.dispose();
    aspectRatio.dispose();

    super.dispose();
  }

  @override
  PhotolineScrollPosition get position => super.position as PhotolineScrollPosition;

  PhotolineSize get size => PhotolineSize(this);

  int get count => getPhotoCount();

  int get countClose => getViewCount(photolineWidth);

  PhotolineState? photoline;

  final List<PhotolineMod?> mod = [];

  final _frames = PhotolineFrames();

  void onAnimationAdd() {
    if (photoline == null) return;
    final double dx = _frames.next(photoline!.animationAdd) * .035;
    if (mod.isEmpty) return;

    for (var i = 0; i < mod.length; i++) {
      if (mod[i] == null) continue;
      mod[i]!.dx = dx;
      if (mod[i]!.dt > 0) {
        if (mod[i]!.t == 1) mod[i] = null;
      } else {
        if (mod[i]!.t == 0) {
          mod.removeAt(i);
          onRemove?.call(i);
        }
      }
    }

    while (mod.isNotEmpty) {
      if (mod.last != null) break;
      mod.removeLast();
    }

    // rebuild
    photoline?.rebuild();
  }

  void removeItem(int index) {
    if (action.value != PhotolineAction.close) return;
    while (index >= mod.length) {
      mod.add(null);
    }
    if (mod[index] == null) {
      mod[index] = PhotolineMod(1, -1);
    } else {
      if (mod[index]!.dt < 0) return;
      mod[index]!.dt = -1;
    }
  }

  bool addItemPhotoline(int index, Object data) {
    if (action.value != PhotolineAction.close) return false;
    onAdd?.call(index, data);
    while (index >= mod.length) {
      mod.add(null);
    }
    mod.insert(index, PhotolineMod(0, 1));
    photoline?.rebuild();
    photoline?.widget.rebuilder();

    return true;
  }

  /// Add item without expand animation (used after drag transfer).
  void addItemDirect(int index, Object data) {
    onAdd?.call(index, data);
    photoline?.rebuild();
    photoline?.widget.rebuilder();
  }

  void addItemUpload(int index, Object data) {
    if (photoline == null) {
      onAdd?.call(index, data);
      return;
    }
    photoline!.toUpload(index, data);
  }

  bool get canStartAdd {
    if (photoline == null || !hasClients || !position.hasPixels) return false;
    if (!nearZero(position.pixels, precisionErrorTolerance)) return false;
    return true;
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) => PhotolineScrollPosition(
    controller: this,
    physics: physics,
    context: context,
    oldPosition: oldPosition,
  );

  /// === [Drag]
  bool get canDrag => onRemove != null && onReorder != null;
  int pageDragInitial = -1;
  int pageDragTile = 0;
  final List<PhotolineDrag> positionDrag = [];
  Offset dragOffset = Offset.zero;
  late RenderBox renderBox;
  late Offset renderOffset;
  bool isDragStart = false;
  bool isDragMain = false;

  void onPointerDown(PhotolineTileMixin tile, PointerDownEvent event) => dragController?.onPointerDown(this, tile, event);

  void onChangeCurrent(bool isCurrent) {
    final size = this.size;
    if (!isCurrent && count - 1 >= countClose) {
      for (int i = positionDrag.length - 1; i >= 0; i--) {
        final pi = positionDrag[i];
        if (isDragMain && pi.index == pageDragInitial) continue;
        if (pi.page <= size.viewCount - 1) {
          int po = size.viewCount;
          for (int k = positionDrag.length - 1; k >= 0; k--) {
            final pk = positionDrag[k];
            if (isDragMain && pk.index == pageDragInitial) continue;
            pk.page = --po;
          }
        }
        break;
      }
    }
  }

  void onDragStart(bool main) {
    if (isDragStart) return;
    isDragMain = main;
    if (!isDragMain) pageDragInitial = -1;

    isDragStart = true;
    dragOffset = Offset.zero;
    direction = 0;
    pageDragTransferTarget = 0;
    photoline?.holder?.active.value = true;

    final size = this.size;

    final List<double> ws = [];
    final List<double> os = [];
    final count = this.count;
    mod.clear();

    for (var i = 0; i < count; i++) {
      final double w = size.close;
      final double o = i == 0 ? -size.pixels : os[i - 1] + ws[i - 1];
      os.add(o);
      ws.add(w);
      final p = PhotolineDrag()..page = (o / size.close).round();
      double dxo = 0;
      if (main && i > pageDragInitial) {
        p.page--;
        dxo = size.close;
      }
      positionDrag.add(
        p
          ..index = i
          ..offset = p.page * size.close + dxo,
      );
    }

    action.value = PhotolineAction.drag;
  }

  int pageDragTransferTarget = 0;

  int direction = 0;

  void onAnimationDrag({
    required double dx,
    required bool isCurrent,
    required double tileOffset,
  }) {
    final size = this.size;
    pageDragTile = (tileOffset / size.close).round();

    final List<int> l = [];
    final List<int> r = [];

    PhotolineDrag get(int i) {
      final pi = positionDrag[i];
      pi.pos = pi.page;
      if (isCurrent && pi.pos >= pageDragTile) pi.pos += 1;
      return pi;
    }

    for (var i = 0; i < positionDrag.length; i++) {
      // head
      final pi = get(i);
      if (isDragMain) {
        if (pi.index == pageDragInitial) continue;
      } else {
        if (pi.page == pageDragTile) pageDragTransferTarget = i;
      }

      // calc
      final double end = pi.pos * size.close;
      if (pi.offset == end) continue;
      (pi.offset > end ? l : r).add(i);
    }

    double moveDx(PhotolineDrag cur) {
      final e = cur.pos * size.close;
      final diff = (e - cur.offset).abs();

      final t = math.min(diff, size.close) / size.close;
      return dx * (Curves.easeOut.transform(t.clamp(0, 1)) + 1) * 80;
    }

    //print('⏰');

    /// left
    for (int i = l.length - 1; i >= 0; i--) {
      final cur = get(l[i]);
      cur.offset = math.max(cur.offset - moveDx(cur), cur.pos * size.close);
      /*
      if (i == l.length - 1) {

      }
      if (i > 0) {
        final left = get(l[i - 1]);
        final lo = cur.offset - size.close;
        final over = lo - left.offset;
        if (over < precisionErrorTolerance) left.offset = lo;
      }
       */
    }

    /// right
    for (var i = 0; i < r.length; i++) {
      final cur = get(r[i]);
      cur.offset = math.min(cur.offset + moveDx(cur), cur.pos * size.close);

      /*
      if (i == 0) {

      }
      if (i < r.length - 1) {
        final right = get(r[i + 1]);
        final ro = cur.offset + size.close;
        final over = ro - right.offset;
        if (over > -precisionErrorTolerance) right.offset = ro;
      }

       */
    }

    if (l.isEmpty && r.isEmpty && isCurrent) {
      if (direction > 0) {
        for (int i = positionDrag.length - 1; i >= 0; i--) {
          final pi = positionDrag[i];
          if ((isDragMain && pi.index == pageDragInitial) || pi.page < size.viewCount - 1) {
            continue;
          }

          for (int k = positionDrag.length - 1; k >= 0; k--) {
            positionDrag[k].page -= 1;
          }
          break;
        }
      }

      if (direction < 0) {
        for (var i = 0; i < positionDrag.length; i++) {
          final pi = positionDrag[i];
          if ((isDragMain && pi.index == pageDragInitial) || pi.page >= 0) {
            continue;
          }
          for (var k = 0; k < positionDrag.length; k++) {
            positionDrag[k].page += 1;
          }
          break;
        }
      }
    }

    final count = this.count;
    if (isDragMain) {
      if (pageDragTile >= count) pageDragTile = count - 1;
    } else {
      if (pageDragTile >= count) pageDragTransferTarget = count;
      if (positionDrag.isNotEmpty) {
        if (pageDragTile > positionDrag.last.page) pageDragTransferTarget++;
      }
    }
  }

  void onDragEndRemove() {
    if (pageDragInitial >= 0 && pageDragInitial < positionDrag.length) {
      positionDrag.removeAt(pageDragInitial);
    }
    onRemove?.call(pageDragInitial);
  }

  void onDragEndReorder() {
    if (pageDragInitial >= 0 && pageDragInitial < positionDrag.length) {
      for (var i = 0; i < positionDrag.length; i++) {
        final pi = positionDrag[i];
        if (pi.index == pageDragInitial) continue;
        int page = pi.page;
        if (pi.index > pageDragInitial) page += 1;
        if (pi.index == pageDragInitial || pageDragTile != page) continue;
        final item = positionDrag.removeAt(pageDragInitial);
        positionDrag.insert(pi.index, item);
        onReorder?.call(pageDragInitial, pi.index);
        pageDragInitial = pi.index;
        break;
      }
    }

    int d = pageDragTile;
    for (int i = pageDragInitial; i >= 0; i--) {
      positionDrag[i].page = d--;
    }
    d = pageDragTile;
    for (int i = pageDragInitial + 1; i < positionDrag.length; i++) {
      positionDrag[i].page = ++d;
    }
  }

  void onDragEndEnd({bool setHolderInactive = true}) {
    if (_disposed) return;
    action.value = PhotolineAction.close;
    for (var i = 0; i < positionDrag.length; i++) {
      final pi = positionDrag[i];
      if (pi.page == 0) {
        recreatePage = i;
        if (hasClients) position.jumpToPage(i);
        break;
      }
    }
    positionDrag.clear();
    pageDragInitial = -1;
    pageDragTile = 0;
    pageDragTransferTarget = 0;
    isDragMain = false;
    isDragStart = false;
    direction = 0;
    dragOffset = Offset.zero;
    if (setHolderInactive) {
      photoline?.holder?.active.value = false;
    }
  }

  Offset get closeOffsetEnd {
    int pdt = pageDragTile;
    final count = this.count;
    if (pdt > count) pdt = count;
    return Offset(renderOffset.dx + pdt * size.close, renderOffset.dy);
  }

  int correctCloseTargetIndex(int all, int visible, int current, int target) {
    visible--;
    final rlimit = all - 1 - current;
    final rtarget = visible - target;
    if (rtarget > rlimit) target += rtarget - rlimit;
    if (target > current) target += current - target;
    return target;
  }
}
