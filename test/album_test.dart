import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/library.dart';

class _Album extends PhotolineController {
  _Album(int count, {int adders = 0, bool pager = false}) : this._([for (var i = 0; i < count; i++) i], adders, pager);

  _Album._(this.photos, this.adders, bool pager)
      : super(
          getPhotoCount: () => photos.length,
          onAdd: (i, photo) => photos.insert(i, photo as int),
          onRemove: photos.removeAt,
          getPagerSize: pager ? () => 40 : null,
          getPagerItem: pager ? (i, _) => [Text('star $i')] : null,
        );

  final List<int> photos;
  final int adders;
  int builds = 0;

  /// The photo the tile shows as opened, read while the tile builds.
  final shown = <int, bool>{};

  @override
  Widget Function(int index) get getTile => (i) => Builder(
        key: ValueKey('photo ${photos[i]}'),
        builder: (_) {
          builds++;
          shown[photos[i]] = pageActiveOpenComplete.value == i;
          return const SizedBox.expand();
        },
      );

  @override
  int get getPagerIndexOffset => adders;
}

const _width = 800.0;
const _open = _width * .8;
const _side = _width * .1;

Future<void> _show(WidgetTester tester, _Album? album, {double width = _width}) => tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: width,
            height: 300,
            child: album == null ? null : Photoline(controller: album, photoStripeColor: Colors.black),
          ),
        ),
      ),
    );

Future<void> _run(WidgetTester tester, int ms, {int frame = 16}) async {
  for (var t = 0; t < ms; t += frame) {
    await tester.pump(Duration(milliseconds: frame));
  }
}

Future<void> _openPage(WidgetTester tester, _Album album, int page) async {
  album.photoline!.toPage(page);
  await _run(tester, 900);
  expect(album.action.value, PhotolineAction.open);
}

