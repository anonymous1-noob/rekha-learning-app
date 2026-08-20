import 'dart:math' as math;

import '../engine/trace_scorer.dart';
import 'content.dart';
import 'progress.dart';

/// What the child was asked, and how it went.
class ExamAnswer {
  const ExamAnswer({
    required this.activityId,
    required this.prompt,
    required this.outcome,
  });

  final String activityId;
  final String prompt;
  final ActivityOutcome outcome;

  int get stars => outcome.stars;
  bool get rightFirstTime => outcome.correct;
  TraceScore? get trace => outcome.trace;
}

/// What a piece of feedback is *about*, so the screen can pick an icon
/// without the model importing anything that draws.
enum ExamTopic { order, direction, completion, accuracy, lifts, answers }

class ExamNote {
  const ExamNote(this.topic, this.text);

  final ExamTopic topic;
  final String text;
}

/// The result of an exam: a score, feedback, and a per-question summary.
///
/// Every line of this is derived from numbers the scorer already produced —
/// the same five terms of §5 the adaptive model runs on. That is deliberate
/// and it is the same argument §9 makes for using BKT rather than an LLM: a
/// parent who asks *why* their child was told to practise stroke direction
/// gets an answer that can be checked, not a sentence a language model
/// thought sounded encouraging.
///
/// Nothing here is generated. "Some strokes went the wrong way (4 times)"
/// means the scorer counted four direction regressions, and if it counted
/// none the line does not appear.
class ExamResult {
  ExamResult({
    required this.lesson,
    required this.answers,
    required this.band,
  });

  final Lesson lesson;
  final List<ExamAnswer> answers;
  final TraceBand band;

  int get questions => answers.length;

  int get starsEarned => answers.fold(0, (a, b) => a + b.stars);

  int get starsPossible => 3 * questions;

  /// Percentage of the stars on offer. Shown to the parent, not the child —
  /// the child gets stars and a medal, which is what §10 is about.
  int get score =>
      starsPossible == 0 ? 0 : (100 * starsEarned / starsPossible).round();

  int get rightFirstTime => answers.where((a) => a.rightFirstTime).length;

  /// The lesson-star equivalent, using exactly the same rounding the rest of
  /// the app uses so an exam cannot pass by one rule and fail by another.
  int get stars => questions == 0
      ? 1
      : (starsEarned / questions).round().clamp(1, 3);

  /// Passed at two stars, the same bar the promotion rule uses (§8). One star
  /// is what §10 grants for finishing at all, so one star is not evidence.
  bool get passed => AppState.passedAt(stars);

  /// True for the band-boundary tests, which are the ones that decide whether
  /// a child moves up a class rather than just finishes a chapter.
  bool get isLevelTest => lesson.skill.startsWith('level.');

  // ── the five terms, aggregated across the paper ─────────────────────────

  List<TraceScore> get _traces =>
      [for (final a in answers) if (a.trace != null) a.trace!];

  int get reversals => _traces.fold(0, (s, t) => s + t.reversals);
  int get lifts => _traces.fold(0, (s, t) => s + t.lifts);
  int get outOfOrder => _traces.where((t) => !t.sequenceOk).length;

  double? get meanCoverage => _traces.isEmpty
      ? null
      : _traces.fold(0.0, (s, t) => s + t.coverage) / _traces.length;

  double? get meanDeviationMm => _traces.isEmpty
      ? null
      : _traces.fold(0.0, (s, t) => s + t.meanDeviationMm) / _traces.length;

  int get wrongAnswers =>
      answers.where((a) => a.trace == null && !a.rightFirstTime).length;

  // ── feedback ────────────────────────────────────────────────────────────

