import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekha/audio/voice.dart';
import 'package:rekha/engine/geometry.dart';
import 'package:rekha/audio/music.dart';
import 'package:rekha/main.dart';
import 'package:rekha/models/content.dart';
import 'package:rekha/models/progress.dart';
import 'package:rekha/widgets/trace_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// End-to-end through the real widget tree: pick an avatar, open lesson one,
/// physically trace every stroke, and come out the other side with stars.
///
/// Note every wait is an explicit `pump(duration)` — `pumpAndSettle` would
/// hang forever, because the guide pulse and the map node pulse are
/// intentionally infinite animations.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Both SharedPreferences and rootBundle memoise their Futures in static
  // fields. Each testWidgets body runs in its own fake-async zone, so a
  // Future created in an earlier test's zone never completes in a later
  // one — awaiting it deadlocks. Reset both between tests.
  setUp(() {
    SharedPreferences.resetStatic();
    rootBundle.clear();
  });

  Future<(AppState, Curriculum)> boot() async {
    SharedPreferences.setMockInitialValues({});
    final state = await AppState.load();
    final curriculum = await Curriculum.load(kContentPacks);
    return (state, curriculum);
  }

  /// Drag along every stroke of whatever activity is on screen.
  Future<void> traceActivity(WidgetTester tester) async {
    final finder = find.byType(TraceCanvas);
    final box = tester.renderObject<RenderBox>(finder);
    final origin = box.localToGlobal(Offset.zero);
    final canvas = tester.widget<TraceCanvas>(finder);
    final layout = TraceLayout.fit(box.size, leftHanded: canvas.leftHanded);

    for (final stroke in canvas.activity.strokes) {
      final pts = layout.apply(stroke).points;
      final gesture = await tester.startGesture(origin + pts.first);
      await tester.pump();
      for (var i = 1; i < pts.length; i += 2) {
        await gesture.moveTo(origin + pts[i]);
        await tester.pump(const Duration(milliseconds: 8));
      }
      await gesture.moveTo(origin + pts.last);
      await tester.pump(const Duration(milliseconds: 8));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 40));
    }
    // The engine holds the finished frame briefly before reporting.
    await tester.pump(const Duration(milliseconds: 700));
  }

  testWidgets('a child can go from cold start to earned stars', timeout: const Timeout(Duration(seconds: 60)), (tester) async {
    final (state, curriculum) = await boot();
    final voice = SilentVoice();
    await tester.pumpWidget(
        RekhaApp(
            state: state,
            curriculum: curriculum,
            voice: voice,
            music: SilentMusic()));
    await tester.pump();

    // 1. Identity is one tap on an animal. No keyboard anywhere.
    expect(find.text('Pick your friend!'), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('🐯'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // 2. The map. Lesson one is open; later lessons are locked.
    expect(find.text('Down the Slide'), findsOneWidget);
    expect(find.byIcon(Icons.lock_rounded), findsWidgets);

    await tester.tap(find.text('🛝'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // 3. The lesson: three activities, traced end to end.
    expect(find.text('Slide all the way down!'), findsOneWidget);
    final lesson = curriculum.lessons.first;

    // The prompt is spoken on arrival — a three-year-old cannot read it, so
    // an unspoken prompt is no instruction at all (§2).
    expect(voice.spoken, [VoiceClip.prompt(lesson.activities.first.id)]);

    // And tapping it says it again, for the child who looked away.
    await tester.tap(find.byIcon(Icons.volume_up_rounded));
    await tester.pump();
    expect(voice.spoken.length, 2);
    expect(voice.spoken.last, VoiceClip.prompt(lesson.activities.first.id));

    for (var i = 0; i < lesson.activities.length; i++) {
      expect(find.byType(TraceCanvas), findsOneWidget);
      await traceActivity(tester);
      await tester.pump(const Duration(milliseconds: 120));
    }

    // Every activity announced itself as the child reached it.
    expect(
      [for (final a in lesson.activities) VoiceClip.prompt(a.id)],
      everyElement(isIn(voice.spoken)),
    );

    // 4. Stars, and they persist.
    expect(find.text('You did it!'), findsOneWidget);
    expect(state.starsFor(lesson.id), greaterThan(0));
    expect(state.totalStars, greaterThan(0));

    // 5. Every activity was logged as an attempt against the lesson's skill.
    expect(state.log.length, lesson.activities.length);
    expect(state.log.every((e) => e.skill == lesson.skill), isTrue);

    // 6. Mastery moved off its prior — this is what drives adaptation.
    expect(state.masteryFor(lesson.skill), greaterThan(0.15));

    // 7. Back to the map, and lesson two has unlocked.
    await tester.tap(find.text('Back to the map'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(state.isUnlocked(curriculum.ids, 1), isTrue);

    // Let the bounded demo animation run out so teardown is clean.
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('the map names both chapters and opens on the next lesson',
      timeout: const Timeout(Duration(seconds: 60)), (tester) async {
    final (state, curriculum) = await boot();
    await state.setAvatar('🐯');
    // Stand at the chapter boundary: every line lesson done, no letters yet.
    for (final l in curriculum.lessons.take(20)) {
      await state.awardLesson(l.id, 3);
    }

    final voice = SilentVoice();
    await tester.pumpWidget(
        RekhaApp(
            state: state,
            curriculum: curriculum,
            voice: voice,
            music: SilentMusic()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // Every chapter is named on the one continuous path — no chapter menu,
    // because a menu is a reading task.
    for (final title in const [
      'Lines and Shapes',
      'Big Letters A–Z',
      'Numbers 0–9',
      'Counting to 100',
    ]) {
      expect(find.text(title), findsOneWidget, reason: title);
    }
    expect(find.text('A for Apple'), findsOneWidget);
    expect(find.text('Z for Zebra'), findsOneWidget);
    expect(find.text('Seven'), findsOneWidget);
    expect(find.text('One Hundred'), findsOneWidget);

    // Every chapter label must sit inside the scrollable canvas. Measured
    // against the canvas, not the viewport — a chapter far to the right is
    // legitimately off-screen, but none may start left of the content's own
    // edge. The first one used to, and rendered as "es and Shapes".
    final canvas = tester.renderObject<RenderBox>(
      find
          .descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.byType(Stack),
          )
          .first,
    );
    for (final title in const [
      'Lines and Shapes',
      'Big Letters A–Z',
      'Numbers 0–9',
      'Counting to 100',
    ]) {
      final box = tester.renderObject<RenderBox>(find.text(title));
      final dx = box.localToGlobal(Offset.zero, ancestor: canvas).dx;
      expect(dx, greaterThanOrEqualTo(0.0),
          reason: '$title is clipped off the left edge');
    }

    // Sixty-six nodes is far too long to hand a child at lesson 21 and expect
    // them to find it, so the map scrolls itself to where they actually are.
    final scrollable = tester.widget<Scrollable>(
      find.byType(Scrollable).last,
    );
    expect(scrollable.controller!.offset, greaterThan(1000),
        reason: 'the map should have jumped to the letters');

    await tester.pump(const Duration(seconds: 3));
  });

  testWidgets('an abandoned trace is never scored as a failure', timeout: const Timeout(Duration(seconds: 60)), (tester) async {
    final (state, curriculum) = await boot();
    final voice = SilentVoice();
    await tester.pumpWidget(
        RekhaApp(
            state: state,
            curriculum: curriculum,
            voice: voice,
            music: SilentMusic()));
    await tester.pump();
    await tester.tap(find.text('🐘'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('🛝'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Trace a third of the way, then lift and walk away.
    final finder = find.byType(TraceCanvas);
    final box = tester.renderObject<RenderBox>(finder);
    final origin = box.localToGlobal(Offset.zero);
    final canvas = tester.widget<TraceCanvas>(finder);
    final layout = TraceLayout.fit(box.size, leftHanded: false);
    final pts = layout.apply(canvas.activity.strokes.first).points;

    final gesture = await tester.startGesture(origin + pts.first);
    await tester.pump();
    for (var i = 1; i < pts.length ~/ 3; i += 2) {
      await gesture.moveTo(origin + pts[i]);
      await tester.pump(const Duration(milliseconds: 8));
    }
    await gesture.up();
    await tester.pump(const Duration(milliseconds: 200));

    // No reward, no error, no red — the lesson simply waits.
    expect(find.text('You did it!'), findsNothing);
    expect(find.byType(TraceCanvas), findsOneWidget);
    expect(state.log, isEmpty);
    expect(state.totalStars, 0);
    expect(curriculum.lessons.first.id, 'n01');

    // Leave the lesson so the canvas and its controllers are disposed
    // before teardown inspects for live timers.
    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(TraceCanvas), findsNothing);
  });
}
