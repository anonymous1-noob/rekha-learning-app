import 'content.dart';
import 'progress.dart';

/// How much of one chapter is done.
class ChapterProgress {
  const ChapterProgress({
    required this.title,
    required this.complete,
    required this.total,
    required this.stars,
  });

  final String title;
  final int complete;
  final int total;
  final int stars;

  double get fraction => total == 0 ? 0 : complete / total;
  bool get started => complete > 0;
}

class SkillStanding {
  const SkillStanding(this.skill, this.mastery, this.attempts);

  final String skill;
  final double mastery;
  final int attempts;

  /// `letter.upper.a` → `Letter upper a`. The skill graph is board-neutral
  /// and machine-readable (§6); a parent should not have to read a dotted
  /// path to find out their child struggles with the letter A.
  String get label {
    final parts = skill.split('.');
    final words = parts.map((p) => p.replaceAll('_', ' ')).toList();
    final s = words.join(' ');
    return s.isEmpty ? skill : s[0].toUpperCase() + s.substring(1);
  }
}

/// Everything the grown-up screen shows (§12), computed from the attempt log
/// and nothing else.
///
/// Kept out of the widget deliberately. These numbers are the same ones the
/// adaptive engine acts on, so they have to be checkable in a test rather than
/// eyeballed in a UI — a parent asking "why is my child repeating this?"
/// deserves an answer that is derived, not asserted.
class ParentReport {
  ParentReport._({
    required this.totalStars,
    required this.activitiesDone,
    required this.lessonsComplete,
    required this.lessonsTotal,
    required this.daysPractisedThisWeek,
    required this.streakDays,
    required this.accuracy,
    required this.timeOnTask,
    required this.chapters,
    required this.strengths,
    required this.needsWork,
    required this.lastPlayed,
  });

  final int totalStars;
  final int activitiesDone;
  final int lessonsComplete;
  final int lessonsTotal;
  final int daysPractisedThisWeek;
  final int streakDays;

  /// Share of attempts answered right first time. Null until there is
  /// anything to divide — an empty average is a lie, not a zero.
  final double? accuracy;

  final Duration timeOnTask;
  final List<ChapterProgress> chapters;
  final List<SkillStanding> strengths;
  final List<SkillStanding> needsWork;
  final DateTime? lastPlayed;

  bool get hasData => activitiesDone > 0;

  /// Attempts more than this far apart are separate sittings, not one long
  /// one. Children put a tablet down mid-lesson and come back after dinner;
  /// counting that gap as practice would flatter the numbers.
  static const sessionGap = Duration(minutes: 5);

  static ParentReport from(
    AppState state,
    Curriculum curriculum, {
    DateTime? now,
  }) {
    final today = _dayOf(now ?? DateTime.now());
    final log = state.log;

    // Chapter progress walks the curriculum, so a chapter with nothing done
    // still appears — "not started" is information a parent wants.
    final chapters = <ChapterProgress>[];
    for (final pack in curriculum.packs) {
      var complete = 0, stars = 0;
      for (final lesson in pack.lessons) {
        final s = state.starsFor(lesson.id);
        if (s > 0) complete++;
        stars += s;
      }
      chapters.add(ChapterProgress(
        title: pack.title,
        complete: complete,
        total: pack.lessons.length,
        stars: stars,
      ));
    }

    final attemptsPerSkill = <String, int>{};
    for (final e in log) {
      attemptsPerSkill[e.skill] = (attemptsPerSkill[e.skill] ?? 0) + 1;
    }

    // Only skills the child has actually met. A skill at its 0.15 prior
    // because it has never been seen is not a weakness.
    final standings = [
      for (final entry in attemptsPerSkill.entries)
        SkillStanding(entry.key, state.masteryFor(entry.key), entry.value),
    ]..sort((a, b) => b.mastery.compareTo(a.mastery));

    final days = {for (final e in log) _dayOf(e.at)};
    final week = days.where((d) => today.difference(d).inDays < 7).length;

    // A streak that ran up to yesterday still counts. Children miss a day,
    // and resetting the number to zero before they have even woken up is a
    // punishment for nothing.
    const day = Duration(days: 1);
    var cursor = days.contains(today) ? today : today.subtract(day);
    var streak = 0;
    while (days.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(day);
    }

    final correct = log.where((e) => e.correct).length;

    return ParentReport._(
      totalStars: state.totalStars,
      activitiesDone: log.length,
      lessonsComplete: curriculum.ids.where(state.isComplete).length,
      lessonsTotal: curriculum.lessons.length,
      daysPractisedThisWeek: week,
      streakDays: streak,
      accuracy: log.isEmpty ? null : correct / log.length,
      timeOnTask: _timeOnTask(log),
      chapters: chapters,
      strengths: standings.take(3).toList(),
      needsWork: standings.reversed.take(3).toList(),
      lastPlayed: log.isEmpty ? null : log.last.at,
    );
  }

  static DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

  /// Sum the spans of continuous play. An attempt on its own contributes
  /// nothing measurable, which is honest: one tap is not a minute of work.
  static Duration _timeOnTask(List<AttemptEvent> log) {
    if (log.length < 2) return Duration.zero;
    final times = [for (final e in log) e.at]..sort();
    var total = Duration.zero;
    var start = times.first;
    for (var i = 1; i < times.length; i++) {
      final gap = times[i].difference(times[i - 1]);
      if (gap > sessionGap) {
        total += times[i - 1].difference(start);
        start = times[i];
      }
    }
    return total + times.last.difference(start);
  }
}
