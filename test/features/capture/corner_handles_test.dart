// Task 16 (brief Step 1, rulings 11 and 12): the corner editor. Dragging a
// handle changes only that corner and keeps it inside the image; a move that
// would break the quad is not applied.
import 'dart:typed_data';

import 'package:dockeeper/ai/processing_queue.dart' show isConvexQuadInOrder;
import 'package:dockeeper/features/capture/corner_handles.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';

/// The editor on its own, in a state holder, 320 dp wide.
class _Host extends StatefulWidget {
  const _Host(this.initial, this.log);
  final List<double> initial;
  final List<List<double>> log;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late List<double> corners = widget.initial;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SizedBox(
        width: 320,
        child: CornerEditor(
          image: MemoryImage(Uint8List(0)),
          imageSize: const Size(300, 400),
          corners: corners,
          onChanged: (c) {
            widget.log.add(c);
            setState(() => corners = c);
          },
        ),
      ),
    ),
  );
}

// Photo area 320 x 390; the photo is inset by 15 on each side, so it is fitted
// into 290 x 360: scale 0.9 (360 / 400), 270 x 360.
const _scale = 0.9;

const _start = <double>[60, 40, 240, 50, 230, 350, 50, 340];

Finder handle(int i) => find.byKey(ValueKey('corner-handle-$i'));

void main() {
  late List<List<double>> log;

  Future<void> pump(WidgetTester tester, {String lang = 'en', double textScale = 1}) async {
    log = [];
    await pumpScreen(tester, _Host(_start, log), lang: lang, textScale: textScale);
  }

  testWidgets('dragging a handle changes only that corner', (tester) async {
    await pump(tester);
    await tester.drag(handle(1), const Offset(-18, 27));
    await tester.pump();
    expect(log, isNotEmpty);
    final c = log.last;
    // 18 px / 0.9 = 20, 27 / 0.9 = 30 image pixels.
    expect(c[2], closeTo(240 - 20, 0.5));
    expect(c[3], closeTo(50 + 30, 0.5));
    for (final i in [0, 1, 4, 5, 6, 7]) {
      expect(c[i], _start[i], reason: 'corner value $i must not move');
    }
  });

  testWidgets('a handle is kept inside the image', (tester) async {
    await pump(tester);
    await tester.drag(handle(0), const Offset(-2000, -2000));
    await tester.pump();
    expect(log.last.sublist(0, 2), [0, 0]);
    await tester.drag(handle(2), const Offset(2000, 2000));
    await tester.pump();
    expect(log.last.sublist(4, 6), [300, 400]);
    expect(isConvexQuadInOrder(log.last), isTrue);
  });

  testWidgets('a move that breaks the quad is not applied', (tester) async {
    await pump(tester);
    // Top-left dragged far to the right and down: past the top-right corner,
    // which would make the quad cross itself.
    await tester.drag(handle(0), const Offset(400, 20));
    await tester.pump();
    for (final c in log) {
      expect(isConvexQuadInOrder(c), isTrue, reason: 'every applied quad is valid');
    }
    // The handle stayed at its last valid place, not at the finger.
    final last = log.isEmpty ? _start : log.last;
    expect(last[0], lessThan(240));
    // Dragging bottom-right up above top-right is refused too.
    final before = log.length;
    await tester.drag(handle(2), const Offset(0, -380));
    await tester.pump();
    for (final c in log.skip(before)) {
      expect(isConvexQuadInOrder(c), isTrue);
    }
  });

  testWidgets('a refused move changes nothing: no change is reported, the handle stays put', (tester) async {
    await pump(tester);
    final before = tester.getCenter(handle(0));
    // One big jump of the top-left circle past the top-right corner.
    final g = await tester.startGesture(before);
    await g.moveTo(before + const Offset(400, 0));
    await tester.pump();
    expect(log, isEmpty, reason: 'the change log did not grow');
    expect(tester.getCenter(handle(0)), before);
    // Back to a valid place: applied again, the last valid position wins.
    await g.moveTo(before + const Offset(18, 9));
    await tester.pump();
    await g.up();
    expect(log, hasLength(1));
    expect(log.single[0], closeTo(60 + 18 / _scale, 1e-9));
    expect(log.single[1], closeTo(40 + 9 / _scale, 1e-9));
    expect(log.single.sublist(2), _start.sublist(2));
  });
  testWidgets('every handle has a label and a 48 dp touch area', (tester) async {
    await pump(tester);
    final handle0 = tester.ensureSemantics();
    expect(find.bySemanticsLabel('Move top-left corner'), findsOneWidget);
    expect(find.bySemanticsLabel('Move top-right corner'), findsOneWidget);
    expect(find.bySemanticsLabel('Move bottom-right corner'), findsOneWidget);
    expect(find.bySemanticsLabel('Move bottom-left corner'), findsOneWidget);
    for (var i = 0; i < 4; i++) {
      final size = tester.getSize(handle(i));
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
    handle0.dispose();
  });

  testWidgets('the handles sit on the corners of the letterboxed photo', (tester) async {
    await pump(tester);
    // The photo is 270 x 360, centred in the 320 x 390 area.
    final area = tester.getRect(find.byKey(const ValueKey('corner-area')));
    expect(area.size, const Size(320, 390));
    final photoLeft = area.left + (320 - 270) / 2;
    final photoTop = area.top + (390 - 360) / 2;
    final tl = tester.getCenter(handle(0));
    expect(tl.dx, closeTo(photoLeft + 60 * _scale, 1));
    expect(tl.dy, closeTo(photoTop + 40 * _scale, 1));
    final br = tester.getCenter(handle(2));
    expect(br.dx, closeTo(photoLeft + 230 * _scale, 1));
    expect(br.dy, closeTo(photoTop + 350 * _scale, 1));
  });

  testWidgets('the Tagalog labels are used in Tagalog', (tester) async {
    await pump(tester, lang: 'tl');
    final s = tester.ensureSemantics();
    expect(find.bySemanticsLabel('Ilipat ang kaliwang itaas na sulok'), findsOneWidget);
    s.dispose();
  });
}
