import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/library.dart';

class _Album extends PhotolineController {
  _Album()
      : super(
          getPhotoCount: () => 9,
          getTile: (i) => ColoredBox(color: Colors.red, key: ValueKey(i)),
        );
}

const _width = 400.0;
const _height = 700.0;
const _closed = 345.0;
const _gap = 20.0;

void main() {
  late List<_Album> albums;
  late ScrollSnapController list;
  late int reloads;

  double extent(int i, double height) => lerpDouble(_closed, height + _gap, albums[i].fullScreenExpander.value)!;

  /// Measured on the screen, not computed from the same extents.
  double top(WidgetTester t, int i) => t.getTopLeft(find.byKey(ValueKey('album$i'), skipOffstage: false)).dy;

  Future<void> pump(WidgetTester t, {ScrollSnapHeaderController? header, bool snaps = true}) async {
    t.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(_width, _height);
    addTearDown(t.view.reset);
    reloads = 0;
    albums = [for (var i = 0; i < 8; i++) _Album()];
    list = ScrollSnapController(
      snapLastMax: true,
      snapArea: true,
      snapGap: _gap,
      headerHolder: header,
      onReload: () async => reloads++,
      snapCan: (i, d) => i < albums.length ? snaps : null,
      snapBuilder: (i, d) => i < albums.length ? extent(i, d.viewportMainAxisExtent) : null,
    );
    await t.pumpWidget(
      MaterialApp(
        home: ScrollSnap(
          controller: list,
          cacheExtent: 3,
          builder: (rebuild) => [
            SliverSnapList(
              controller: list,
              childCount: albums.length,
              builder: (_, i) => Photoline(
                key: ValueKey('album$i'),
                controller: albums[i],
                rebuilder: rebuild,
                photoStripeColor: Colors.black,
              ),
            ),
          ],
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 100));
  }

  // The photoline repaints forever, so pumpAndSettle never ends.
  Future<List<double>> track(WidgetTester t, int i, {void Function(int frame)? at}) async {
    final tops = [top(t, i)];
    for (var f = 0; f < 120; f++) {
      at?.call(f);
      await t.pump(const Duration(milliseconds: 16));
      tops.add(top(t, i));
    }
    return tops;
  }

  Future<void> settle(WidgetTester t) async {
    for (var f = 0; f < 120; f++) {
      await t.pump(const Duration(milliseconds: 16));
    }
  }

  void toggle(int i) => albums[i].photoline!.toPage(1);
  void close(int i) => albums[i].photoline!.close();

  void expectStill(List<double> tops, double value) {
    for (final top in tops) {
      expect(top, closeTo(value, .01));
    }
  }

  /// Without jumps and without a step back.
  void expectArrives(List<double> tops) {
    expect(tops.last, closeTo(0, .01));
    for (var i = 1; i < tops.length; i++) {
      expect(tops[i], lessThanOrEqualTo(tops[i - 1] + .01));
      expect(tops[i - 1] - tops[i], lessThan(60));
    }
  }

  testWidgets('the opened album comes to the top', (t) async {
    await pump(t);
    toggle(1);
    expectArrives(await track(t, 1));
    expect(albums[1].fullScreenExpander.value, 1);
  });

  testWidgets('an aligned album closes in place', (t) async {
    await pump(t);
    toggle(2);
    await settle(t);
    close(2);
    expectStill(await track(t, 2), 0);
  });

  testWidgets('the last album closes in place', (t) async {
    await pump(t);
    list.jumpTo(_closed * 7);
    await settle(t);
    toggle(7);
    await settle(t);
    close(7);
    expectStill(await track(t, 7), 0);
  });

  testWidgets('an album opens while the one above closes', (t) async {
    await pump(t);
    toggle(0);
    await settle(t);
    list.position.forcePixels(400);
    await t.pump();
    final tops = await track(t, 1, at: (f) {
      if (f == 0) close(0);
      if (f == 3) toggle(1);
    });
    expectArrives(tops);
  });

  testWidgets('an album closes above the screen', (t) async {
    await pump(t);
    toggle(0);
    await settle(t);
    list.jumpTo(_height + _gap);
    await settle(t);
    close(0);
    expectStill(await track(t, 1), 0);
  });

  testWidgets('a fling while an album opens', (t) async {
    await pump(t);
    toggle(1);
    expectArrives(await track(t, 1, at: (f) {
      if (f == 8) list.position.goBallistic(600);
    }));
  });

  testWidgets('a fling while the album above closes', (t) async {
    await pump(t);
    toggle(0);
    await settle(t);
    final tops = await track(t, 1, at: (f) {
      if (f == 0) close(0);
      if (f == 4) list.position.goBallistic(600);
    });
    expectArrives(tops);
  });

  testWidgets('the finger holds the list while an album above closes', (t) async {
    await pump(t, snaps: false);
    toggle(0);
    await settle(t);
    list.jumpTo(_height + _gap + 50);
    await settle(t);
    final gesture = await t.startGesture(const Offset(200, 500));
    // The first moves are spent on recognizing the drag.
    for (var i = 0; i < 4; i++) {
      await gesture.moveBy(const Offset(0, -10));
      await t.pump(const Duration(milliseconds: 16));
    }
    var expected = top(t, 1);
    close(0);
    for (var f = 0; f < 45; f++) {
      await gesture.moveBy(const Offset(0, -1));
      await t.pump(const Duration(milliseconds: 16));
      expected -= 1;
      expect(top(t, 1), closeTo(expected, .01));
    }
    await gesture.up();
    await settle(t);
  });

  testWidgets('an album shrinking over the top stops at the next one', (t) async {
    await pump(t, snaps: false);
    toggle(0);
    await settle(t);
    list.jumpTo(600);
    await t.pump();
    expect(top(t, 1), closeTo(120, .01));
    close(0);
    expectArrives(await track(t, 1));
  });

  testWidgets('an album grows down when nothing aligns it', (t) async {
    await pump(t, snaps: false);
    list.jumpTo(100);
    await t.pump();
    albums[0].fullScreenExpander.value = .5;
    await t.pump();
    expect(top(t, 0), closeTo(-100, .01));
  });

  testWidgets('scroll to the next album while one above closes', (t) async {
    await pump(t);
    toggle(0);
    await settle(t);
    final tops = await track(t, 1, at: (f) {
      if (f == 0) close(0);
      if (f == 5) list.position.photolineScrollToNext(1);
    });
    expectArrives(tops);
  });

  testWidgets('rotation keeps the album, also on the way to it', (t) async {
    await pump(t);
    list.jumpTo(_closed * 2);
    await settle(t);
    t.view.physicalSize = const Size(_height, _width);
    await t.pump();
    expect(top(t, 2), closeTo(0, .01));
    await settle(t);

    t.view.physicalSize = const Size(_width, _height);
    await t.pump();
    toggle(3);
    final tops = await track(t, 3, at: (f) {
      if (f == 10) t.view.physicalSize = const Size(_width, _height - 100);
    });
    expect(tops.last, closeTo(0, .01));
  });

  testWidgets('pull to refresh', (t) async {
    await pump(t);
    final gesture = await t.startGesture(const Offset(200, 100));
    for (var i = 0; i < 30; i++) {
      await gesture.moveBy(const Offset(0, 15));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(list.refreshPull.value, greaterThan(0));
    await gesture.up();
    await settle(t);
    expect(reloads, 1);
    expect(list.refreshPull.value, 0);
    expect(list.position.pixels, 0);
  });

  testWidgets('the header collapses and expands', (t) async {
    final header = ScrollSnapHeaderController();
    await pump(t, header: header);
    expect(header.height.value, header.maxHeight);
    final at = list.position.pixels;

    await t.dragFrom(const Offset(200, 600), const Offset(0, -260));
    await settle(t);
    expect(header.height.value, header.minHeight);

    await t.dragFrom(const Offset(200, 300), const Offset(0, 390));
    await settle(t);
    await t.dragFrom(const Offset(200, 300), const Offset(0, 390));
    await settle(t);
    expect(header.height.value, header.maxHeight);
    expect(list.position.pixels, at);
  });

  testWidgets('a reload that empties the list for a moment', (t) async {
    await pump(t);
    list.jumpTo(_closed * 3);
    await settle(t);
    final saved = albums;
    albums = [];
    list.position.applyViewportDimension(_height);
    albums = saved;
    await settle(t);
    expect(top(t, 3), closeTo(0, .01));
  });
}
