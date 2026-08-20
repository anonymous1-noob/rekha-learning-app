import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:rekha/audio/voice.dart';
import 'package:rekha/engine/geometry.dart';
import 'package:rekha/audio/music.dart';
import 'package:rekha/main.dart';
import 'package:rekha/models/content.dart';
import 'package:rekha/models/progress.dart';
import 'package:rekha/widgets/trace_canvas.dart';

/// The same journey as `test/flow_test.dart`, but on a real device.
///
/// The unit-level flow test runs in a fake-async zone at a synthetic screen
/// size. This one runs on the actual hardware: real `SharedPreferences` on
/// real disk, the real asset bundle, the real display size and pixel ratio,
/// real frame timings, and a real rasteriser. Those differences are exactly
/// where the bugs the widget tests cannot see live — layout overflow at the
/// device's true aspect ratio, tolerance in millimetres against the device's
/// true DPI, and animations that only misbehave when frames take real time.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  /// Get from a cold launch to the map.
  ///
  /// On a device, storage is real and survives between tests and between
  /// runs, so the app may open on the avatar screen or straight on the map
  /// depending on whether a friend was ever chosen. A device test that only
  /// passes on a fresh install is not much of a device test — so this copes
  /// with both, and asserts the avatar screen's properties only when it is
  /// genuinely the screen in front of us.
  Future<void> reachMap(WidgetTester tester, String emoji) async {
    if (find.text('Pick your friend!').evaluate().isNotEmpty) {
      // Identity is one tap on an animal. No keyboard anywhere.
      expect(find.byType(TextField), findsNothing);
      await tester.tap(find.text(emoji));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('Down the Slide'), findsOneWidget);
  }

  /// Drag along every stroke of whatever activity is on screen, using the
  /// same layout maths the canvas paints with.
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
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(milliseconds: 800));
  }

  testWidgets(
    'on device: cold start to earned stars',
    timeout: const Timeout(Duration(minutes: 3)),
    (tester) async {
      // Real prefs on real disk. Start from a clean slate so the run is
      // repeatable, then let every write below go through the platform
      // channel exactly as it does in production.
      final state = await AppState.load();
      await state.resetProgress();
      final curriculum = await Curriculum.load(kContentPacks);

      expect(curriculum.packs.length, 6, reason: 'every chapter loaded');
      expect(curriculum.lessons.length, 81,
          reason: '20 lines, 26 letters, 10 digits, 10 counting, '
              '5 words, 10 sums');

      final voice = SilentVoice();
    await tester.pumpWidget(
        RekhaApp(
            state: state,
            curriculum: curriculum,
            voice: voice,
            music: SilentMusic()));
      await tester.pump(const Duration(milliseconds: 300));

      // The app is landscape-locked (Info.plist + AndroidManifest), so this
      // asserts the orientation fix actually took on the device.
      final size = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(size.width, greaterThan(size.height),
          reason: 'landscape lock is in effect');

      // 1 & 2. Identity, then the map. Lesson one is open; the rest locked.
      await reachMap(tester, '🐯');
      expect(find.byIcon(Icons.lock_rounded), findsWidgets);
      await tester.tap(find.text('🛝'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      // 3. The lesson: three activities, traced end to end.
      final lesson = curriculum.lessons.first;
      expect(find.text('Slide all the way down!'), findsOneWidget);
      for (var i = 0; i < lesson.activities.length; i++) {
        expect(find.byType(TraceCanvas), findsOneWidget,
            reason: 'activity ${i + 1} is on screen');
        await traceActivity(tester);
        await tester.pump(const Duration(milliseconds: 200));
      }

      // 4. Stars.
      expect(find.text('You did it!'), findsOneWidget);
      expect(state.starsFor(lesson.id), greaterThan(0));

      // 5. Every activity logged an attempt against the lesson's skill, and
      //    mastery moved off its prior — this is what drives adaptation.
      expect(state.log.length, lesson.activities.length);
      expect(state.log.every((e) => e.skill == lesson.skill), isTrue);
      expect(state.masteryFor(lesson.skill), greaterThan(0.15));

      // 6. Back to the map; lesson two has unlocked.
      await tester.tap(find.text('Back to the map'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(state.isUnlocked(curriculum.ids, 1), isTrue);

      // 7. Progress survives a genuine reload from device storage — not a
      //    mock, the real platform channel and the real file.
      final reloaded = await AppState.load();
      expect(reloaded.starsFor(lesson.id), state.starsFor(lesson.id));
      expect(reloaded.log.length, lesson.activities.length);

      await tester.pump(const Duration(seconds: 3));
    },
  );

  testWidgets(
    'on device: a letter lesson is traceable at its own band',
    timeout: const Timeout(Duration(minutes: 3)),
    (tester) async {
      final state = await AppState.load();
      await state.resetProgress();
      final curriculum = await Curriculum.load(kContentPacks);

      // Letters live in chapter two, which a child reaches by finishing
      // chapter one. Unlock it the way the app does — by awarding the
      // lessons before it — rather than by reaching past the model.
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
      await tester.pump(const Duration(milliseconds: 300));
      await reachMap(tester, '🦁');

      // The map opens on the next lesson, so "A for Apple" is already in
      // view without the child scrolling 40 nodes to find it.
      final letterA = curriculum.lessons[20];
      expect(letterA.title, 'A for Apple');
      expect(letterA.band, 'lkg', reason: 'letters are scored more tightly');
      expect(find.text(letterA.title), findsOneWidget);

      await tester.tap(find.text(letterA.icon));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.textContaining('This is A.'), findsOneWidget);
      for (var i = 0; i < letterA.activities.length; i++) {
        expect(find.byType(TraceCanvas), findsOneWidget);
        await traceActivity(tester);
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(find.text('You did it!'), findsOneWidget);
      expect(state.starsFor(letterA.id), greaterThan(0));
      expect(state.masteryFor('letter.upper.a'), greaterThan(0.15));

      await tester.tap(find.text('Back to the map'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(state.isUnlocked(curriculum.ids, 21), isTrue,
          reason: 'B unlocks after A');

      await state.resetProgress();
      await tester.pump(const Duration(seconds: 2));
    },
  );

  testWidgets(
    'on device: a two-digit number lesson is traceable at the UKG band',
    timeout: const Timeout(Duration(minutes: 4)),
    (tester) async {
      final state = await AppState.load();
      await state.resetProgress();
      final curriculum = await Curriculum.load(kContentPacks);

      // Counting is the last chapter; unlock it the way the app does.
      for (final l in curriculum.lessons.take(56)) {
        await state.awardLesson(l.id, 3);
      }

      final voice = SilentVoice();
    await tester.pumpWidget(
        RekhaApp(
            state: state,
            curriculum: curriculum,
            voice: voice,
            music: SilentMusic()));
      await tester.pump(const Duration(milliseconds: 300));
      await reachMap(tester, '🐢');

      final teens = curriculum.lessons[56];
      expect(teens.title, 'Ten to nineteen');
      // UKG is the first band where mean deviation is an actual gate, so this
      // is the tightest tracing in the app — worth proving on real hardware
      // at the device's real DPI rather than only in a synthetic test size.
      expect(teens.band, 'ukg');
      expect(teens.activities.length, 5);
      expect(find.text(teens.title), findsOneWidget);

      await tester.tap(find.text(teens.icon));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      expect(find.textContaining('Ten, then eleven.'), findsOneWidget);
      for (var i = 0; i < teens.activities.length; i++) {
        expect(find.byType(TraceCanvas), findsOneWidget,
            reason: 'activity ${i + 1} of 5 is on screen');
        await traceActivity(tester);
        await tester.pump(const Duration(milliseconds: 200));
      }

      expect(find.text('You did it!'), findsOneWidget);
      expect(state.starsFor(teens.id), greaterThan(0));
      expect(state.log.where((e) => e.skill == 'number.tens.10').length, 5);

      await tester.tap(find.text('Back to the map'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      await state.resetProgress();
      await tester.pump(const Duration(seconds: 2));
    },
  );

  testWidgets(
    'on device: a maths lesson plays through the quiz engines',
    timeout: const Timeout(Duration(minutes: 3)),
    (tester) async {
      final state = await AppState.load();
      await state.resetProgress();
      final curriculum = await Curriculum.load(kContentPacks);

      // "First Sums" is the last chapter; unlock it the way the app does.
      final maths = curriculum.lessons.firstWhere((l) => l.id == 'm04');
      final index = curriculum.ids.indexOf('m04');
      for (final l in curriculum.lessons.take(index)) {
        await state.awardLesson(l.id, 3);
      }

      final voice = SilentVoice();
      await tester.pumpWidget(
          RekhaApp(
            state: state,
            curriculum: curriculum,
            voice: voice,
            music: SilentMusic()));
      await tester.pump(const Duration(milliseconds: 300));
      await reachMap(tester, '🐦');

      expect(maths.title, 'Adding One');
      expect(find.text(maths.title), findsOneWidget);
      await tester.tap(find.text(maths.icon).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      // Sums are numeric entry: a keypad, never a keyboard (§13).
      expect(find.byType(TextField), findsNothing);

      for (final activity in maths.activities) {
        final body = activity.body as NumericEntryBody;
        for (final ch in body.answer.toString().split('')) {
          await tester.tap(find.widgetWithText(GestureDetector, ch).last);
          await tester.pump(const Duration(milliseconds: 120));
        }
        await tester.pump(const Duration(milliseconds: 250));
      }

      expect(find.text('You did it!'), findsOneWidget);
      expect(state.starsFor(maths.id), 3);
      expect(state.log.length, maths.activities.length);
      expect(state.log.every((e) => e.correct), isTrue);
      // A tap has no geometry, and the log must not invent any.
      expect(state.log.every((e) => !e.isTrace), isTrue);
      expect(state.masteryFor('maths.add.plus1'), greaterThan(0.15));

      await state.resetProgress();
      await tester.pump(const Duration(seconds: 2));
    },
  );

  testWidgets(
    'on device: a bundled prompt really decodes and plays',
    timeout: const Timeout(Duration(minutes: 2)),
    (tester) async {
      // The journey tests above run silent so they stay fast and
      // deterministic, which means none of them would notice if the audio
      // never came out. This one uses the real player against the real
      // bundle — the only way to tell "spoke the prompt" from "did nothing".
      final voice = BundledVoice();
      addTearDown(voice.dispose);

      await voice.speak(const VoiceClip.prompt('n01a'));
      await tester.pump(const Duration(milliseconds: 900));

      expect(voice.lastError, isNull,
          reason: 'the bundled clip would not play');

      final duration = await voice.debugPlayer.getDuration();
      expect(duration, isNotNull, reason: 'the clip decoded to nothing');
      expect(duration!.inMilliseconds, greaterThan(400),
          reason: 'the clip is too short to be a spoken sentence');

      // A clip that does not exist must fail quietly, not take the lesson
      // down with it.
      await voice.speak(const VoiceClip.prompt('no_such_activity'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(ErrorWidget), findsNothing);
    },
  );

  testWidgets(
    'on device: an abandoned trace is never scored as a failure',
    timeout: const Timeout(Duration(minutes: 2)),
    (tester) async {
      final state = await AppState.load();
      await state.resetProgress();
      final curriculum = await Curriculum.load(kContentPacks);

      final voice = SilentVoice();
    await tester.pumpWidget(
        RekhaApp(
            state: state,
            curriculum: curriculum,
            voice: voice,
            music: SilentMusic()));
      await tester.pump(const Duration(milliseconds: 300));
      await reachMap(tester, '🐘');
      await tester.tap(find.text('🛝'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));

      final finder = find.byType(TraceCanvas);
      final box = tester.renderObject<RenderBox>(finder);
      final origin = box.localToGlobal(Offset.zero);
      final canvas = tester.widget<TraceCanvas>(finder);
      final layout = TraceLayout.fit(box.size, leftHanded: canvas.leftHanded);
      final pts = layout.apply(canvas.activity.strokes.first).points;

      final gesture = await tester.startGesture(origin + pts.first);
      await tester.pump();
      for (var i = 1; i < pts.length ~/ 3; i += 2) {
        await gesture.moveTo(origin + pts[i]);
        await tester.pump(const Duration(milliseconds: 8));
      }
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 400));

      // No reward, no error, no red — the lesson simply waits.
      expect(find.text('You did it!'), findsNothing);
      expect(find.byType(TraceCanvas), findsOneWidget);
      expect(state.log, isEmpty);
      expect(state.totalStars, 0);

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 800));
      expect(find.byType(TraceCanvas), findsNothing);

      await state.resetProgress();
    },
  );
}
