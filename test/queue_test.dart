import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:photoline/src/loader/queue.dart';

/// 10 x 10 pixels.
const _size = 400;

Future<ui.Image> _image() {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(const ui.Rect.fromLTWH(0, 0, 10, 10), ui.Paint());
  return recorder.endRecording().toImage(10, 10);
}

class _Screen implements PhotoHolder {
  @override
  bool visible = true;
}

void main() {
  late void Function() tick;
  late PhotoQueue queue;
  late Map<String, Completer<ui.Image>> loads;
  late List<String> aborted;
  late List<String> loaded;

  void want(String uri, [Object holder = 'screen']) =>
      queue.want(uri, holder: holder, headers: () => null, body: () => null);

  setUp(() {
    loads = {};
    aborted = [];
    loaded = [];
    queue = PhotoQueue(onLoaded: loaded.add, onLoading: (_) {})
      ..fetch = (uri, {headers, body, required abort, required alive}) {
        tick = alive;
        final load = loads['$uri'] = Completer<ui.Image>();
        unawaited(
          abort.then((_) {
            if (load.isCompleted) return;
            aborted.add('$uri');
            load.completeError('aborted');
          }),
        );
        return load.future;
      };
  });

  testWidgets('a photo that has left the screen is not loaded', (tester) async {
    queue.maxLoads = 1;
    want('a');
    want('b');
    want('c');
    expect(loads.keys, ['a']);
    queue.release('b', 'screen');
    expect(queue['b']!.loading, isFalse);

    loads['a']!.complete((await tester.runAsync(_image))!);
    await tester.pump();
    await tester.pump();
    expect(loads.keys, ['a', 'c']);
    expect(loaded, ['a']);
    queue.release('c', 'screen');
    loads['c']!.completeError('end');
    await tester.pump();
  });

  testWidgets('a load stops when the photo leaves the screen', (tester) async {
    queue.maxLoads = 2;
    want('a');
    want('b');
    queue.release('a', 'screen');
    // Another painter took it in the same frame: nothing is lost.
    want('a', 'other');
    await tester.pump();
    expect(aborted, isEmpty);

    queue.release('a', 'other');
    await tester.pump();
    expect(aborted, ['a']);

    want('c');
    await tester.pump();
    expect(loads.keys, ['a', 'b', 'c']);

    // Back on the screen: it starts at once, giving up was not a failure.
    queue.release('b', 'screen');
    want('a');
    await tester.pump();
    expect(aborted, ['a', 'b']);
    expect(queue['a']!.loading, isTrue);
    for (final uri in ['a', 'c']) {
      queue.release(uri, 'screen');
      if (!loads[uri]!.isCompleted) loads[uri]!.completeError('end');
    }
    await tester.pump();
  });

  testWidgets('a frame shows one new photo', (tester) async {
    for (final uri in ['a', 'b', 'c']) {
      want(uri);
      loads[uri]!.complete((await tester.runAsync(_image))!);
    }
    await tester.idle();
    expect(loaded, isEmpty);
    for (var i = 1; i <= 3; i++) {
      await tester.pump();
      expect(loaded.length, i);
    }
  });

  testWidgets('memory is freed from the photos shown long ago', (tester) async {
    queue.maxBytes = _size * 2;
    Future<void> load(String uri, [Object holder = 'screen']) async {
      want(uri, holder);
      loads[uri]!.complete((await tester.runAsync(_image))!);
      await tester.pump();
      await tester.pump();
    }

    await load('a');
    await load('b');
    await load('c');
    // All of them are on the screen.
    expect(queue.bytes, _size * 3);

    queue.release('b', 'screen');
    await tester.idle();
    expect(queue['b']!.image, isNull);
    expect(queue.bytes, _size * 2);

    // Shown twice: one of the screens still needs it.
    want('a', 'other');
    queue
      ..release('a', 'screen')
      ..release('c', 'screen');
    await load('d');
    expect(queue['a']!.image, isNotNull);
    expect(queue['c']!.image, isNull);

    queue
      ..release('a', 'other')
      ..release('d', 'screen');
    await load('f');
    expect(queue['f']!.image, isNotNull);
    expect(queue.bytes, _size * 2);

    // It loads again.
    await load('b');
    expect(queue['b']!.image, isNotNull);
  });

  testWidgets('a photo that hangs is loaded again', (tester) async {
    want('a');
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 10));
      tick(); // slow, but the bytes are coming
    }
    expect(aborted, isEmpty);
    await tester.pump(const Duration(seconds: 16));
    expect(aborted, ['a']);
    expect(queue['a']!.loading, isFalse);
    want('a');
    expect(queue['a']!.loading, isTrue);
    loads['a']!.completeError('end');
    await tester.pump();
  });

  testWidgets('a covered screen does not take places', (tester) async {
    queue.maxLoads = 2;
    final under = _Screen();
    for (final uri in ['a', 'b', 'c', 'd']) {
      want(uri, under);
    }
    expect(loads.keys, ['a', 'b']);

    under.visible = false;
    want('x');
    want('y');
    await tester.pump();
    expect(aborted, ['a', 'b']);
    expect(loads.keys, ['a', 'b', 'x', 'y']);
    expect(queue['c']!.loading, isFalse);

    // Back: it paints and asks again.
    under.visible = true;
    queue
      ..release('x', 'screen')
      ..release('y', 'screen');
    want('c', under);
    await tester.pump();
    expect(loads.keys, contains('c'));
    queue.clear();
    await tester.pump();
  });

  testWidgets('nothing is left of the previous user', (tester) async {
    want('a');
    loads['a']!.complete((await tester.runAsync(_image))!);
    await tester.pump();
    await tester.pump();
    want('b');
    final late = loads['b']!;
    queue.clear();
    await tester.pump();
    expect(aborted, ['b']);
    expect((queue['a'], queue['b'], queue.bytes), (null, null, 0));

    // The same address again is a new load, of the new user.
    want('b');
    expect(loads['b'], isNot(late));
    queue.release('b', 'screen');
    await tester.pump(const Duration(minutes: 1));
    expect(loaded, ['a']);
  });
}
