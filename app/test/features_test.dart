import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekha/audio/music.dart';
import 'package:rekha/audio/voice.dart';
import 'package:rekha/engine/geometry.dart';
import 'package:rekha/engine/trace_scorer.dart';
import 'package:rekha/main.dart' show kContentPacks;
import 'package:rekha/models/content.dart';
import 'package:rekha/models/progress.dart';
import 'package:rekha/screens/lesson_screen.dart';
import 'package:rekha/widgets/colour_view.dart';
import 'package:rekha/widgets/trace_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The behaviour added on top of Phase 1: the start gate, the rub-out button,
/// colouring, stars as a currency, and the promotion rule.
///
/// Each of these changes something a child can feel, so each is tested from
/// the child's side — a touch that lands in the wrong place, a button pressed
/// after a bad stroke, an exam they cannot yet afford.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    rootBundle.clear();
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({});
  });

  /// One long straight stroke down the middle: y=80 to y=520 at x=500.
  Stroke straight() => Stroke.parse('M500 80 L500 520');

  ActivityAttempt attemptOn(
    List<Stroke> strokes, [
    TraceBand band = TraceBand.nursery,
  ]) =>
      ActivityAttempt(strokes, band, kLogicalPxPerMm);

  // ── the start gate ──────────────────────────────────────────────────────
  //
  // The orange dot marks where a stroke begins, and until now it was purely
  // advisory: a child could put a finger down halfway along the letter and
  // the trace would begin from there. That makes the marker decoration, and
  // it lets a child "write" the bottom half of a letter and be scored on it.

  group('the start gate', () {
    test('a touch away from the start begins nothing', () {
      final a = attemptOn([straight()]);
      final s = a.current;

      // Halfway down the stroke — right on the guide, wrong end of it.
      s.addPoint(const Offset(500, 300));

      expect(s.started, isFalse);
      expect(s.cursor, 0);
      expect(s.raw, isEmpty, reason: 'nothing was drawn, so nothing is logged');
      expect(s.coverage, 0);
    });

    test('a touch at the start begins the stroke', () {
      final a = attemptOn([straight()]);
      final s = a.current;

      s.addPoint(s.stroke.start);

      expect(s.started, isTrue);
      expect(s.raw, hasLength(1));
    });

    test('the gate is generous — a near miss still counts', () {
      final a = attemptOn([straight()]);
      final s = a.current;
      // Just inside the allowance: a child aiming at the dot and landing a
      // tolerance band away has still aimed at the dot.
      final near = s.stroke.start +
          Offset(s.tolerancePx * StrokeAttempt.startGate * 0.9, 0);

      s.addPoint(near);

      expect(s.started, isTrue);
    });

    test('a finger that lands wrong and slides to the dot starts there', () {
      final a = attemptOn([straight()]);
      final s = a.current;

      // Wandering across the canvas, nowhere near the stroke.
      for (final p in [
        const Offset(120, 400),
        const Offset(200, 300),
        const Offset(300, 200),
      ]) {
        s.addPoint(p);
      }
      expect(s.started, isFalse, reason: 'none of that was the stroke');

      // Arriving at the start, and then tracing properly.
      for (final p in s.stroke.points) {
        s.addPoint(p);
      }

      expect(s.started, isTrue);
      expect(s.complete, isTrue);
      // The wandering before the start is not deviation the child is charged
      // for — it was never part of the stroke.
      expect(s.meanDeviationMm, lessThan(0.5));
    });

    test('a perfect trace is unaffected by the gate', () {
      final a = attemptOn([straight()]);
      for (final p in a.current.stroke.points) {
        a.current.addPoint(p);
      }
      a.advance();
      final score = a.score();

      expect(score.stars(TraceBand.nursery), 3);
      expect(score.reversals, 0);
    });
  });

  // ── rub out ─────────────────────────────────────────────────────────────

  group('rub out', () {
    test('there is nothing to rub out before the child draws', () {
      final a = attemptOn([straight()]);
      expect(a.canUndo, isFalse);
      expect(a.undo(), isFalse);
    });

    test('undo throws away the stroke in progress', () {
      final a = attemptOn([straight()]);
      final s = a.current;
      for (final p in s.stroke.points.take(60)) {
        s.addPoint(p);
      }
      expect(a.canUndo, isTrue);
      expect(s.cursor, greaterThan(0));

      expect(a.undo(), isTrue);

      expect(s.cursor, 0);
      expect(s.raw, isEmpty);
      expect(s.started, isFalse, reason: 'they must start at the dot again');
      expect(a.canUndo, isFalse);
    });

    test('undo does not charge the child for the discarded attempt', () {
      final a = attemptOn([straight()]);
      final s = a.current;
      s.addPoint(s.stroke.start);
      s.lift();
      s.addPoint(s.stroke.start);
      s.lift();
      expect(s.lifts, 2);

      a.undo();

      // A child who asks to start over has not made two mistakes worth
      // recording — undo is not a failure state.
      expect(s.lifts, 0);
      expect(s.reversals, 0);
    });

    test('undo steps back a stroke when the current one is untouched', () {
      final a = attemptOn([straight(), Stroke.parse('M300 80 L700 80')]);

      // Finish the first stroke.
      for (final p in a.current.stroke.points) {
        a.current.addPoint(p);
      }
      a.advance();
      expect(a.active, 1);
      expect(a.current.hasProgress, isFalse);

      expect(a.undo(), isTrue);

      expect(a.active, 0, reason: 'the finished stroke is the one to redo');
      expect(a.attempts.first.cursor, 0);
    });

    test('undo only rubs out the newest stroke, not the whole letter', () {
      final a = attemptOn([straight(), Stroke.parse('M300 80 L700 80')]);
      for (final p in a.current.stroke.points) {
        a.current.addPoint(p);
      }
      a.advance();
      // A bad start on the second stroke.
      a.current.addPoint(a.current.stroke.start);

      a.undo();

      expect(a.active, 1, reason: 'still on the second stroke');
      expect(a.attempts.first.complete, isTrue, reason: 'the first survives');
    });
  });

  group('the rub out button', () {
    testWidgets('clears the ink the child put down', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final undo = ValueNotifier<int>(0);
      var canUndo = false;
      final key = GlobalKey<TraceCanvasState>();

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: TraceCanvas(
            key: key,
            activity: Activity(
              id: 't',
              prompt: 'Straight down.',
              body: TraceBody([straight()]),
            ),
            band: TraceBand.nursery,
            leftHanded: false,
            onFinished: (_) {},
            undoSignal: undo,
            onCanUndoChanged: (v) => canUndo = v,
          ),
        ),
      ));
      await tester.pump();

      final box = tester.renderObject<RenderBox>(find.byType(TraceCanvas));
      final origin = box.localToGlobal(Offset.zero);
      final layout = TraceLayout.fit(box.size, leftHanded: false);
      final pts = [for (final p in layout.apply(straight()).points) origin + p];

      final gesture = await tester.startGesture(pts.first);
      for (final p in pts.take(50)) {
        await gesture.moveTo(p);
      }
      await tester.pump();

      expect(canUndo, isTrue, reason: 'the button should have lit up');
      expect(key.currentState!.debugAttempt!.current.cursor, greaterThan(0));

      await gesture.up();
      undo.value++;
      await tester.pump();

      expect(key.currentState!.debugAttempt!.current.cursor, 0);
      expect(canUndo, isFalse, reason: 'and gone out again');
    });
  });

  // ── colouring ───────────────────────────────────────────────────────────

  group('colouring', () {
    /// Two big squares side by side, easy to aim at.
    ColourBody body() => ColourBody(
          regions: [
            Stroke.parse('M100 100 L400 100 L400 500 L100 500 Z'),
            Stroke.parse('M600 100 L900 100 L900 500 L600 500 Z'),
          ],
          palette: const [0xFFF2542D, 0xFF41A7DC],
        );

    Future<ColourViewState> mount(
      WidgetTester tester,
      void Function(ActivityOutcome) onFinished,
    ) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final key = GlobalKey<ColourViewState>();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ColourView(
            key: key,
            body: body(),
            onFinished: onFinished,
            settle: const Duration(milliseconds: 100),
          ),
        ),
      ));
      await tester.pump();
      return key.currentState!;
    }

    /// Where a design-space point lands on screen.
    Offset at(WidgetTester tester, Offset design) {
      final box = tester.renderObject<RenderBox>(find.byType(CustomPaint).first);
      final origin = tester
          .renderObject<RenderBox>(find.byType(ColourView))
          .localToGlobal(Offset.zero);
      final layout = TraceLayout.fit(box.size, leftHanded: false);
      return origin + Offset(design.dx, design.dy) * layout.scale +
          layout.origin;
    }

    testWidgets('a picture is not finished until every shape is coloured',
        (tester) async {
      ActivityOutcome? out;
      final state = await mount(tester, (o) => out = o);

      await tester.tapAt(at(tester, const Offset(250, 300)));
      await tester.pump(const Duration(milliseconds: 400));

      expect(state.debugFills.where((f) => f != null), hasLength(1));
      expect(out, isNull, reason: 'one square is not a picture');

      await tester.tapAt(at(tester, const Offset(750, 300)));
      await tester.pump(const Duration(milliseconds: 400));

      expect(out, isNotNull);
    });

    testWidgets('finishing a picture earns three stars and no judgement',
        (tester) async {
      ActivityOutcome? out;
      await mount(tester, (o) => out = o);

      await tester.tapAt(at(tester, const Offset(250, 300)));
      await tester.tapAt(at(tester, const Offset(750, 300)));
      await tester.pump(const Duration(milliseconds: 400));

      // Every colour is the right colour. Judging a child's choice would be
      // inventing the failure state this activity exists to not have.
      expect(out!.stars, 3);
      expect(out!.correct, isTrue);
      expect(out!.trace, isNull, reason: 'there is no geometry to report');
    });

    testWidgets('a child can change their mind about a colour', (tester) async {
      final state = await mount(tester, (_) {});

      await tester.tapAt(at(tester, const Offset(250, 300)));
      await tester.pump();
      final first = state.debugFills[0];

      // Pick the second crayon, then tap the same square again.
      await tester.tap(find.byType(GestureDetector).last);
      await tester.pump();
      await tester.tapAt(at(tester, const Offset(250, 300)));
      await tester.pump();

      expect(state.debugFills[0], isNot(first));
    });

    testWidgets('tapping the paper between shapes does nothing',
        (tester) async {
      ActivityOutcome? out;
      final state = await mount(tester, (o) => out = o);

      // The gap between the two squares.
      await tester.tapAt(at(tester, const Offset(500, 300)));
      await tester.pump(const Duration(milliseconds: 400));

      expect(state.debugFills.every((f) => f == null), isTrue);
      expect(out, isNull);
    });

    test('a malformed swatch degrades rather than throwing out the pack', () {
      final b = ColourBody.fromJson(const {
        'regions': ['M0 0 L10 0 L10 10 Z'],
        'palette': ['#not-a-colour'],
      });
      expect(b.palette.single, 0xFF9E9E9E);
    });
  });

  // ── stars as a currency ─────────────────────────────────────────────────

  group('stars pay for exams', () {
    test('an exam takes stars from the balance but not from the tally',
        () async {
      final state = await AppState.load();
      await state.awardLesson('n01', 3);
      await state.awardLesson('n02', 3);
      expect(state.totalStars, 6);

      expect(await state.spendStars(4), isTrue);

      expect(state.totalStars, 2);
      // What they earned is what they achieved, and achievements are not
      // confiscated.
      expect(state.earnedStars, 6);
      expect(state.spentStars, 4);
    });

    test('an exam that cannot be afforded takes nothing at all', () async {
      final state = await AppState.load();
      await state.awardLesson('n01', 3);

      expect(await state.spendStars(10), isFalse);

      expect(state.totalStars, 3, reason: 'no partial payment');
      expect(state.spentStars, 0);
    });

    test('the balance survives a restart', () async {
      final state = await AppState.load();
      await state.awardLesson('n01', 3);
      await state.spendStars(2);

      final reloaded = await AppState.load();
      expect(reloaded.totalStars, 1);
      expect(reloaded.earnedStars, 3);
    });

    test('every exam in the shipped curriculum is reachable', () async {
      // An exam priced above what the child could have earned by the time
      // they reach it is a locked door with no key, which is worse than
      // having no exam at all.
      //
      // A chapter test is paid for out of its own chapter. A level test is
      // paid for out of its whole band — it sits at the end of two chapters,
      // and its own pack contains no teaching lessons at all, so measuring it
      // against its own pack would demand it cost nothing.
      final curriculum = await Curriculum.load(kContentPacks);

      for (final pack in curriculum.packs) {
        // Colouring has no test at all — every picture is worth full marks by
        // design, so there is nothing there to mark.
        final exam = pack.lessons.where((l) => l.isExam).firstOrNull;
        if (exam == null) continue;
        final isLevelTest = pack.id.startsWith('level.');

        final sources = isLevelTest
            ? curriculum.packs.where(
                (p) => p.band == pack.band && !p.id.startsWith('level.'))
            : [pack];
        final earnable = sources
            .expand((p) => p.lessons)
            .where((l) => !l.isExam)
            .length *
            3;

        expect(exam.cost, lessThanOrEqualTo(earnable),
            reason: '${pack.title}: costs more than its content can earn');
      }
    });
  });

  // ── promotion and fallback ──────────────────────────────────────────────
  //
  // "A second class student can attempt third class levels as well, but if he
  // fails three attempts in a row, fall back."

  group('reaching a class above', () {
    Future<AppState> fresh() => AppState.load();

    test('a child starts able to reach the chapter above', () async {
      final state = await fresh();
      expect(state.level, 0);
      expect(state.canTryAhead, isTrue);
    });

    test('passing above their level moves them up', () async {
      final state = await fresh();
      await state.noteLevelResult(chapterIndex: 1, stars: 3);

      expect(state.level, 1);
      expect(state.aheadStrikes, 0);
    });

    test('three failures in a row up there close the door', () async {
      final state = await fresh();

      await state.noteLevelResult(chapterIndex: 1, stars: 1);
      expect(state.canTryAhead, isTrue, reason: 'one bad go is not a verdict');
      await state.noteLevelResult(chapterIndex: 1, stars: 1);
      expect(state.canTryAhead, isTrue);
      await state.noteLevelResult(chapterIndex: 1, stars: 1);

      expect(state.canTryAhead, isFalse);
      expect(state.level, 0, reason: 'they were never promoted');
    });

    test('a pass in between wipes the slate', () async {
      final state = await fresh();
      await state.noteLevelResult(chapterIndex: 1, stars: 1);
      await state.noteLevelResult(chapterIndex: 1, stars: 1);
      // Scraping a pass up there is still a pass.
      await state.noteLevelResult(chapterIndex: 1, stars: 2);

      expect(state.aheadStrikes, 0);
      expect(state.level, 1);
    });

    test('working at their own level opens the door again', () async {
      final state = await fresh();
      for (var i = 0; i < 3; i++) {
        await state.noteLevelResult(chapterIndex: 1, stars: 1);
      }
      expect(state.canTryAhead, isFalse);

      // Back on home ground, and doing well.
      await state.noteLevelResult(chapterIndex: 0, stars: 3);

      expect(state.canTryAhead, isTrue);
    });

    test('struggling at their own level does not close the door', () async {
      final state = await fresh();
      for (var i = 0; i < 5; i++) {
        await state.noteLevelResult(chapterIndex: 0, stars: 1);
      }
      // The fallback rule is about content above them, not about a bad day.
      expect(state.canTryAhead, isTrue);
    });

    test('the door above is a real, openable node on the map', () async {
      final state = await AppState.load();
      final curriculum = await Curriculum.load(kContentPacks);
      final ids = curriculum.ids;
      final door = curriculum.promotionDoor(0);

      // Nothing completed, so ordinary sequential unlocking says no.
      expect(state.isUnlocked(ids, door), isFalse);
      expect(
        state.isUnlockedWithPromotion(ids, door, doorIndex: door),
        isTrue,
      );

      // Three strikes, and it shuts.
      for (var i = 0; i < 3; i++) {
        await state.noteLevelResult(chapterIndex: 1, stars: 1);
      }
      expect(
        state.isUnlockedWithPromotion(ids, door, doorIndex: door),
        isFalse,
      );
    });

    test('the door never opens onto an exam the child must pay for', () async {
      final curriculum = await Curriculum.load(kContentPacks);
      for (var level = 0; level < curriculum.packs.length; level++) {
        final door = curriculum.promotionDoor(level);
        if (door < 0) continue;
        expect(curriculum.lessons[door].isExam, isFalse,
            reason: 'level $level door lands on a paid exam');
        expect(curriculum.chapterOf(door), greaterThan(level));
      }
    });

    test('the promotion rule does not fall off the end of the journey',
        () async {
      final state = await AppState.load();
      final curriculum = await Curriculum.load(kContentPacks);
      // There is no chapter above the last one; asking for it must not throw
      // or accidentally unlock lesson index -1.
      expect(curriculum.promotionDoor(curriculum.packs.length - 1), -1);
      expect(
        state.isUnlockedWithPromotion(curriculum.ids, 0, doorIndex: -1),
        isTrue,
        reason: 'lesson one is always open',
      );
      // A door of -1 must not unlock anything else.
      expect(
        state.isUnlockedWithPromotion(curriculum.ids, 5, doorIndex: -1),
        isFalse,
      );
    });

    test('resetting progress puts the child back at the beginning', () async {
      final state = await AppState.load();
      await state.awardLesson('n01', 3);
      await state.spendStars(2);
      await state.noteLevelResult(chapterIndex: 1, stars: 3);

      await state.resetProgress();

      expect(state.level, 0);
      expect(state.aheadStrikes, 0);
      expect(state.spentStars, 0);
      expect(state.totalStars, 0);
    });
  });

  // ── music ───────────────────────────────────────────────────────────────

  group('music', () {
    testWidgets('finishing a lesson plays the fanfare', (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final state = await AppState.load();
      final music = SilentMusic();
      final lesson = Lesson(
        id: 'colour-test',
        title: 'Colour the square',
        skill: 'colour.test',
        icon: '🎨',
        band: 'nursery',
        activities: [
          Activity(
            id: 'colour-test-a',
            prompt: 'Colour it in.',
            body: ColourBody(
              regions: [Stroke.parse('M100 100 L900 100 L900 500 L100 500 Z')],
              palette: const [0xFFF2542D],
            ),
          ),
        ],
      );

      await tester.pumpWidget(VoiceScope(
        voice: SilentVoice(),
        child: MusicScope(
          music: music,
          child: AppScope(
            state: state,
            child: MaterialApp(home: LessonScreen(lesson: lesson)),
          ),
        ),
      ));
      await tester.pump();

      await tester.tapAt(tester.getCenter(find.byType(ColourView)));
      // Past the settle, so the picture completes.
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 600));

      expect(music.events, contains('fanfare'));
    });

    test('turning music off stops the theme, and on starts it', () async {
      final music = SilentMusic();
      await music.setEnabled(false);
      expect(music.enabled, isFalse);
      await music.setEnabled(true);
      expect(music.enabled, isTrue);
    });

    test('the music preference survives a restart', () async {
      final state = await AppState.load();
      expect(state.musicOn, isTrue, reason: 'on by default');
      await state.setMusicOn(false);

      final reloaded = await AppState.load();
      expect(reloaded.musicOn, isFalse);
    });
  });
}
