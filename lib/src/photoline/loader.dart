import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/src/loader/queue.dart';

final _queue = PhotoQueue(
  onLoaded: (uri) => PhotolineLoaderNotifier.instance.notify = uri,
  onLoading: PhotolineLoadingNotifier.instance._notify,
);

/// The photos that one painter shows. Their loads go on and their images stay
/// in memory until the painter drops them.
class PhotolineShown implements PhotoHolder {
  PhotolineShown(this._painter);

  final RenderObject _painter;

  @override
  bool get visible {
    for (RenderObject? it = _painter; it != null; it = it.parent) {
      if (it is RenderOffstage && it.offstage) return false;
    }
    return true;
  }

  Set<String> _now = {};
  Set<String> _before = {};

  /// Call before reading [PhotolineLoader.image].
  void add(PhotolineLoader loader) {
    final uri = loader.uri;
    if (uri == null || uri.isEmpty) return;
    _now.add(uri);
    loader._want(uri, this);
  }

  /// Ends the painting: drops the photos that were not in it.
  void end() {
    final gone = _before.difference(_now);
    _before = _now;
    _now = {};
    for (final uri in gone) {
      _queue.release(uri, this);
    }
  }

  /// Drops everything.
  void clear() {
    _now = {};
    end();
  }
}

class PhotolineLoaderNotifier extends ChangeNotifier {
  PhotolineLoaderNotifier._();

  static PhotolineLoaderNotifier? _instance;

  static PhotolineLoaderNotifier get instance => _instance ??= PhotolineLoaderNotifier._();

  String uri = '';

  set notify(String? uri) {
    if (uri == null) return;
    this.uri = uri;
    notifyListeners();
  }
}

/// Tells that a load has started or failed. After a failure painting asks for
/// the image again, so only the photos on the screen repeat it.
class PhotolineLoadingNotifier extends ChangeNotifier {
  PhotolineLoadingNotifier._();

  static final instance = PhotolineLoadingNotifier._();

  String uri = '';

  void _notify(String uri) {
    this.uri = uri;
    notifyListeners();
  }
}

abstract class PhotolineLoader {
  /// Maximum concurrent loads (default: 10)
  static set maxLoads(int value) => _queue.maxLoads = value;

  /// Memory for the photos that are not on the screen (default: 200 MB)
  static set maxBytes(int value) => _queue.maxBytes = value;

  /// Stops the loads of the screens that are under an `Offstage`. Call it when
  /// a screen has been covered; otherwise they stop when the next photo is asked
  /// for.
  static void dropCovered() => _queue.dropCovered();

  /// Stops all loads and frees all photos: they belong to a user who has left
  static void clear() => _queue.clear();

  @visibleForTesting
  static PhotoQueue get queue => _queue;

  String? get uri;

  Map<String, String>? get headers => null;

  Uint8List? body() => null;

  ui.Image? blur;

  int get width;

  int get height;

  Color? get stripe;

  Color? color;

  PhotoEntry? get _entry {
    final u = uri;
    return u == null ? null : _queue[u];
  }

  /// `null` again when the photo has left the screen and its memory was needed.
  ui.Image? get image => _entry?.image;

  double _opacity = -1;

  /// A photo that was in memory from the start does not fade in.
  double get opacity {
    if (image == null) return _opacity = 0;
    return _opacity < 0 ? _opacity = 1 : _opacity;
  }

  set opacity(double value) => _opacity = value;

  bool get imageLoaded => image != null;

  /// Whether the image is on its way. It is asked for by painting, so the photos
  /// off the screen are not loading.
  bool get loading => _entry?.loading ?? false;

  /// Opacity increment per frame of 60 Hz: 0.01 fades in for 1.67 s.
  static double opacitySpeed = 0.01;

  /// Advances opacity toward 1.0, the time is in frames of 60 Hz.
  void tickOpacity(double frames) {
    if (image == null) return;
    final current = opacity;
    if (current >= 1) return;
    opacity = math.min(1.0, current + frames * opacitySpeed);
  }

  /// Only painters load photos, through [PhotolineShown]
  void _want(String uri, Object holder) => _queue.want(uri, holder: holder, headers: () => headers, body: body);
}
