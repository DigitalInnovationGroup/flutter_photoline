part of 'photo.dart';

class _PhotolinePhotoRender extends SingleChildRenderObjectWidget {
  const _PhotolinePhotoRender({
    required this.loader,
    required this.sigma,
  });

  final PhotolineLoader loader;
  final double sigma;

  @override
  _PhotolinePhotoPaint createRenderObject(BuildContext context) => _PhotolinePhotoPaint(loader, sigma);

  @override
  void updateRenderObject(BuildContext context, _PhotolinePhotoPaint renderObject) => renderObject.update(loader, sigma);
}
