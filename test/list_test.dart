import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/library.dart';

void main() {
  testWidgets('rows come and go with an endless cache', (t) async {
    var rows = ['a', 'b'];
    final list = ScrollSnapController(snapBuilder: (i, _) => i < rows.length ? 80 : null);
    late StateSetter rebuild;
    await t.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (_, setState) {
            rebuild = setState;
            return ScrollSnap(
              controller: list,
              slivers: [
                SliverSnapList(
                  controller: list,
                  childCount: rows.length,
                  builder: (_, i) => Text(rows[i], key: ValueKey(rows[i])),
                ),
              ],
            );
          },
        ),
      ),
    );

    for (final next in ['ab', 'ab', 'acb', 'bac', 'c', 'abcdefghijklmnop', 'p']) {
      rebuild(() => rows = next.split(''));
      await t.pump();
      expect(t.takeException(), null, reason: next);
      for (var i = 0; i < rows.length; i++) {
        expect(t.getTopLeft(find.byKey(ValueKey(rows[i]), skipOffstage: false)).dy, i * 80, reason: '$next: ${rows[i]}');
      }
    }
  });
}
