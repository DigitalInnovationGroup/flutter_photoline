import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/library.dart';

/// The test binding answers 400 to every request, so a real load always fails.
class _Loader extends PhotolineLoader {
  _Loader(this.uri);

  @override
  final String uri;

  ui.Image? ready;
  int requests = 0;
  int paints = 0;

  @override
  ui.Image? get image => ready;

  @override
  Map<String, String>? get headers {
    requests++;
    return null;
  }

  @override
  Color? get stripe {
    paints++;
    return null;
  }

  @override
  int get width => 10;

  @override
  int get height => 10;
}

class _Album extends PhotolineController {
  _Album(_Loader loader)
      : super(
          getPhotoCount: () => 1,
          getLoader: (_) => loader,
          getTile: (_) => const SizedBox.expand(),
        );
}

class _Tile extends StatefulWidget {
  const _Tile(this.album, this.index, {super.key});

  final _Tiles album;
  final int index;

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> with PhotolineTileMixin {
  @override
  PhotolineController get photoline => widget.album;

  @override
  int get index => widget.index;

  @override
  Widget buildContent() {
    widget.album.built[index] = loader!.loading;
    return const SizedBox.expand();
  }
}

class _Tiles extends PhotolineController {
  _Tiles(this.loaders);

  final List<_Loader> loaders;
  final built = <int, bool>{};

  @override
  ValueGetter<int> get getPhotoCount => () => loaders.length;

  @override
  PhotolineLoader? Function(int index) get getLoader => (i) => loaders[i];

  @override
  Widget Function(int index) get getTile => (i) => _Tile(this, i, key: ValueKey(i));
}

Future<ui.Image> _image() {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(const Rect.fromLTWH(0, 0, 10, 10), Paint());
  return recorder.endRecording().toImage(10, 10);
}

void main() {
  final hosts = <String, Widget Function(_Loader)>{
    'album': (loader) => Photoline(controller: _Album(loader), photoStripeColor: Colors.black),
    'photo': (loader) => PhotolinePhoto(loader: loader, sigma: 1),
  };

  for (final MapEntry(key: name, value: host) in hosts.entries) {
    testWidgets('$name: a failed load repeats while it is on the screen', (tester) async {
      final loader = _Loader('http://localhost/$name-fail');
      await tester.pumpWidget(MaterialApp(home: host(loader)));
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(loader.requests, inInclusiveRange(4, 12));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
      final requests = loader.requests;
      await tester.pump(const Duration(seconds: 10));
      expect(loader.requests, requests);
    });

    testWidgets('$name: a loaded image is painted', (tester) async {
      final loader = _Loader('')..ready = null;
      await tester.pumpWidget(MaterialApp(home: host(loader)));
      await tester.pumpAndSettle();
      final paints = loader.paints;
      loader.ready = await tester.runAsync(_image);
      PhotolineLoaderNotifier.instance.notify = '$name loaded';
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 16));
      expect(loader.paints, greaterThan(paints));
    });
  }

  testWidgets('only the tiles on the screen are loading', (tester) async {
    final album = _Tiles([for (var i = 0; i < 6; i++) _Loader('http://localhost/tile-$i')]);
    await tester.pumpWidget(MaterialApp(home: Photoline(controller: album, photoStripeColor: Colors.black)));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect([for (var i = 0; i < 6; i++) album.built[i]], [true, true, true, false, false, false]);

    album.position.jumpToPage(3);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect([for (var i = 3; i < 6; i++) album.built[i]], everyElement(isTrue));
    // Let the pending loads end.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  });

  testWidgets('a photo fades in and stops', (tester) async {
    final loader = _Loader('');
    await tester.pumpWidget(MaterialApp(home: PhotolinePhoto(loader: loader, sigma: 1)));
    await tester.pumpAndSettle();
    expect(loader.opacity, 0);

    loader.ready = await tester.runAsync(_image);
    PhotolineLoaderNotifier.instance.notify = 'fade';
    await tester.pump();
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(loader.opacity, closeTo(.48, .05));
    await tester.pumpAndSettle();
    expect(loader.opacity, 1);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
