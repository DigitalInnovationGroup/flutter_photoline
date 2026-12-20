import 'package:material_ui/material_ui.dart';
import 'package:photoline/library.dart';

/// [SliverVariedExtentList] with the extents of [ScrollSnapController.snapBuilder].
class SliverSnapList extends SliverVariedExtentList {
  SliverSnapList({
    super.key,
    required ScrollSnapController controller,
    required NullableIndexedWidgetBuilder builder,
    required int childCount,
  }) : super(
         delegate: SliverChildBuilderDelegate(
           builder,
           childCount: childCount,
           addAutomaticKeepAlives: false,
           addRepaintBoundaries: false,
           addSemanticIndexes: false,
         ),
         // A new closure on every build: an equal one skips the layout, and the
         // extents animate behind the same builder.
         itemExtentBuilder: (index, dimensions) {
           final snapBuilder = controller.snapBuilder;
           return snapBuilder == null ? 100 : snapBuilder(index, dimensions);
         },
       );
}
