import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/library.dart';

class _Tile extends StatefulWidget {
  const _Tile(this.album, this.index, {super.key});

  final _Album album;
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
  Widget buildContent() => const SizedBox.expand();
}

class _Album extends PhotolineController {
  _Album(this.photos)
      : super(
          getPhotoCount: () => photos.length,
          onRemove: photos.removeAt,
          onReorder: (from, to) => photos.insert(to, photos.removeAt(from)),
        );

  final List<String> photos;
  _HostState? host;

  @override
  Widget Function(int index) get getTile => (i) => _Tile(this, i, key: ValueKey(photos[i]));

  @override
  State? Function() get getTransferState => () => host;

  @override
  void Function(State from, int fi, State target, int ti) get onTransfer => (from, fi, to, ti) {
        final photo = (from as _HostState).widget.album.photos.removeAt(fi);
        (to as _HostState).widget.album.photos.insert(ti, photo);
      };
}

class _Host extends StatefulWidget {
  const _Host(this.album, {super.key});

  final _Album album;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 200,
        child: Photoline(controller: widget.album..host = this, photoStripeColor: Colors.black),
      );
}

void main() {
  late _Album a, b;
  late PhotolineHolderDragController drag;

  Future<void> show(WidgetTester tester, {bool first = true}) => tester.pumpWidget(
        MaterialApp(
          home: PhotolineHolder(
            dragController: drag,
            child: Column(
              children: [
                if (first) _Host(a, key: const ValueKey('a')) else const SizedBox(height: 200),
                _Host(b, key: const ValueKey('b')),
              ],
            ),
          ),
        ),
      );

  Future<void> run(WidgetTester tester, int ms, {int frame = 16}) async {
    for (var t = 0; t < ms; t += frame) {
      await tester.pump(Duration(milliseconds: frame));
    }
  }

  Future<TestGesture> take(WidgetTester tester, Offset from) async {
    a = _Album(['a0', 'a1', 'a2', 'a3']);
    b = _Album(['b0', 'b1', 'b2']);
    drag = PhotolineHolderDragController(snapController: ScrollSnapController());
    await show(tester);
    await run(tester, 50);
    final gesture = await tester.startGesture(from);
    await run(tester, kLongPressTimeout.inMilliseconds + 50);
    expect(a.action.value, PhotolineAction.drag);
    return gesture;
  }

  Future<void> move(WidgetTester tester, TestGesture gesture, Offset by, {int frame = 16}) async {
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(by / 10);
      await tester.pump(Duration(milliseconds: frame));
    }
    await run(tester, 800, frame: frame);
  }

  void expectDone() {
    expect(drag.isDrag || drag.isDragClose, isFalse);
    for (final album in [a, b]) {
      expect(album.action.value, PhotolineAction.close);
      expect(album.isDragStart, isFalse);
    }
  }

  for (final frame in [16, 8]) {
    testWidgets('a photo changes its place, $frame ms frames', (tester) async {
      final gesture = await take(tester, const Offset(130, 100));
      await move(tester, gesture, const Offset(270, 0), frame: frame);
      await gesture.up();
      await run(tester, 500, frame: frame);
      expect(a.photos, ['a1', 'a0', 'a2', 'a3']);
      expectDone();
    });
  }

  testWidgets('a photo moves to another album', (tester) async {
    final gesture = await take(tester, const Offset(130, 100));
    await move(tester, gesture, const Offset(0, 200));
    await gesture.up();
    await run(tester, 500);
    expect(a.photos, ['a1', 'a2', 'a3']);
    expect(b.photos, ['a0', 'b0', 'b1', 'b2']);
    expectDone();
  });

  testWidgets('a photo is removed outside of the albums', (tester) async {
    final gesture = await take(tester, const Offset(130, 100));
    await move(tester, gesture, const Offset(0, 390));
    await gesture.up();
    await run(tester, 500);
    expect(a.photos, ['a1', 'a2', 'a3']);
    expectDone();
  });

  testWidgets('the album the photo is taken from leaves the screen', (tester) async {
    final gesture = await take(tester, const Offset(130, 100));
    await move(tester, gesture, const Offset(0, 200));
    await show(tester, first: false);
    await move(tester, gesture, const Offset(10, 0));
    await gesture.up();
    await run(tester, 500);
    expectDone();
    await show(tester);
    await run(tester, 50);
    expectDone();
    expect(find.byType(_Tile), findsNWidgets(a.photos.length + b.photos.length));
  });
}
