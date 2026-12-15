import 'package:material_ui/material_ui.dart';

mixin StateRebuildMixin<T extends StatefulWidget> on State<T> {
  void rebuild([_]) {
    if (mounted) setState(() {});
  }
}