  /// What to work on, most-worth-fixing first.
  ///
  /// Ordered by how much it matters to handwriting rather than by how large
  /// the number is: a letter started in the wrong place is a habit, and habits
  /// are worth more attention than a wobble.
  List<ExamNote> get toPractise {
    final out = <ExamNote>[];

    if (outOfOrder > 0) {
      out.add(ExamNote(
        ExamTopic.order,
        outOfOrder == 1
            ? 'One shape was started in the wrong place.'
            : '$outOfOrder shapes were started in the wrong place.',
      ));
    }
    if (reversals > 0) {
      out.add(ExamNote(
        ExamTopic.direction,
        'Some strokes went the wrong way '
        '($reversals ${reversals == 1 ? 'time' : 'times'}).',
      ));
    }
    final cov = meanCoverage;
    if (cov != null && cov < 0.90) {
      out.add(ExamNote(
        ExamTopic.completion,
        'Some shapes stopped before the end '
        '(${(cov * 100).round()}% of the way, on average).',
      ));
    }
    final dev = meanDeviationMm;
    if (dev != null && dev > band.toleranceMm * 0.55) {
      out.add(ExamNote(
        ExamTopic.accuracy,
        'The line wandered wide of the path '
        '(${dev.toStringAsFixed(1)} mm off, on average).',
      ));
    }
    if (lifts > questions) {
      out.add(ExamNote(
        ExamTopic.lifts,
        'The pencil came up a lot ($lifts times).',
      ));
    }
    if (wrongAnswers > 0) {
      out.add(ExamNote(
        ExamTopic.answers,
        '$wrongAnswers ${wrongAnswers == 1 ? 'question' : 'questions'} '
        'needed a second go.',
      ));
    }
    return out.take(3).toList();
  }

  /// What went well. Never empty when the child passed — a result that only
  /// lists faults is a result a parent reads as a telling-off, and §2's
  /// no-failure-state rule governs the language as much as the scoring.
  List<ExamNote> get didWell {
    final out = <ExamNote>[];

    if (rightFirstTime == questions && questions > 0) {
      out.add(const ExamNote(
        ExamTopic.answers,
        'Every question right first time.',
      ));
    }
    if (_traces.isNotEmpty) {
      if (outOfOrder == 0) {
        out.add(const ExamNote(
          ExamTopic.order,
          'Every shape was started in the right place.',
        ));
      }
      if (reversals == 0) {
        out.add(const ExamNote(
          ExamTopic.direction,
          'Every stroke went the right way.',
        ));
      }
      final cov = meanCoverage;
      if (cov != null && cov >= 0.95) {
        out.add(const ExamNote(
          ExamTopic.completion,
          'Every shape finished all the way.',
        ));
      }
      final dev = meanDeviationMm;
      if (dev != null && dev <= band.toleranceMm * 0.35) {
        out.add(ExamNote(
          ExamTopic.accuracy,
          'Stayed right on the line '
          '(${dev.toStringAsFixed(1)} mm off, on average).',
        ));
      }
      if (lifts == 0) {
        out.add(const ExamNote(
          ExamTopic.lifts,
          'Drawn in one go, without lifting.',
        ));
      }
    }
    return out.take(3).toList();
  }

  /// One line for the parent, at the top of the summary.
  String get verdict {
    if (questions == 0) return 'Nothing was attempted.';
    if (!passed) {
      return isLevelTest
          ? 'Not quite ready to move up yet — worth another go after some '
              'more practice.'
          : 'Worth going back over this chapter before trying again.';
    }
    if (score >= 95) {
      return isLevelTest
          ? 'Comfortably ready for the next level.'
          : 'This chapter is thoroughly learned.';
    }
    return isLevelTest
        ? 'Ready for the next level.'
        : 'This chapter is learned.';
  }

  /// The strongest and weakest questions, for the summary strip's ordering.
  ExamAnswer? get best => answers.isEmpty
      ? null
      : answers.reduce((a, b) => b.stars > a.stars ? b : a);

  ExamAnswer? get weakest => answers.isEmpty
      ? null
      : answers.reduce((a, b) => b.stars < a.stars ? b : a);

  /// How many questions earned each star count, 0..3.
  List<int> get histogram {
    final h = List.filled(4, 0);
    for (final a in answers) {
      h[a.stars.clamp(0, 3)]++;
    }
    return h;
  }

  /// Where the pass mark sits on the score dial, so the ring can draw it.
  static int get passMarkPercent => (100 * 1.5 / 3).round();

  /// Clamped for drawing.
  double get scoreFraction => math.min(1.0, score / 100);
}
