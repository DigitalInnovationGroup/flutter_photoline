import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/src/mixin/state/rebuild.dart';
import 'package:photoline/src/photoline/loader.dart';
import 'package:photoline/src/utils/frames.dart';

part 'paint.dart';
part 'render.dart';

class PhotolinePhoto extends StatefulWidget {
  const PhotolinePhoto({
    super.key,
    required this.loader,
    required this.sigma,
  });

  final PhotolineLoader? loader;
  final double sigma;

  @override
  State<PhotolinePhoto> createState() => _PhotolinePhotoState();
}

class _PhotolinePhotoState extends State<PhotolinePhoto> with SingleTickerProviderStateMixin, StateRebuildMixin {
  late final Ticker _fade;
  final _frames = PhotolineFrames();

  bool get _isFading {
    final loader = widget.loader;
    return loader != null && loader.image != null && loader.opacity < 1;
  }

  void _onFade(Duration elapsed) {
    widget.loader?.tickOpacity(_frames.next(elapsed));
    if (!_isFading) _fade.stop();
    rebuild();
  }

  void _update() {
    if (_isFading && !_fade.isActive) unawaited(_fade.start());
  }

  void _onLoader() {
    _update();
    rebuild();
  }

  @override
  void didUpdateWidget(covariant PhotolinePhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    _update();
  }

  @override
  void initState() {
    super.initState();
    _fade = createTicker(_onFade);
    _update();
    PhotolineLoaderNotifier.instance.addListener(_onLoader);
    PhotolineLoadingNotifier.instance.addListener(rebuild);
  }

  @override
  void dispose() {
    _fade.dispose();
    PhotolineLoaderNotifier.instance.removeListener(_onLoader);
    PhotolineLoadingNotifier.instance.removeListener(rebuild);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final loader = widget.loader;
    if (loader == null) return const SizedBox();
    return RepaintBoundary(
      child: _PhotolinePhotoRender(loader: loader, sigma: widget.sigma),
    );
  }
}
