import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../engine/trace_scorer.dart';

/// What an activity reports when the child finishes it.
///
/// Every engine produces one of these, so the mastery model, the reward and
/// the parent dashboard do not have to know which engine ran. Only tracing
/// carries the geometric detail.
class ActivityOutcome {
  const ActivityOutcome({
    required this.stars,
    required this.correct,
    this.trace,
  });

  /// A quiz answer with no shades of grey: right first time is three stars,
  /// right after help is one. §10 — finishing always earns something.
  const ActivityOutcome.answered({required this.correct, required this.stars})
      : trace = null;

  factory ActivityOutcome.traced(TraceScore score, TraceBand band) =>
      ActivityOutcome(
        stars: score.stars(band),
        correct: score.passes(band),
        trace: score,
      );

  final int stars;
  final bool correct;
  final TraceScore? trace;
}

/// An immutable attempt event. Attempts are append-only (§13) — this is what
/// makes sync a pure append with no conflicts to merge when the backend
/// arrives. Phase 0 keeps the log locally and never uploads it.
class AttemptEvent {
  AttemptEvent({
    required this.lessonId,
    required this.activityId,
    required this.skill,
    required this.at,
    required this.correct,
    required this.stars,
    this.coverage,
    this.meanDevMm,
    this.reversals,
    this.lifts,
  });

  final String lessonId;
  final String activityId;
  final String skill;
  final DateTime at;
  final bool correct;
  final int stars;

  /// Tracing detail. Null for the engines that have no geometry — a tap on
  /// the right answer has no perpendicular deviation.
  final double? coverage;
  final double? meanDevMm;
  final int? reversals;
  final int? lifts;

  bool get isTrace => coverage != null;

  Map<String, dynamic> toJson() => {
        'lesson': lessonId,
        'activity': activityId,
        'skill': skill,
        'at': at.toIso8601String(),
        'ok': correct,
        'stars': stars,
        if (coverage != null) 'cov': coverage,
        if (meanDevMm != null) 'dev': meanDevMm,
        if (reversals != null) 'rev': reversals,
        if (lifts != null) 'lift': lifts,
      };

  static AttemptEvent fromJson(Map<String, dynamic> j) => AttemptEvent(
        lessonId: j['lesson'] as String,
        activityId: j['activity'] as String,
        skill: j['skill'] as String,
        at: DateTime.parse(j['at'] as String),
        // Logs written before engines other than tracing existed have no
        // 'ok'; a recorded attempt back then meant a completed trace.
        correct: j['ok'] as bool? ?? true,
        stars: j['stars'] as int,
        coverage: (j['cov'] as num?)?.toDouble(),
        meanDevMm: (j['dev'] as num?)?.toDouble(),
        reversals: j['rev'] as int?,
        lifts: j['lift'] as int?,
      );
}

/// Bayesian Knowledge Tracing, per skill (§9).
///
/// Four parameters, a few floats of state, runs on-device in microseconds and
/// works with the radio off. Deliberately not an LLM: a parent asking why
/// their child was moved down deserves an auditable answer.
class SkillMastery {
  SkillMastery(this.skill, {this.pMastery = 0.15});

  final String skill;
  double pMastery;

  static const double pTransit = 0.22; // P(learn | not yet learned)
  static const double pSlip = 0.08; // P(wrong | mastered)
  static const double pGuess = 0.20; // P(right | not mastered)

  void observe({required bool correct}) {
    final prior = pMastery;
    final double posterior;
    if (correct) {
      final num = prior * (1 - pSlip);
      posterior = num / (num + (1 - prior) * pGuess);
    } else {
      final num = prior * pSlip;
      posterior = num / (num + (1 - prior) * (1 - pGuess));
    }
    pMastery = posterior + (1 - posterior) * pTransit;
    pMastery = pMastery.clamp(0.0, 0.999);
  }

  bool get mastered => pMastery > 0.85;
}

class AppState extends ChangeNotifier {
  AppState(this._prefs);

  final SharedPreferences _prefs;

  static const _kStars = 'stars.v1';
  static const _kMastery = 'mastery.v1';
  static const _kLog = 'attempts.v1';
  static const _kAvatar = 'avatar.v1';
  static const _kLeftHanded = 'lefthanded.v1';
  static const _kSpent = 'spent.v1';
  static const _kLevel = 'level.v1';
  static const _kStrikes = 'strikes.v1';
  static const _kMusic = 'music.v1';

