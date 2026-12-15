import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

class PhotolineAlbumPhotoDummy extends StatelessWidget {
  const PhotolineAlbumPhotoDummy({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      return ClipRect(
        child: OverflowBox(
          minWidth: 0,
          minHeight: 0,
          maxWidth: double.infinity,
          maxHeight: double.infinity,
          child: SizedBox(
            height: math.max(0, constraints.maxHeight - 20),
            child: child,
          ),
        ),
      );
    },
  );
}
