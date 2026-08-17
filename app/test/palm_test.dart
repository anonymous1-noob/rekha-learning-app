import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekha/engine/geometry.dart';
import 'package:rekha/engine/trace_scorer.dart';
import 'package:rekha/models/content.dart';
import 'package:rekha/models/progress.dart';
import 'package:rekha/widgets/trace_canvas.dart';

/// Palm rejection (§5).
///
/// A three-to-five-year-old rests a hand on the glass. Before this, every
/// contact was fed into the same stroke: palm and fingertip positions
/// interleaved into one line, and lifting *either* contact ended the stroke
/// and counted a pen lift against the child. These tests are written from the
/// child's hand, not from the widget's API — two real contacts, in the order
/// a small hand actually makes them.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(rootBundle.clear);

  /// One long straight stroke, easy to reason about: down the middle of the
  /// design space from y=80 to y=520.
  Activity oneStroke() => Activity(
        id: 'test',
        prompt: 'Straight down.',
        body: TraceBody([Stroke.parse('M500 80 L500 520')]),
      );

  /// Mount the canvas at a known size and hand back everything a test needs
  /// to aim real touches at the guide.
  Future<(List<Offset>, Offset, ActivityOutcome? Function())> mount(
    WidgetTester tester, {
    TraceBand band = TraceBand.nursery,
  }) async {
    ActivityOutcome? score;
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: TraceCanvas(
          activity: oneStroke(),
          band: band,
          leftHanded: false,
          onFinished: (s) => score = s,
          replaySignal: ValueNotifier<int>(0),
        ),
      ),
    ));
    await tester.pump();

    final finder = find.byType(TraceCanvas);
    final box = tester.renderObject<RenderBox>(finder);
    final origin = box.localToGlobal(Offset.zero);
    final layout = TraceLayout.fit(box.size, leftHanded: false);
    final pts = layout.apply(oneStroke().strokes.single).points;
    return ([for (final p in pts) origin + p], origin, () => score);
  }

  testWidgets('a palm resting mid-stroke cannot steal or corrupt the trace',
      timeout: const Timeout(Duration(seconds: 60)), (tester) async {
    final (guide, origin, _) = await mount(tester);

    // The child starts tracing properly.
    final finger = await tester.startGesture(guide.first);
    await tester.pump();
    for (var i = 1; i < guide.length ~/ 2; i += 2) {
      await finger.moveTo(guide[i]);
      await tester.pump(const Duration(milliseconds: 8));
    }

    final canvas = tester.state<TraceCanvasState>(find.byType(TraceCanvas));
    final halfway = canvas.debugAttempt!.current.coverage;
    expect(halfway, greaterThan(0.2), reason: 'the finger was tracing');

    // Now the heel of the hand lands, far off the path, and slides about.
    final palm = await tester.startGesture(origin + const Offset(60, 40));
    await tester.pump();
    for (var i = 0; i < 6; i++) {
      await palm.moveTo(origin + Offset(60.0 + i * 25, 40.0 + i * 18));
      await tester.pump(const Duration(milliseconds: 8));
    }

    // The palm must not have dragged the trace off toward itself, nor
    // registered as progress.
    expect(canvas.debugAttempt!.current.coverage, halfway,
        reason: 'the palm moved the cursor');
    expect(canvas.debugAttempt!.current.reversals, 0,
        reason: 'the palm was scored as going backwards');

    // The palm lifts. That is not a pen lift.
    await palm.up();
    await tester.pump(const Duration(milliseconds: 16));
    expect(canvas.debugAttempt!.current.lifts, 0,
        reason: 'lifting the palm counted as lifting the pencil');

    // And the finger, which never left the glass, can simply carry on.
    for (var i = guide.length ~/ 2; i < guide.length; i += 2) {
      await finger.moveTo(guide[i]);
      await tester.pump(const Duration(milliseconds: 8));
    }
    await finger.moveTo(guide.last);
    await tester.pump(const Duration(milliseconds: 8));

    expect(canvas.debugAttempt!.finished, isTrue,
        reason: 'the stroke could not be completed after the palm interfered');
  });

  testWidgets('a palm landing first does not lock the child out',
      timeout: const Timeout(Duration(seconds: 60)), (tester) async {
    final (guide, origin, scoreOf) = await mount(tester);

    // The hand comes down heel-first, off the path — the common case, since
    // the wrist reaches the glass before the fingertip does.
    final palm = await tester.startGesture(origin + const Offset(80, 60));
    await tester.pump();
    await palm.moveTo(origin + const Offset(96, 74));
    await tester.pump(const Duration(milliseconds: 8));

    // Then the fingertip arrives on the guide and traces the whole stroke.
    final finger = await tester.startGesture(guide.first);
    await tester.pump();
    for (var i = 1; i < guide.length; i += 2) {
      await finger.moveTo(guide[i]);
      await tester.pump(const Duration(milliseconds: 8));
    }
    await finger.moveTo(guide.last);
    await tester.pump(const Duration(milliseconds: 8));
    await finger.up();
    await tester.pump(const Duration(milliseconds: 700));
    await palm.up();
    await tester.pump(const Duration(milliseconds: 16));

    final score = scoreOf();
    expect(score, isNotNull,
        reason: 'the palm landing first stopped the child drawing at all');
    expect(score!.trace!.coverage, greaterThan(0.9));
    expect(score.stars, 3);
  });

  testWidgets('a second finger cannot take over from one already tracing',
      timeout: const Timeout(Duration(seconds: 60)), (tester) async {
    final (guide, origin, _) = await mount(tester);

    final finger = await tester.startGesture(guide.first);
    await tester.pump();
    for (var i = 1; i < 20; i += 2) {
      await finger.moveTo(guide[i]);
      await tester.pump(const Duration(milliseconds: 8));
    }

    final canvas = tester.state<TraceCanvasState>(find.byType(TraceCanvas));
    final before = canvas.debugAttempt!.current.coverage;
    final cursor = canvas.debugAttempt!.current.cursor;

    // A second contact lands on the guide ahead of the cursor but still
    // inside the engine's look-ahead window, so the geometry alone would
    // happily accept it. It must be ignored anyway: otherwise a second
    // finger — or a knuckle brushing the path — skips the child forward
    // through the letter they are supposed to be drawing.
    final ahead = guide[cursor + 30];
    final other = await tester.startGesture(ahead);
    await tester.pump();
    await other.moveTo(guide[cursor + 35]);
    await tester.pump(const Duration(milliseconds: 8));
    await other.up();
    await tester.pump(const Duration(milliseconds: 16));

    expect(canvas.debugAttempt!.current.coverage, before,
        reason: 'a second finger advanced the trace');
    expect(canvas.debugAttempt!.finished, isFalse,
        reason: 'a second finger completed the stroke');

    await finger.up();
    await tester.pump(const Duration(milliseconds: 16));
  });
}
