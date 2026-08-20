import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekha/main.dart' show kContentPacks;
import 'package:rekha/models/content.dart';
import 'package:rekha/models/parent_report.dart';
import 'package:rekha/models/progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The parent dashboard (§12).
///
/// These numbers are the ones a parent uses to decide whether the app is
/// working, and they are computed from the same log the adaptive engine acts
/// on. So they have to be derived and checkable rather than eyeballed in a
/// screenshot — "why is my child repeating this?" deserves an answer that can
/// be traced back to evidence.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.resetStatic();
    rootBundle.clear();
  });

  Future<(AppState, Curriculum)> boot() async {
    SharedPreferences.setMockInitialValues({});
    return (await AppState.load(), await Curriculum.load(kContentPacks));
  }

  ActivityOutcome ok({int stars = 3}) =>
      ActivityOutcome.answered(correct: true, stars: stars);
  ActivityOutcome nope({int stars = 1}) =>
      ActivityOutcome.answered(correct: false, stars: stars);

  test('an empty log reports nothing rather than zeroes', () async {
    final (state, curriculum) = await boot();
    final r = ParentReport.from(state, curriculum);

    expect(r.hasData, isFalse);
    expect(r.activitiesDone, 0);
    // An average of no attempts is not 0% — it is unknown, and showing a
    // parent "0% correct" before their child has done anything would be a
    // lie about the child.
    expect(r.accuracy, isNull);
    expect(r.lastPlayed, isNull);
    expect(r.streakDays, 0);
    expect(r.chapters.length, 12, reason: 'unstarted chapters still appear');
    expect(r.chapters.every((c) => !c.started), isTrue);
  });

  test('accuracy counts answers right first time, not stars', () async {
    final (state, curriculum) = await boot();
    for (var i = 0; i < 3; i++) {
      await state.recordAttempt(
        lessonId: 'm01', activityId: 'm01$i', skill: 'maths.count.to5',
        outcome: ok(),
      );
    }
    await state.recordAttempt(
      lessonId: 'm01', activityId: 'm01x', skill: 'maths.count.to5',
      outcome: nope(),
    );

    final r = ParentReport.from(state, curriculum);
    expect(r.activitiesDone, 4);
    expect(r.accuracy, closeTo(0.75, 0.001));
    // A wrong answer still earned a star, so stars and accuracy must not be
    // the same number (§10 — finishing always earns something).
    expect(r.totalStars, isNot(equals(r.activitiesDone * 3)));
  });

  test('chapter progress counts completed lessons, not attempts', () async {
    final (state, curriculum) = await boot();
    // Three lessons of chapter one finished; a fourth attempted but not.
    for (final id in ['n01', 'n02', 'n03']) {
      await state.awardLesson(id, 3);
    }
    await state.recordAttempt(
      lessonId: 'n04', activityId: 'n04a', skill: 'motor.line.diagonal',
      outcome: ok(),
    );

    final r = ParentReport.from(state, curriculum);
    final first = r.chapters.first;
    expect(first.title, 'Lines and Shapes');
    expect(first.complete, 3);
    // Twenty teaching lessons plus the chapter's exam (§8). The exam counts
    // toward the chapter because it *is* a lesson in it — a parent reading
    // "3 of 21" should be seeing everything their child still has left here,
    // and the test is part of that.
    expect(first.total, 21);
    expect(first.fraction, closeTo(3 / 21, 0.001));
    expect(r.lessonsComplete, 3);
    expect(r.chapters[1].started, isFalse, reason: 'colouring not begun');
  });

  test('strengths and weaknesses only cover skills actually met', () async {
    final (state, curriculum) = await boot();

    // One skill answered well repeatedly, one answered badly repeatedly.
    for (var i = 0; i < 6; i++) {
      await state.recordAttempt(
        lessonId: 'a01', activityId: 'a01$i', skill: 'letter.upper.a',
        outcome: ok(),
      );
      await state.recordAttempt(
        lessonId: 'a02', activityId: 'a02$i', skill: 'letter.upper.b',
        outcome: nope(),
      );
    }

    final r = ParentReport.from(state, curriculum);
    expect(r.strengths.first.skill, 'letter.upper.a');
    expect(r.needsWork.first.skill, 'letter.upper.b');
    expect(r.strengths.first.mastery,
        greaterThan(r.needsWork.first.mastery));

    // A skill the child has never met is not a weakness. Only two skills
    // have been attempted, so only two may appear anywhere.
    final named = {...r.strengths, ...r.needsWork}.map((s) => s.skill).toSet();
    expect(named, {'letter.upper.a', 'letter.upper.b'});
    expect(r.strengths.first.attempts, 6);

    // And a parent is not shown a dotted machine path.
    expect(r.needsWork.first.label, 'Letter upper b');
  });

  group('practice history', () {
    /// Build a log directly, because these are questions about *when* things
    /// happened and recordAttempt always stamps "now".
    AppState withLog(AppState state, List<DateTime> times) {
      for (final t in times) {
        state.debugAppend(AttemptEvent(
          lessonId: 'n01',
          activityId: 'n01a',
          skill: 'motor.line.vertical',
          at: t,
          correct: true,
          stars: 3,
        ));
      }
      return state;
    }

    test('a streak that ran up to yesterday still counts', () async {
      final (state, curriculum) = await boot();
      final now = DateTime(2026, 8, 18, 9);
      final yday = now.subtract(const Duration(days: 1));
      withLog(state, [
        yday,
        now.subtract(const Duration(days: 2)),
        now.subtract(const Duration(days: 3)),
      ]);

      final r = ParentReport.from(state, curriculum, now: now);
      // Children miss a day. Zeroing the streak before they have woken up
      // is a punishment for nothing.
      expect(r.streakDays, 3);
      expect(r.daysPractisedThisWeek, 3);
    });

    test('a gap breaks the streak but not the weekly count', () async {
      final (state, curriculum) = await boot();
      final now = DateTime(2026, 8, 18, 9);
      withLog(state, [
        now,
        now.subtract(const Duration(days: 3)),
        now.subtract(const Duration(days: 4)),
      ]);

      final r = ParentReport.from(state, curriculum, now: now);
      expect(r.streakDays, 1);
      expect(r.daysPractisedThisWeek, 3);
    });

    test('time on task ignores the gap when the tablet is put down', () async {
      final (state, curriculum) = await boot();
      final now = DateTime(2026, 8, 18, 9);
      withLog(state, [
        now,
        now.add(const Duration(minutes: 2)),
        now.add(const Duration(minutes: 4)),
        // Dinner.
        now.add(const Duration(hours: 3)),
        now.add(const Duration(hours: 3, minutes: 3)),
      ]);

      final r = ParentReport.from(state, curriculum, now: now);
      // Two sittings of 4 and 3 minutes — not three hours and seven minutes.
      expect(r.timeOnTask, const Duration(minutes: 7));
    });

    test('a single attempt is not credited as time practised', () async {
      final (state, curriculum) = await boot();
      final now = DateTime(2026, 8, 18, 9);
      withLog(state, [now]);

      final r = ParentReport.from(state, curriculum, now: now);
      expect(r.timeOnTask, Duration.zero, reason: 'one tap is not a minute');
      expect(r.activitiesDone, 1);
    });
  });
}
