import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rekha/engine/trace_scorer.dart';
import 'package:rekha/models/content.dart';
import 'package:rekha/models/exam_result.dart';
import 'package:rekha/models/progress.dart';
import 'package:rekha/screens/exam_result_screen.dart';

/// The exam result: a score, feedback and a summary.
///
/// The load-bearing property is that none of the feedback is invented. Every
/// line traces back to one of the scorer's five terms (§5), so these tests
/// are mostly about the mapping being honest in both directions: it says a
/// thing went wrong when it did, and it stays quiet when it did not.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(rootBundle.clear);

  const band = TraceBand.nursery; // 8 mm tolerance, coverage gate 0.70

  Lesson exam({bool level = false}) => Lesson(
        id: level ? 'xlnursery' : 'xnursery',
        title: level ? 'Nursery Level Test' : 'Lines and Shapes Test',
        skill: level ? 'level.nursery' : 'exam.nursery',
        icon: '🏅',
        band: 'nursery',
        isExam: true,
        cost: level ? 18 : 12,
        activities: const [],
      );

  ExamAnswer traced(
    int n, {
    double coverage = 1.0,
    double dev = 0.4,
    int reversals = 0,
    int lifts = 0,
    bool sequenceOk = true,
  }) =>
      ExamAnswer(
        activityId: 'q$n',
        prompt: 'Question $n',
        outcome: ActivityOutcome.traced(
          TraceScore(
            coverage: coverage,
            meanDeviationMm: dev,
            maxDeviationMm: dev * 2,
            reversals: reversals,
            lifts: lifts,
            sequenceOk: sequenceOk,
          ),
          band,
        ),
      );

  ExamAnswer answered(int n, {required bool correct, required int stars}) =>
      ExamAnswer(
        activityId: 'q$n',
        prompt: 'Question $n',
        outcome: ActivityOutcome.answered(correct: correct, stars: stars),
      );

  ExamResult resultOf(List<ExamAnswer> answers, {bool level = false}) =>
      ExamResult(lesson: exam(level: level), answers: answers, band: band);

  List<String> texts(List<ExamNote> notes) => [for (final n in notes) n.text];

  group('the score', () {
    test('is the stars earned as a share of the stars on offer', () {
      final r = resultOf([for (var i = 0; i < 4; i++) traced(i)]);

      expect(r.questions, 4);
      expect(r.starsEarned, 12);
      expect(r.starsPossible, 12);
      expect(r.score, 100);
    });

    test('a half-marks paper scores near half', () {
      // Three stars on two questions, one star on the other two.
      final r = resultOf([
        traced(0),
        traced(1),
        traced(2, coverage: 0.80, dev: 6, reversals: 2, lifts: 4),
        traced(3, coverage: 0.80, dev: 6, reversals: 2, lifts: 4),
      ]);

      expect(r.starsEarned, 8);
      expect(r.score, 67);
    });

    test('passes at the same bar the promotion rule uses', () {
      // Two stars a question is the pass; §10 grants one star for finishing,
      // so one star cannot be evidence of anything.
      final twoStars = [
        for (var i = 0; i < 4; i++) answered(i, correct: true, stars: 2),
      ];
      expect(resultOf(twoStars).stars, 2);
      expect(resultOf(twoStars).passed, isTrue);
      expect(AppState.passedAt(resultOf(twoStars).stars), isTrue);

      final oneStar = [
        for (var i = 0; i < 4; i++) answered(i, correct: false, stars: 1),
      ];
      expect(resultOf(oneStar).passed, isFalse);
    });

    test('an unattempted paper does not divide by zero', () {
      final r = resultOf([]);
      expect(r.score, 0);
      expect(r.stars, 1);
      expect(r.verdict, 'Nothing was attempted.');
      expect(r.toPractise, isEmpty);
      expect(r.best, isNull);
      expect(r.histogram, [0, 0, 0, 0]);
    });
  });

  group('feedback names what actually happened', () {
    test('strokes drawn backwards are reported, with the count', () {
      final r = resultOf([
        traced(0, reversals: 3),
        traced(1, reversals: 1),
      ]);

      expect(r.reversals, 4);
      expect(texts(r.toPractise),
          contains('Some strokes went the wrong way (4 times).'));
    });

    test('a single reversal is not pluralised', () {
      final r = resultOf([traced(0, reversals: 1)]);
      expect(texts(r.toPractise),
          contains('Some strokes went the wrong way (1 time).'));
    });

    test('starting in the wrong place is reported ahead of a wobble', () {
      final r = resultOf([
        traced(0, sequenceOk: false, dev: 7),
        traced(1, sequenceOk: false, dev: 7),
      ]);

      // Stroke order is a habit; a wobble is a wobble. The habit comes first.
      expect(r.toPractise.first.topic, ExamTopic.order);
      expect(r.toPractise.first.text,
          '2 shapes were started in the wrong place.');
    });

    test('shapes left unfinished are reported with how far they got', () {
      final r = resultOf([
        traced(0, coverage: 0.72),
        traced(1, coverage: 0.78),
      ]);

      expect(texts(r.toPractise), contains(startsWith('Some shapes stopped')));
      expect(texts(r.toPractise).join(), contains('75%'));
    });

    test('wandering wide of the path is reported in millimetres', () {
      // Over 55% of the band's 8 mm tolerance.
      final r = resultOf([traced(0, dev: 5.0), traced(1, dev: 5.0)]);

      expect(texts(r.toPractise), contains(contains('5.0 mm off')));
      expect(r.toPractise.any((n) => n.topic == ExamTopic.accuracy), isTrue);
    });

    test('a heavy pen hand is reported only when it is heavy', () {
      // One lift per question is normal and says nothing.
      final ordinary = resultOf([traced(0, lifts: 1), traced(1, lifts: 1)]);
      expect(ordinary.toPractise.any((n) => n.topic == ExamTopic.lifts),
          isFalse);

      final heavy = resultOf([traced(0, lifts: 5), traced(1, lifts: 4)]);
      expect(texts(heavy.toPractise),
          contains('The pencil came up a lot (9 times).'));
    });

    test('wrong answers on a quiz paper are counted, not the geometry', () {
      final r = resultOf([
        answered(0, correct: false, stars: 1),
        answered(1, correct: true, stars: 3),
        answered(2, correct: false, stars: 1),
      ]);

      expect(texts(r.toPractise), contains('2 questions needed a second go.'));
      // There is no geometry on a tap, so nothing geometric may be claimed.
      expect(r.meanCoverage, isNull);
      expect(r.meanDeviationMm, isNull);
      expect(r.toPractise.any((n) => n.topic == ExamTopic.direction), isFalse);
    });

    test('at most three things to practise, so it stays actionable', () {
      final r = resultOf([
        traced(0,
            coverage: 0.72,
            dev: 7,
            reversals: 5,
            lifts: 9,
            sequenceOk: false),
        traced(1,
            coverage: 0.72,
            dev: 7,
            reversals: 5,
            lifts: 9,
            sequenceOk: false),
      ]);
      expect(r.toPractise.length, 3);
    });
  });

  group('feedback stays quiet about what went right', () {
    test('a clean paper has nothing to practise and plenty that went well',
        () {
      final r = resultOf([for (var i = 0; i < 5; i++) traced(i)]);

      expect(r.toPractise, isEmpty);
      expect(texts(r.didWell), contains('Every stroke went the right way.'));
      // Capped at three, like the practice list. A clean paper earns more
      // compliments than that, and a screen of them would read as padding.
      expect(r.didWell, hasLength(3));
      expect(r.meanCoverage, 1.0);
    });

    test('a passing child is never handed a list of only faults', () {
      // The one property that matters for how this reads to a parent.
      final r = resultOf([
        traced(0, reversals: 2),
        traced(1, reversals: 1),
        traced(2),
        traced(3),
      ]);

      expect(r.passed, isTrue);
      expect(r.didWell, isNotEmpty);
      expect(r.toPractise, isNotEmpty);
    });

    test('nothing geometric is praised on a paper with no geometry', () {
      final r = resultOf([
        answered(0, correct: true, stars: 3),
        answered(1, correct: true, stars: 3),
      ]);

      expect(texts(r.didWell), ['Every question right first time.']);
    });
  });

  group('the verdict', () {
    test('a level test talks about moving up, a chapter test does not', () {
      final clean = [for (var i = 0; i < 4; i++) traced(i)];

      expect(resultOf(clean, level: true).isLevelTest, isTrue);
      expect(resultOf(clean, level: true).verdict, contains('next level'));
      expect(resultOf(clean).isLevelTest, isFalse);
      expect(resultOf(clean).verdict, contains('chapter'));
    });

    test('a failed level test says not yet, without saying failed', () {
      final poor = [
        for (var i = 0; i < 4; i++) answered(i, correct: false, stars: 1),
      ];
      final v = resultOf(poor, level: true).verdict;

      expect(v, contains('Not quite ready'));
      expect(v.toLowerCase(), isNot(contains('fail')));
    });
  });

  group('the summary', () {
    test('counts how many questions landed on each star', () {
      final r = resultOf([
        traced(0),
        traced(1),
        answered(2, correct: true, stars: 2),
        answered(3, correct: false, stars: 1),
      ]);

      expect(r.histogram, [0, 1, 1, 2]);
      expect(r.best!.stars, 3);
      expect(r.weakest!.stars, 1);
      expect(r.rightFirstTime, 3);
    });
  });

  group('the result screen', () {
    testWidgets('shows the score, the feedback and every question',
        (tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final r = resultOf([
        traced(0, reversals: 3),
        traced(1),
        traced(2),
        traced(3),
      ]);

      await tester.pumpWidget(
        MaterialApp(home: ExamResultScreen(result: r)),
      );
      await tester.pump();

      expect(find.text('${r.score}%'), findsOneWidget);
      expect(find.text('You passed!'), findsOneWidget);
      expect(find.text('${r.starsEarned} of ${r.starsPossible} stars'),
          findsOneWidget);
      expect(find.text('Worth practising'.toUpperCase()), findsOneWidget);
      expect(find.text('Some strokes went the wrong way (3 times).'),
          findsOneWidget);

      // Every question on the paper is listed, in order.
      for (var i = 0; i < r.questions; i++) {
        expect(find.text('Question $i'), findsOneWidget);
        expect(find.text('${i + 1}'), findsOneWidget);
      }
    });

    testWidgets('a failed paper says good try, and offers a way back',
        (tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final r = resultOf([
        for (var i = 0; i < 4; i++) answered(i, correct: false, stars: 1),
      ]);

      await tester.pumpWidget(
        MaterialApp(home: ExamResultScreen(result: r)),
      );
      await tester.pump();

      expect(find.text('Good try!'), findsOneWidget);
      // No screen in the child surface is a dead end.
      expect(find.text('Back to the map'), findsOneWidget);
      expect(find.textContaining('fail'), findsNothing);
    });
  });
}
