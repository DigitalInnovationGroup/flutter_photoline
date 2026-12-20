part of 'photo.dart';

class _PhotolinePhotoPaint extends RenderProxyBox {
  _PhotolinePhotoPaint(this._loader, this._sigma);

  PhotolineLoader _loader;
  double _sigma;
  late final _shown = PhotolineShown(this);

  @override
  void detach() {
    _shown.clear();
    super.detach();
  }

  /// The image and the opacity change inside of the same loader, so every
  /// update paints.
  void update(PhotolineLoader loader, double sigma) {
    _loader = loader;
    _sigma = sigma;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final w = size.width;
    final h = size.height;
    final cdx = offset.dx;
    final cdy = offset.dy;

    if (w == 0 || h == 0) return _shown.clear();

    final imrect = Rect.fromLTWH(offset.dx, offset.dy, w, h);

    _shown
      ..add(_loader)
      ..end();
    canvas
      ..save()
      ..clipRect(imrect);

    void img({
      required ui.Image image,
      required double opacity,
      ui.ImageFilter? filter,
    }) {
      const offsetX = .5;
      const offsetY = .5;
      final iw = image.width.toDouble();
      final ih = image.height.toDouble();

      final r = math.min(w / iw, h / ih);

      double nw = iw * r, nh = ih * r, ar = 1;
      if (nw < w) ar = w / nw;
      if ((ar - 1).abs() < 1e-14 && nh < h) ar = h / nh;

      nw *= ar;
      nh *= ar;

      final double cw = math.min(iw / (nw / w), iw);
      final double ch = math.min(ih / (nh / h), ih);
      final double cx = math.max((iw - cw) * offsetX, 0);
      final double cy = math.max((ih - ch) * offsetY, 0);

      canvas.drawAtlas(
        image,
        [
          RSTransform.fromComponents(
            rotation: 0,
            scale: w / cw,
            anchorX: cw * .5,
            anchorY: ch * .5,
            translateX: cdx + w * .5,
            translateY: cdy + h * .5,
          ),
        ],
        [Rect.fromLTWH(cx, cy, cw, ch)],
        null,
        BlendMode.srcOver,
        null,
        Paint()
          ..isAntiAlias = true
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, opacity)
          ..imageFilter = filter,
      );
    }

    final double opacity = _loader.opacity;

    final double opacityback = 1 - opacity;

    if (opacity < 1) {
      if (_loader.blur != null) {
        img(
          image: _loader.blur!,
          opacity: 1,
          filter: ui.ImageFilter.blur(
            sigmaX: _sigma,
            sigmaY: _sigma,
            tileMode: TileMode.mirror,
          ),
        );
      } else if (_loader.color != null) {
        canvas.drawRect(
          imrect,
          Paint()
            ..color = _loader.color!.withValues(alpha: opacityback)
            ..style = PaintingStyle.fill,
        );
      }
    }

    if (_loader.image != null) {
      img(
        image: _loader.image!,
        opacity: Curves.easeOut.transform(opacity),
      );
    }

    if (_loader.stripe != null) {
      canvas.drawRect(
        Rect.fromLTWH(cdx, cdy, math.min(w, 10), h),
        Paint()
          ..color = _loader.stripe!
          ..style = PaintingStyle.fill,
      );
    }

    canvas.restore();
  }
}