  Map<String, int> _lessonStars = {};
  Map<String, double> _mastery = {};
  List<AttemptEvent> _log = [];
  String? _avatar;
  bool _leftHanded = false;
  int _spentStars = 0;
  int _level = 0;
  int _aheadStrikes = 0;
  bool _musicOn = true;

  /// Loading must never be able to prevent the app from opening.
  ///
  /// Every stored value is decoded defensively: corrupt data, or data written
  /// by an older schema, degrades to "this part of the progress is lost"
  /// rather than throwing out of `main` and leaving a child staring at a blank
  /// screen with no way to recover short of reinstalling.
  static Future<AppState> load() async {
    final prefs = await SharedPreferences.getInstance();
    final s = AppState(prefs);

    s._lessonStars = _safely(() => _decodeInts(prefs.getString(_kStars)), {});
    s._mastery = _safely(() => _decodeDoubles(prefs.getString(_kMastery)), {});
    s._avatar = _safely(() => prefs.getString(_kAvatar), null);
    s._leftHanded = _safely(() => prefs.getBool(_kLeftHanded) ?? false, false);
    s._spentStars = _safely(() => prefs.getInt(_kSpent) ?? 0, 0);
    s._level = _safely(() => prefs.getInt(_kLevel) ?? 0, 0);
    s._aheadStrikes = _safely(() => prefs.getInt(_kStrikes) ?? 0, 0);
    s._musicOn = _safely(() => prefs.getBool(_kMusic) ?? true, true);
    s._log = _safely(() {
      final raw = prefs.getString(_kLog);
      if (raw == null) return <AttemptEvent>[];
      return [
        for (final e in jsonDecode(raw) as List)
          AttemptEvent.fromJson(e as Map<String, dynamic>),
      ];
    }, <AttemptEvent>[]);

    return s;
  }

  static T _safely<T>(T Function() read, T fallback) {
    try {
      return read();
    } catch (_) {
      return fallback;
    }
  }

  String? get avatar => _avatar;
  bool get leftHanded => _leftHanded;
  List<AttemptEvent> get log => List.unmodifiable(_log);
  /// Every star the child has ever been awarded. Never goes down — this is
  /// the achievement, and taking it away would be a punishment.
  int get earnedStars => _lessonStars.values.fold(0, (a, b) => a + b);

  /// Stars spent on exam entries.
  int get spentStars => _spentStars;

  /// What the child has left to spend. This is the number on the star rail:
  /// a wallet, not a trophy count, because it is what decides whether they
  /// can sit an exam.
  int get totalStars => earnedStars - _spentStars;

  /// Pay for something. Returns false — and takes nothing — if the child
  /// cannot afford it, so the caller never has to check twice.
  Future<bool> spendStars(int cost) async {
    if (cost <= 0) return true;
    if (totalStars < cost) return false;
    _spentStars += cost;
    await _prefs.setInt(_kSpent, _spentStars);
    notifyListeners();
    return true;
  }

  bool get musicOn => _musicOn;

  Future<void> setMusicOn(bool v) async {
    _musicOn = v;
    await _prefs.setBool(_kMusic, v);
    notifyListeners();
  }

  // ── promotion and fallback (§8) ──────────────────────────────────────
  //
  // A child who is ready for the next class should not have to finish every
  // last lesson of this one to prove it, so the first lesson of the chapter
  // above is always within reach. What stops that from becoming a child stuck
  // in content they cannot do is the strike count: three failed attempts up
  // there in a row and the door closes again until they pass something at
  // their own level. Falling back is quiet — nothing announces it, the node
  // simply stops being open.

  /// Which chapter the child is working at. Chapters are the classes here.
  int get level => _level;

  /// Consecutive failed attempts at above-level content.
  int get aheadStrikes => _aheadStrikes;

  /// How many failures in a row close the door.
  static const int strikesBeforeFallback = 3;

  /// Whether the child may currently reach into the chapter above.
  bool get canTryAhead => _aheadStrikes < strikesBeforeFallback;

  /// A lesson counts as passed at two stars. One star means "finished it" —
  /// which §10 always grants — so one star is not evidence of readiness.
  static bool passedAt(int stars) => stars >= 2;

