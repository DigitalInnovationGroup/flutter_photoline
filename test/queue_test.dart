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

void main() {
  late PhotoQueue queue;
  late Map<String, Completer<ui.Image>> loads;
  late List<String> aborted;
  late List<String> loaded;

  void want(String uri, [Object? holder = 'screen']) =>
      queue.want(uri, holder: holder, headers: () => null, body: () => null);

  setUp(() {
    loads = {};
    aborted = [];
    loaded = [];
    queue = PhotoQueue(onLoaded: loaded.add, onLoading: (_) {})
      ..fetch = (uri, {headers, body, required abort}) {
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

  testWidgets('a needless load gives its place up only when it is wanted', (tester) async {
    queue.maxLoads = 2;
    want('a');
    want('b');
    queue.release('a', 'screen');
    await tester.pump();
    expect(aborted, isEmpty);

    want('c');
    await tester.pump();
    expect(aborted, ['a']);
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
    Future<void> load(String uri, [Object? holder = 'screen']) async {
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

    // Without a holder nobody can tell that it is free.
    await load('e', null);
    queue
      ..release('a', 'other')
      ..release('d', 'screen');
    await load('f');
    expect(queue['e']!.image, isNotNull);
    expect(queue['f']!.image, isNotNull);
    expect(queue.bytes, _size * 2);

    // It loads again.
    await load('b');
    expect(queue['b']!.image, isNotNull);
  });

  testWidgets('a photo that hangs is loaded again', (tester) async {
    want('a');
    await tester.pump(const Duration(seconds: 11));
    expect(aborted, ['a']);
    expect(queue['a']!.loading, isFalse);
    want('a');
    expect(queue['a']!.loading, isTrue);
    loads['a']!.completeError('end');
    await tester.pump();
  });
}
