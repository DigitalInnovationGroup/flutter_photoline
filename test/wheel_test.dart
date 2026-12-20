import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/library.dart';

class _Album extends PhotolineController {
  _Album(int count)
      : super(
          getPhotoCount: () => count,
          getTile: (i) => ColoredBox(color: Colors.red, key: ValueKey(i)),
        );
}

void main() {
  late List<_Album> albums;
  late ScrollSnapController list;

  Future<void> pump(WidgetTester tester, int photos) async {
    albums = [for (var i = 0; i < 8; i++) _Album(photos)];
    list = ScrollSnapController();
    await tester.pumpWidget(
      MaterialApp(
        home: ScrollSnap(
          controller: list,
          slivers: [
            SliverList.list(
              children: [
                for (final a in albums)
                  SizedBox(height: 300, child: Photoline(controller: a, rebuilder: () {}, photoStripeColor: Colors.black)),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  // The photoline repaints forever, so pumpAndSettle never ends.
  Future<void> wheel(WidgetTester tester, Offset delta, {PointerDeviceKind kind = PointerDeviceKind.mouse}) async {
    final pointer = TestPointer(1, kind)..hover(const Offset(400, 150));
    await tester.sendEventToBinding(pointer.scroll(delta));
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  for (final kind in [PointerDeviceKind.mouse, PointerDeviceKind.trackpad]) {
    testWidgets('${kind.name}: the album first, the list after its end', (tester) async {
      await pump(tester, 9);
      final album = albums.first;

      await wheel(tester, const Offset(0, 100), kind: kind);
      expect(album.position.pixels, greaterThan(0));
      expect(list.position.pixels, 0);

      for (var i = 0; i < 20 && album.position.pixels < album.position.maxScrollExtent; i++) {
        await wheel(tester, const Offset(0, 100), kind: kind);
      }
      expect(album.position.pixels, album.position.maxScrollExtent);
      expect(list.position.pixels, 0);

      // A little sideways must not give the step back to the album.
      await wheel(tester, const Offset(-3, 100), kind: kind);
      expect(album.position.pixels, album.position.maxScrollExtent);
      expect(list.position.pixels, greaterThan(0));
    });
  }

  testWidgets('back at the start of the album scrolls the list', (tester) async {
    await pump(tester, 9);
    list.jumpTo(300);
    await tester.pump();
    await wheel(tester, const Offset(0, -100));
    expect(albums[1].position.pixels, 0);
    expect(list.position.pixels, lessThan(300));
  });

  testWidgets('an album that fits leaves the wheel to the list', (tester) async {
    await pump(tester, 2);
    await wheel(tester, const Offset(0, 100));
    expect(list.position.pixels, greaterThan(0));
  });

  testWidgets('the album is still dragged and scrolled sideways', (tester) async {
    await pump(tester, 9);
    await wheel(tester, const Offset(100, 0), kind: PointerDeviceKind.trackpad);
    final pixels = albums.first.position.pixels;
    expect(pixels, greaterThan(0));
    await tester.dragFrom(const Offset(400, 150), const Offset(-300, 0));
    await tester.pump();
    expect(albums.first.position.pixels, greaterThan(pixels));
    expect(list.position.pixels, 0);
  });
}