  /// Record how a finished lesson bears on promotion.
  Future<void> noteLevelResult({
    required int chapterIndex,
    required int stars,
  }) async {
    final passed = passedAt(stars);
    if (chapterIndex > _level) {
      if (passed) {
        // Proved it. Move up, and forgive whatever came before.
        _level = chapterIndex;
        _aheadStrikes = 0;
      } else {
        _aheadStrikes++;
      }
    } else if (passed) {
      // Solid at their own level again — the door above reopens.
      _aheadStrikes = 0;
    }
    await _prefs.setInt(_kLevel, _level);
    await _prefs.setInt(_kStrikes, _aheadStrikes);
    notifyListeners();
  }

  int starsFor(String lessonId) => _lessonStars[lessonId] ?? 0;
  bool isComplete(String lessonId) => starsFor(lessonId) > 0;
  double masteryFor(String skill) => _mastery[skill] ?? 0.15;

  /// A lesson unlocks when the one before it has been completed. Index 0 is
  /// always open — a child must be able to start with no adult present.
  bool isUnlocked(List<String> orderedIds, int index) {
    if (index == 0) return true;
    return isComplete(orderedIds[index - 1]);
  }

  /// Sequential unlocking, plus the one door up into the class above.
  ///
  /// [doorIndex] is where that door leads — `Curriculum.promotionDoor`, which
  /// is the only thing that knows how chapters and exams are laid out. Pass
  /// -1 when there is nothing above, which is what the end of the journey
  /// looks like.
  bool isUnlockedWithPromotion(
    List<String> orderedIds,
    int index, {
    required int doorIndex,
  }) {
    if (isUnlocked(orderedIds, index)) return true;
    if (!canTryAhead) return false;
    return doorIndex >= 0 && index == doorIndex;
  }

  Future<void> setAvatar(String a) async {
    _avatar = a;
    await _prefs.setString(_kAvatar, a);
    notifyListeners();
  }

  Future<void> setLeftHanded(bool v) async {
    _leftHanded = v;
    await _prefs.setBool(_kLeftHanded, v);
    notifyListeners();
  }

  Future<void> recordAttempt({
    required String lessonId,
    required String activityId,
    required String skill,
    required ActivityOutcome outcome,
  }) async {
    final m = SkillMastery(skill, pMastery: masteryFor(skill))
      ..observe(correct: outcome.correct);
    _mastery[skill] = m.pMastery;

    final t = outcome.trace;
    _log.add(AttemptEvent(
      lessonId: lessonId,
      activityId: activityId,
      skill: skill,
      at: DateTime.now(),
      correct: outcome.correct,
      stars: outcome.stars,
      coverage: t?.coverage,
      meanDevMm: t?.meanDeviationMm,
      reversals: t?.reversals,
      lifts: t?.lifts,
    ));
    if (_log.length > 2000) _log = _log.sublist(_log.length - 2000);

    await _prefs.setString(_kMastery, jsonEncode(_mastery));
    await _prefs.setString(
      _kLog,
      jsonEncode([for (final e in _log) e.toJson()]),
    );
    notifyListeners();
  }

  /// Append a historical attempt. Tests only: `recordAttempt` always stamps
  /// "now", which makes questions about streaks and sittings untestable.
  @visibleForTesting
  void debugAppend(AttemptEvent e) {
    _log.add(e);
    notifyListeners();
  }

  Future<void> awardLesson(String lessonId, int stars) async {
    if (stars > starsFor(lessonId)) {
      _lessonStars[lessonId] = stars;
      await _prefs.setString(_kStars, jsonEncode(_lessonStars));
    }
    notifyListeners();
  }

  Future<void> resetProgress() async {
    _lessonStars = {};
    _mastery = {};
    _log = [];
    _spentStars = 0;
    _level = 0;
    _aheadStrikes = 0;
    await _prefs.remove(_kStars);
    await _prefs.remove(_kMastery);
    await _prefs.remove(_kLog);
    await _prefs.remove(_kSpent);
    await _prefs.remove(_kLevel);
    await _prefs.remove(_kStrikes);
    notifyListeners();
  }

  static Map<String, int> _decodeInts(String? s) {
    if (s == null) return {};
    return (jsonDecode(s) as Map<String, dynamic>)
        .map((k, v) => MapEntry(k, v as int));
  }

  static Map<String, double> _decodeDoubles(String? s) {
    if (s == null) return {};
    return (jsonDecode(s) as Map<String, dynamic>)
        .map((k, v) => MapEntry(k, (v as num).toDouble()));
  }
}

/// Minimal dependency injection — no package needed for one object.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope missing above this widget');
    return scope!.notifier!;
  }
}
