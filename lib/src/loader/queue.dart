import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:photoline/src/loader/fetch.dart';
import 'package:photoline/src/loader/platform_io.dart'
    if (dart.library.js_interop) 'package:photoline/src/loader/platform_web.dart'
    as platform;

enum _Stage { idle, waiting, queued, loading, ready }

/// One address: its image and the way to it.
class PhotoEntry {
  PhotoEntry._(this.uri);

  final String uri;

  ui.Image? get image => _image;
  ui.Image? _image;

  bool get loading => _stage != _Stage.idle;
  _Stage _stage = _Stage.idle;

  /// Who shows the photo now.
  final Set<Object> _holders = {};

  /// Asked for without a holder: nobody will tell when it is not needed.
  bool _pinned = false;

  bool get _needed => _pinned || _holders.isNotEmpty;

  int _failures = 0;
  Timer? _retry;
  Map<String, String>? _headers;
  Uint8List? _body;
  Completer<void>? _abort;

  int get _size => _image == null ? 0 : _image!.width * _image!.height * 4;
}

/// Loads the photos that are on the screen and keeps the ones shown lately.
class PhotoQueue {
  PhotoQueue({required this.onLoaded, required this.onLoading});

  /// The image has appeared.
  final void Function(String uri) onLoaded;

  /// [PhotoEntry.loading] may have changed. It is never called while painting.
  final void Function(String uri) onLoading;

  PhotoFetch fetch = platform.fetchPhoto;
  int maxLoads = 10;

  /// Decoded photos take 4 bytes per pixel, a photo of 800 x 1200 is 3.8 MB.
  /// Photos on the screen stay even over the limit.
  int maxBytes = 200 << 20;

  static const _timeout = Duration(seconds: 10);

  /// The ones released last are at the end.
  final Map<String, PhotoEntry> _entries = {};
  final Queue<PhotoEntry> _queue = Queue();
  final Set<PhotoEntry> _loads = {};
  final Queue<(PhotoEntry, ui.Image)> _ready = Queue();
  bool _showing = false;
  int _bytes = 0;

  @visibleForTesting
  int get bytes => _bytes;

  PhotoEntry? operator [](String uri) => _entries[uri];

  void want(
    String uri, {
    Object? holder,
    required Map<String, String>? Function() headers,
    required Uint8List? Function() body,
  }) {
    final entry = _entries[uri] ??= PhotoEntry._(uri);
    if (holder == null) {
      entry._pinned = true;
    } else {
      entry._holders.add(holder);
    }
    if (entry._image != null || entry._stage != _Stage.idle) return;

    entry
      .._headers = headers()
      .._body = body();
    if (entry._failures > 1) {
      entry
        .._stage = _Stage.waiting
        .._retry = Timer(Duration(milliseconds: math.min(200 * entry._failures, 5000)), () => _enqueue(entry));
    } else {
      _enqueue(entry);
    }
    _tellLoading(entry);
  }

  void release(String uri, Object holder) {
    final entry = _entries[uri];
    if (entry == null || !entry._holders.remove(holder) || entry._needed) return;
    switch (entry._stage) {
      case _Stage.waiting || _Stage.queued:
        entry._retry?.cancel();
        _queue.remove(entry);
        entry._stage = _Stage.idle;
        _tellLoading(entry);
      // It goes on until somebody else needs its place.
      case _Stage.loading:
        scheduleMicrotask(_next);
      case _Stage.idle || _Stage.ready:
    }
    _entries.remove(uri);
    _entries[uri] = entry;
    // The painter may be in the middle of its work.
    scheduleMicrotask(_trim);
  }

  void _enqueue(PhotoEntry entry) {
    entry._stage = _Stage.queued;
    _queue.add(entry);
    _next();
  }

  void _next() {
    while (_queue.isNotEmpty) {
      if (_loads.length >= maxLoads) {
        final useless = _loads.where((e) => !e._needed).firstOrNull;
        if (useless == null) return;
        _loads.remove(useless);
        useless._abort!.complete();
      }
      final entry = _queue.removeFirst();
      _loads.add(entry);
      unawaited(_load(entry));
    }
  }

  Future<void> _load(PhotoEntry entry) async {
    final abort = entry._abort = Completer<void>();
    entry._stage = _Stage.loading;
    final timer = Timer(_timeout, () {
      if (!abort.isCompleted) abort.complete();
    });

    ui.Image? image;
    Object? error;
    try {
      image = await fetch(Uri.parse(entry.uri), headers: entry._headers, body: entry._body, abort: abort.future);
    } catch (e) {
      error = e;
    }
    timer.cancel();

    // Without its place it was given up, that is not a failure.
    final givenUp = !_loads.remove(entry);
    if (image != null) {
      entry
        .._failures = 0
        .._stage = _Stage.ready;
      _ready.add((entry, image));
      _show();
    } else {
      if (!givenUp) {
        entry._failures++;
        if (kDebugMode) print('⚠️PhotolineLoader(${entry.uri}): $error');
      }
      entry._stage = _Stage.idle;
      onLoading(entry.uri);
    }
    _next();
  }

  /// The first painting moves the photo to the GPU, so every frame shows only
  /// one new photo.
  void _show() {
    if (_showing || _ready.isEmpty) return;
    _showing = true;
    SchedulerBinding.instance.scheduleFrameCallback((_) {
      _showing = false;
      final (entry, image) = _ready.removeFirst();
      entry
        .._image = image
        .._stage = _Stage.idle;
      _bytes += entry._size;
      _trim();
      onLoaded(entry.uri);
      _show();
    });
  }

  void _trim() {
    if (_bytes <= maxBytes) return;
    for (final entry in _entries.values) {
      if (entry._needed || entry._image == null) continue;
      _bytes -= entry._size;
      entry._image!.dispose();
      entry._image = null;
      if (_bytes <= maxBytes) return;
    }
  }

  void _tellLoading(PhotoEntry entry) => scheduleMicrotask(() => onLoading(entry.uri));
}
