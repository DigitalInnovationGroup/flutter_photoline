import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

class PhotolinePointerScrollNotification extends ScrollNotification {
  PhotolinePointerScrollNotification({
    required this.event,
    required super.metrics,
    required super.context,
  });

  final PointerScrollEvent event;
}