Rect _photo(WidgetTester tester, int photo) => tester.getRect(find.byKey(ValueKey('photo $photo'), skipOffstage: false));

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.macOS, TargetPlatform.android]) {
    for (final open in [false, true]) {
      testWidgets('${platform.name}: a fling stops at the edges, ${open ? 'open' : 'closed'}', (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        final album = _Album(9);
        await _show(tester, album);
        await _run(tester, 50);
        if (open) await _openPage(tester, album, 4);
        final position = album.position;

        for (final velocity in [1000.0, 8000.0, -1000.0, -8000.0]) {
          position.jumpToPage(velocity > 0 ? position.pageLast.round() - 1 : 1);
          await _run(tester, 50);
          position.goBallistic(velocity);
          for (var i = 0; i < 90; i++) {
            await tester.pump(const Duration(milliseconds: 16));
            expect(position.pixels, inInclusiveRange(position.minScrollExtent, position.maxScrollExtent));
          }
          expect(position.pixels, velocity > 0 ? position.maxScrollExtent : position.minScrollExtent);
        }
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }

  testWidgets('tiles do not build while nothing happens', (tester) async {
    final album = _Album(30);
    await _show(tester, album);
    await _run(tester, 500);
    album.builds = 0;
    await _run(tester, 500);
    expect(album.builds, 0);
  });

  testWidgets('no frames are drawn while nothing happens', (tester) async {
    final album = _Album(6);
    await _show(tester, album);
    await tester.pumpAndSettle();
    expect(tester.binding.hasScheduledFrame, isFalse);

    album.photoline!.toPage(2);
    await tester.pumpAndSettle();
    expect(album.action.value, PhotolineAction.open);
    expect(_photo(tester, 2), const Rect.fromLTWH(_side, 0, _open, 300));

    await tester.timedDragFrom(const Offset(500, 150), const Offset(-300, 0), const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(_photo(tester, 3), const Rect.fromLTWH(_side, 0, _open, 300));

    album.photoline!.close();
    await tester.pumpAndSettle();
    expect(album.action.value, PhotolineAction.close);

    album.position.jumpToPage(0);
    album.removeItem(0);
    await tester.pumpAndSettle();
    expect(album.photos, [1, 2, 3, 4, 5]);
    expect(_photo(tester, 1).left, 0);

    album.addItemPhotoline(0, 100);
    await tester.pumpAndSettle();
    expect(_photo(tester, 100), rectMoreOrLessEquals(const Rect.fromLTWH(0, 0, _width / 3, 300)));

    album.addItemUpload(0, 101);
    await tester.pumpAndSettle();
    expect(album.action.value, PhotolineAction.close);
    expect(_photo(tester, 101).left, 0);
  });

  testWidgets('photos being removed go on when the album comes back', (tester) async {
    final album = _Album(6);
    await _show(tester, album);
    await tester.pump();
    album.removeItem(1);
    await _run(tester, 100);
    await _show(tester, null);
    await _show(tester, album);
    await tester.pumpAndSettle();
    expect(album.photos, [0, 2, 3, 4, 5]);
  });

  testWidgets('tiles see the page change while the opened album is swiped', (tester) async {
    final album = _Album(5);
    await _show(tester, album);
    await _run(tester, 50);
    await _openPage(tester, album, 1);
    expect([for (var i = 0; i < 5; i++) album.shown[i]], [false, true, false, false, false]);

    await tester.timedDragFrom(const Offset(500, 150), const Offset(-300, 0), const Duration(milliseconds: 400));
    expect(album.shown.values, everyElement(false));
    await _run(tester, 1500);
    expect([for (var i = 0; i < 5; i++) album.shown[i]], [false, false, true, false, false]);
  });

  group('the album leaves the screen', () {
    testWidgets('while opening: comes back opened', (tester) async {
      final album = _Album(6);
      await _show(tester, album);
      await _run(tester, 50);
      album.photoline!.toPage(2);
      await _run(tester, 200);
      await _show(tester, null);
      expect(album.photoline, isNull);
      await _run(tester, 50);

      await _show(tester, album);
      expect(album.action.value, PhotolineAction.open);
      expect(album.fullScreenExpander.value, 1);
      expect(_photo(tester, 2), const Rect.fromLTWH(_side, 0, _open, 300));

      album.photoline!.close();
      await _run(tester, 900);
      expect(album.action.value, PhotolineAction.close);
    });

    testWidgets('while closing: comes back closed', (tester) async {
      final album = _Album(6);
      await _show(tester, album);
      await _run(tester, 50);
      await _openPage(tester, album, 3);
      album.photoline!.close();
      await _run(tester, 200);
      await _show(tester, null);

      await _show(tester, album);
      expect(album.action.value, PhotolineAction.close);
      expect(album.fullScreenExpander.value, 0);
      expect(_photo(tester, 3).left, inInclusiveRange(0, _width - 1));
      await _openPage(tester, album, 2);
    });

    testWidgets('together with its controller', (tester) async {
      final album = _Album(6);
      await _show(tester, album);
      await _run(tester, 50);
      album.photoline!.toPage(2);
      await _run(tester, 200);
      final gone = tester.pumpWidget(const SizedBox());
      album.dispose();
      await gone;
      await _run(tester, 50);
    });

    for (final open in [false, true]) {
      testWidgets('the first frame shows the same page, ${open ? 'open' : 'closed'}', (tester) async {
        final album = _Album(9);
        await _show(tester, album);
        await _run(tester, 50);
        if (open) {
          await _openPage(tester, album, 4);
        } else {
          album.position.jumpToPage(4);
          await _run(tester, 50);
        }
        final before = _photo(tester, 4);
        await _show(tester, null);
        await _show(tester, album);
        expect(_photo(tester, 4), rectMoreOrLessEquals(before));
      });
    }

    testWidgets('photos can still be added', (tester) async {
      final album = _Album(3);
      await _show(tester, album);
      await _run(tester, 50);
      await _show(tester, null);
      expect(album.canStartAdd, isFalse);
      album.addItemUpload(0, 100);
      expect(album.photos, [100, 0, 1, 2]);
      await _show(tester, album);
      expect(_photo(tester, 100).left, 0);
    });
  });

  testWidgets('speed does not depend on the frame rate', (tester) async {
    final times = <int, List<int>>{};
    for (final frame in [16, 8]) {
      final album = _Album(6);
      await _show(tester, album);
      await _run(tester, 160, frame: frame);

      Future<int> until(bool Function() done) async {
        var ms = 0;
        while (!done() && ms < 3000) {
          await tester.pump(Duration(milliseconds: frame));
          ms += frame;
        }
        return ms;
      }

      album.removeItem(1);
      final remove = await until(() => album.photos.length == 5);
      album.addItemPhotoline(0, 100);
      times[frame] = [remove, await until(() => album.mod.isEmpty)];
      await _show(tester, null);
    }
    for (var i = 0; i < 2; i++) {
      expect(times[8]![i], closeTo(times[16]![i], 24));
      expect(times[16]![i], closeTo(480, 40));
    }
  });

  testWidgets('an adder and a single photo open', (tester) async {
    final album = _Album(2, adders: 1);
    await _show(tester, album);
    await _run(tester, 50);
    await _openPage(tester, album, 1);
    expect(album.position.page, 1);
    expect(_photo(tester, 1), const Rect.fromLTWH(0, 0, _open, 300));
    album.photoline!.close();
    await _run(tester, 900);
    expect(_photo(tester, 0).left, 0);
  });

  testWidgets('pages and pixels are the inverse of each other', (tester) async {
    for (final adders in [0, 1]) {
      for (final count in [1, 2, 3, 4, 7]) {
        if (count <= adders) continue;
        final album = _Album(count, adders: adders);
        await _show(tester, album);
        await _run(tester, 50);
        await _openPage(tester, album, adders);
        final position = album.position;
        expect(position.getPixelsFromPage(count - 1.0), closeTo(position.maxScrollExtent, 1e-6));
        for (var page = adders.toDouble(); page <= count - 1; page += .25) {
          expect(position.getPageFromPixels(position.getPixelsFromPage(page)), closeTo(page, 1e-6));
        }
        await _show(tester, null);
      }
    }
  });

  testWidgets('another controller takes the album over', (tester) async {
    final first = _Album(6);
    final second = _Album(4, pager: true);
    await _show(tester, first);
    await _run(tester, 50);
    first.photoline!.toPage(2);
    await _run(tester, 100);

    await _show(tester, second);
    await _run(tester, 50);
    expect(first.photoline, isNull);
    expect(first.hasClients, isFalse);
    expect(first.action.value, PhotolineAction.open);
    expect(second.photoline, isNotNull);
    await _openPage(tester, second, 1);
    expect(_photo(tester, 1).width, _open);
  });

  testWidgets('the pager goes away in the middle of its animation', (tester) async {
    final album = _Album(6, pager: true);
    await _show(tester, album);
    await _run(tester, 50);
    album.photoline!.toPage(0);
    await _run(tester, 100);
    await _show(tester, null);
  });

  testWidgets('a wider screen does not push a short album off', (tester) async {
    final album = _Album(2);
    await _show(tester, album, width: 400);
    await _run(tester, 50);
    await _show(tester, album);
    expect(_photo(tester, 0).left, 0);
  });
}
