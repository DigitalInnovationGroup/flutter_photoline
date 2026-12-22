import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:photoline/library.dart';

const _row = 50.0;
const _height = 300.0;

/// Folds like the app's Hider: what stays visible offers itself to be held
class _Fold extends StatefulWidget {
  const _Fold({super.key, required this.visible, required this.index});

  final bool visible;
  final int index;

  @override
  State<_Fold> createState() => _FoldState();
}

class _FoldState extends State<_Fold> with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(vsync: this, duration: const Duration(milliseconds: 300), value: widget.visible ? 1 : 0);
  final _key = GlobalKey();

  @override
  void didUpdateWidget(covariant _Fold oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible == oldWidget.visible) {
      final position = Scrollable.maybeOf(context)?.position;
      final box = _key.currentContext?.findRenderObject();
      if (widget.visible && _animation.isCompleted && position is ScrollSnapPosition && box is RenderBox) position.holdInPlace(box);
      return;
    }
    if (widget.visible) {
      _animation.forward();
    } else {
      _animation.reverse();
    }
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _animation,
    builder: (context, child) => ClipRect(
      child: Align(alignment: Alignment.bottomCenter, heightFactor: _animation.value, child: child),
    ),
    child: SizedBox(key: _key, height: _row, child: Text('row ${widget.index}')),
  );
}

void main() {
  late ScrollSnapController controller;
  late List<bool> visible;
  late List<int> ids;

  Future<void> show(WidgetTester tester) => tester.pumpWidget(
    MaterialApp(
      home: Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: 400,
          height: _height,
          child: ScrollSnap(
            controller: controller,
            slivers: [
              SliverList(
                delegate: SliverChildListDelegate([for (final i in ids) _Fold(key: ValueKey(i), index: i, visible: visible[i])]),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  double top(WidgetTester tester, int i) => tester.getTopLeft(find.text('row $i')).dy;

  /// Every frame of the folding: [check], then a few frames more for a spring
  Future<void> fold(WidgetTester tester, void Function() check) async {
    for (var t = 0; t < 400; t += 16) {
      await tester.pump(const Duration(milliseconds: 16));
      check();
    }
    await tester.pump(const Duration(seconds: 1));
    check();
  }

  setUp(() {
    controller = ScrollSnapController(freeMaxExtend: true);
    visible = List.filled(30, true);
    ids = List.generate(30, (i) => i);
  });

  testWidgets('parts above fold away: the top one on the screen stays put', (tester) async {
    await show(tester);
    controller.jumpTo(12 * _row);
    await tester.pump();
    expect(top(tester, 12), 0);

    for (var i = 0; i < 10; i++) {
      visible[i] = false;
    }
    await show(tester);
    await fold(tester, () => expect(top(tester, 12), moreOrLessEquals(0, epsilon: .5)));
    expect(controller.position.pixels, moreOrLessEquals(2 * _row, epsilon: .5));

    // and unfold back
    for (var i = 0; i < 10; i++) {
      visible[i] = true;
    }
    await show(tester);
    await fold(tester, () => expect(top(tester, 12), moreOrLessEquals(0, epsilon: .5)));
  });

  testWidgets('at the end: the content shrinks, the position never leaves it and does not spring', (tester) async {
    await show(tester);
    final max = controller.position.maxScrollExtent;
    controller.jumpTo(max);
    await tester.pump();

    for (final i in [2, 3, 4, 27, 28, 29]) {
      visible[i] = false;
    }
    await show(tester);
    await fold(tester, () {
      final p = controller.position;
      expect(p.pixels, lessThanOrEqualTo(p.maxScrollExtent + .5));
      expect(p.activity is BallisticScrollActivity, false, reason: 'no spring back');
    });
    expect(controller.position.pixels, moreOrLessEquals(max - 6 * _row, epsilon: .5));
  });

  testWidgets('everything that stays is above the screen: the end follows down, no spring', (tester) async {
    await show(tester);
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pump();

    // rows 24..29 are on the screen, all of them fold, and 20..23 above too
    for (var i = 20; i < 30; i++) {
      visible[i] = false;
    }
    await show(tester);
    var last = controller.position.pixels;
    await fold(tester, () {
      final p = controller.position;
      expect(p.pixels, lessThanOrEqualTo(p.maxScrollExtent + .5));
      expect(p.pixels, lessThanOrEqualTo(last + .5), reason: 'only down, never back');
      expect(p.activity is BallisticScrollActivity, false, reason: 'no spring back');
      last = p.pixels;
    });
    expect(controller.position.pixels, moreOrLessEquals(20 * _row - _height, epsilon: .5));
    expect(tester.getBottomLeft(find.text('row 19')).dy, moreOrLessEquals(_height, epsilon: .5));
  });

  testWidgets('the wheel moves the content as usual, the held part does not pull it back', (tester) async {
    await show(tester);
    final pointer = TestPointer(1, PointerDeviceKind.mouse);
    Future<double> wheel() async {
      final before = controller.position.pixels;
      await tester.sendEventToBinding(pointer.hover(const Offset(200, 150)));
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
      await tester.pumpAndSettle();
      return controller.position.pixels - before;
    }

    controller.jumpTo(12 * _row);
    await tester.pump();
    final free = await wheel();
    controller.jumpTo(12 * _row);
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      visible[i] = false;
    }
    await show(tester);
    await fold(tester, () {});
    expect(top(tester, 12), moreOrLessEquals(0, epsilon: .5));
    expect(await wheel(), moreOrLessEquals(free, epsilon: .5));
  });

  testWidgets('parts come and go while the rest stays: nothing not laid out yet is measured', (tester) async {
    await show(tester);
    controller.jumpTo(4 * _row);
    await tester.pump();

    // like the account menu after a sign out: rows leave, the others move up
    for (final change in <void Function()>[
      () => ids.removeRange(0, 3),
      () => ids.insertAll(0, [0, 1, 2]),
      () => ids = ids.reversed.toList(),
      () => ids = [for (var i = 0; i < 30; i += 2) i],
    ]) {
      change();
      await show(tester);
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });
}
