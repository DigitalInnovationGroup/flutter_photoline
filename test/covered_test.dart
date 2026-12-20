import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/library.dart';

class _Photo extends PhotolineLoader {
  _Photo(this.uri);

  @override
  final String uri;

  @override
  int get width => 10;

  @override
  int get height => 10;

  @override
  Color? get stripe => null;
}

/// Like the navigator of an app: all screens are alive, only one paints.
Widget _screens(List<PhotolineLoader> photos, int shown) => Directionality(
  textDirection: TextDirection.ltr,
  child: Stack(
    children: [
      for (final (i, photo) in photos.indexed)
        Offstage(
          key: ValueKey(i),
          offstage: i != shown,
          child: RepaintBoundary(
            child: SizedBox(width: 100, height: 100, child: PhotolinePhoto(loader: photo, sigma: 1)),
          ),
        ),
    ],
  ),
);

void main() {
  testWidgets('a covered screen stops loading and goes on when it is back', (tester) async {
    final log = <String>[];
    final queue = PhotolineLoader.queue
      ..maxLoads = 1
      ..fetch = (uri, {headers, body, required abort, required alive}) {
        log.add('load $uri');
        final load = Completer<ui.Image>();
        unawaited(
          abort.then((_) {
            log.add('abort $uri');
            load.completeError('aborted');
          }),
        );
        return load.future;
      };
    final photos = [_Photo('a'), _Photo('b')];

    await tester.pumpWidget(_screens(photos, 0));
    expect(log, ['load a']);

    await tester.pumpWidget(_screens(photos, 1));
    await tester.pump();
    expect(log, unorderedEquals(['load a', 'abort a', 'load b']));
    await tester.pump(const Duration(seconds: 5));
    expect(log.length, 3, reason: 'the covered one does not ask');

    await tester.pumpWidget(_screens(photos, 0));
    await tester.pump();
    await tester.pump();
    expect(log.skip(3), unorderedEquals(['abort b', 'load a']));

    // Covered by a screen without photos
    await tester.pumpWidget(_screens(photos, 2));
    PhotolineLoader.dropCovered();
    await tester.pump();
    expect(log.skip(5), ['abort a']);
    await tester.pumpWidget(_screens(photos, 0));
    await tester.pump();
    await tester.pump();
    expect(log.skip(6), ['load a']);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
    expect(log.skip(7), ['abort a']);
    queue.clear();
  });
}
