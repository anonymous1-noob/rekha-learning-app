import 'package:flutter_test/flutter_test.dart';
import 'package:rekha/engine/geometry.dart';
import 'package:rekha/engine/trace_scorer.dart';
import 'package:rekha/models/progress.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('path parsing and resampling', () {
    test('a straight line resamples to evenly spaced points', () {
      final s = Stroke.parse('M0 0 L100 0', spacing: 5);
      expect(s.length, closeTo(100, 0.5));
      expect(s.points.first, const Offset(0, 0));
      expect(s.points.last.dx, closeTo(100, 0.5));
      for (var i = 1; i < s.points.length - 1; i++) {
        expect((s.points[i] - s.points[i - 1]).distance, closeTo(5, 0.6));
      }
    });

    test('cubic segments are flattened and chained', () {
      final s = Stroke.parse('M0 0 C50 -50 150 50 200 0 C250 -50 350 50 400 0');
      expect(s.points.first, const Offset(0, 0));
      expect(s.points.last.dx, closeTo(400, 1));
      expect(s.length, greaterThan(400));
    });

    test('Z closes the subpath', () {
      final s = Stroke.parse('M0 0 L100 0 L100 100 Z');
      expect(s.points.last.dx, closeTo(0, 1));
      expect(s.points.last.dy, closeTo(0, 1));
    });
  });

  group('scoring', () {
    // A tolerance of 8mm at ~3.78 logical px/mm is ~30px of slack.
    ActivityAttempt attemptOn(String d) => ActivityAttempt(
          [Stroke.parse(d)],
          TraceBand.nursery,
          kLogicalPxPerMm,
        );

    test('tracing the full path forwards passes and earns stars', () {
      final a = attemptOn('M0 0 L400 0');
      for (final p in a.strokes.first.points) {
        a.attempts.first.addPoint(p);
      }
      final score = a.score();
      expect(score.coverage, greaterThan(0.95));
      expect(score.reversals, 0);
      expect(score.passes(TraceBand.nursery), isTrue);
      expect(score.stars(TraceBand.nursery), greaterThanOrEqualTo(2));
    });

    test('stopping halfway fails the coverage gate', () {
      final a = attemptOn('M0 0 L400 0');
      final pts = a.strokes.first.points;
      for (var i = 0; i < pts.length ~/ 2; i++) {
        a.attempts.first.addPoint(pts[i]);
      }
      final score = a.score();
      expect(score.coverage, lessThan(0.6));
      expect(score.passes(TraceBand.nursery), isFalse);
      expect(score.stars(TraceBand.nursery), 0);
    });

    test('tracing backwards is detected as a direction regression', () {
      final a = attemptOn('M0 0 L400 0');
      final pts = a.strokes.first.points;
      // Go forward a third of the way, then reverse.
      final third = pts.length ~/ 3;
      for (var i = 0; i < third; i++) {
        a.attempts.first.addPoint(pts[i]);
      }
      for (var i = third - 1; i >= 0; i--) {
        a.attempts.first.addPoint(pts[i]);
      }
      expect(a.score().reversals, greaterThan(0));
    });

    test('the arc-length cursor never moves backwards', () {
      final a = attemptOn('M0 0 L400 0');
      final pts = a.strokes.first.points;
      for (var i = 0; i < pts.length; i++) {
        a.attempts.first.addPoint(pts[i]);
      }
      final peak = a.attempts.first.cursor;
      a.attempts.first.addPoint(pts.first);
      expect(a.attempts.first.cursor, peak);
    });

    test('a lift before completion is counted', () {
      final a = attemptOn('M0 0 L400 0');
      a.attempts.first.addPoint(a.strokes.first.points.first);
      a.attempts.first.lift();
      expect(a.score().lifts, 1);
    });

    test('tolerance is tighter for older bands', () {
      expect(TraceBand.nursery.toleranceMm,
          greaterThan(TraceBand.classOne.toleranceMm));
      expect(TraceBand.nursery.assist, greaterThan(TraceBand.classOne.assist));
    });
  });

  group('mastery', () {
    test('repeated success drives P(mastery) past the unlock threshold', () {
      final m = SkillMastery('motor.line.vertical');
      for (var i = 0; i < 6; i++) {
        m.observe(correct: true);
      }
      expect(m.pMastery, greaterThan(0.85));
      expect(m.mastered, isTrue);
    });

    test('failure pulls P(mastery) back down', () {
      final m = SkillMastery('motor.line.vertical');
      for (var i = 0; i < 6; i++) {
        m.observe(correct: true);
      }
      final high = m.pMastery;
      m.observe(correct: false);
      expect(m.pMastery, lessThan(high));
    });
  });

  group('persistence robustness', () {
    test('corrupt stored values never stop the app from opening', () async {
      // Exactly the shape a mangled write produces: literal backslashes,
      // so jsonDecode throws.
      SharedPreferences.setMockInitialValues({
        'stars.v1': r'{\"n01\":3}',
        'mastery.v1': 'not json at all',
        'attempts.v1': '[[[',
        'avatar.v1': '\u{1F42F}',
      });

      final state = await AppState.load();

      expect(state.totalStars, 0);
      expect(state.log, isEmpty);
      expect(state.masteryFor('motor.line.vertical'), 0.15);
      expect(state.avatar, isNotNull); // the readable value still survives
    });

    test('well-formed stored values are restored', () async {
      SharedPreferences.setMockInitialValues({
        'stars.v1': '{"n01":3,"n02":2}',
        'avatar.v1': 'X',
      });

      final state = await AppState.load();

      expect(state.starsFor('n01'), 3);
      expect(state.totalStars, 5);
      expect(state.avatar, 'X');
    });
  });
}