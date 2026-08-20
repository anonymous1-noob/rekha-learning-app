import 'dart:math' as math;
import 'dart:ui';

import 'geometry.dart';

/// Flutter's logical pixel is already a DPI-normalised unit: there are
/// ~38 logical pixels per centimetre (≈96.5 dpi) on every platform. So the
/// spec's "tolerance in millimetres, not pixels" is satisfied by this one
/// constant rather than by querying the display.
const double kLogicalPxPerMm = 3.7795;

/// Per-level difficulty band (§5). Tolerance loosens for younger children;
/// assist is how hard the rendered ink snaps to the true centreline.
class TraceBand {
  const TraceBand({
    required this.name,
    required this.toleranceMm,
    required this.assist,
    required this.minCoverage,
    required this.maxMeanDevMm,
  });

  final String name;
  final double toleranceMm;
  final double assist;
  final double minCoverage;
  final double maxMeanDevMm;

  static const nursery = TraceBand(
    name: 'Nursery',
    toleranceMm: 8.0,
    assist: 0.90,
    minCoverage: 0.70,
    maxMeanDevMm: 99, // deviation is not a gate at this age
  );
  static const lkg = TraceBand(
    name: 'LKG',
    toleranceMm: 6.0,
    assist: 0.80,
    minCoverage: 0.80,
    maxMeanDevMm: 99,
  );
  static const ukg = TraceBand(
    name: 'UKG',
    toleranceMm: 4.5,
    assist: 0.50,
    minCoverage: 0.85,
    maxMeanDevMm: 3.0,
  );
  static const classOne = TraceBand(
    name: 'Class 1+',
    toleranceMm: 3.0,
    assist: 0.20,
    minCoverage: 0.90,
    maxMeanDevMm: 1.5,
  );

  static TraceBand byId(String id) => switch (id) {
        'lkg' => lkg,
        'ukg' => ukg,
        'class1' => classOne,
        _ => nursery,
      };
}

/// The five scoring terms of §5, each independently reportable so the adaptive
/// engine can diagnose ("accurate but reverses direction") rather than just
/// pass/fail.
class TraceScore {
  const TraceScore({
    required this.coverage,
    required this.meanDeviationMm,
    required this.maxDeviationMm,
    required this.reversals,
    required this.lifts,
    required this.sequenceOk,
  });

  final double coverage;
  final double meanDeviationMm;
  final double maxDeviationMm;
  final int reversals;
  final int lifts;
  final bool sequenceOk;

  bool passes(TraceBand band) =>
      coverage >= band.minCoverage &&
      sequenceOk &&
      meanDeviationMm <= band.maxMeanDevMm;

  /// 0–3 stars. Deliberately generous at the bottom: finishing at all earns
  /// one star, because for a three-year-old completion *is* the achievement.
  int stars(TraceBand band) {
    if (!passes(band)) return 0;
    var s = 1;
    if (coverage >= math.min(0.95, band.minCoverage + 0.15) && lifts <= 2) s++;
    if (reversals == 0 && lifts == 0 && meanDeviationMm <= band.toleranceMm * 0.45) {
      s++;
    }
    return s.clamp(1, 3);
  }

  static const empty = TraceScore(
    coverage: 0,
    meanDeviationMm: 0,
    maxDeviationMm: 0,
    reversals: 0,
    lifts: 0,
    sequenceOk: true,
  );
}

/// Tracks one stroke in progress. Owns the monotonic arc-length cursor that
/// makes backwards tracing detectable.
class StrokeAttempt {
  StrokeAttempt(this.stroke, this.band, this.pxPerMm);

  final Stroke stroke;
  final TraceBand band;
  final double pxPerMm;

  /// Furthest sample index reached. Never decreases — that is the whole point.
  int cursor = 0;
  final List<double> _deviations = [];
  final List<Offset> raw = [];
  int reversals = 0;
  int lifts = 0;
  int _lastHapticCheckpoint = 0;

  /// Append-only ink. A Path is mutable and cheap to extend, so the rendered
  /// stroke is built once as the child draws instead of per frame.
  Path _ink = Path();
  bool _inkStarted = false;

  /// Whether the child has begun this stroke *at its start marker*.
  ///
  /// Until they do, pointer samples are ignored entirely: no ink, no cursor,
  /// no deviation. That is what makes the orange dot mean something. It is
  /// not a failure state (§5) — nothing is scored against the child for
  /// touching elsewhere, the stroke simply has not started yet.
  bool _started = false;

  double get tolerancePx => band.toleranceMm * pxPerMm;
  double get coverage =>
      stroke.points.length < 2 ? 0 : cursor / (stroke.points.length - 1);
  bool get complete => cursor >= stroke.points.length - 2;

  /// How far ahead a single pointer move may jump. Prevents a fast swipe from
  /// snapping to the far end of the stroke and "completing" it.
  static const int _lookAhead = 40;
  static const int _lookBehind = 30;

  /// Feed a pointer position. Returns true when a haptic checkpoint was
  /// crossed, so the caller can fire feedback without the engine importing
  /// platform services.
  bool addPoint(Offset p) {
    // The gate. A stroke begins where the teacher says it begins, so a
    // contact that lands mid-letter starts nothing. Generous — a whole
    // tolerance band and a half, because a four-year-old aims badly and the
    // dot is a target, not a keyhole.
    if (!_started) {
      if ((stroke.start - p).distance > tolerancePx * startGate) return false;
      _started = true;
    }

    raw.add(p);

    var bestIdx = -1;
    var bestDist = double.infinity;
    final end = math.min(stroke.points.length, cursor + _lookAhead);
    for (var i = cursor; i < end; i++) {
      final d = (stroke.points[i] - p).distance;
      if (d < bestDist) {
        bestDist = d;
        bestIdx = i;
      }
    }

    // Is the child closer to somewhere they have already been? That is a
    // direction regression, not progress.
    var behindDist = double.infinity;
    for (var i = math.max(0, cursor - _lookBehind); i < cursor; i++) {
      final d = (stroke.points[i] - p).distance;
      if (d < behindDist) behindDist = d;
    }
    if (behindDist < bestDist && behindDist < tolerancePx) {
      reversals++;
      return false;
    }

    if (bestIdx < 0 || bestDist > tolerancePx) return false;

    _deviations.add(bestDist / pxPerMm);
    if (bestIdx > cursor) cursor = bestIdx;

    final assisted = Offset.lerp(p, stroke.points[bestIdx], band.assist)!;
    if (_inkStarted) {
      _ink.lineTo(assisted.dx, assisted.dy);
    } else {
      _ink.moveTo(assisted.dx, assisted.dy);
      _inkStarted = true;
    }

    // Checkpoint every ~15% of the stroke, per §5.
    final checkpoint = (coverage * 7).floor();
    if (checkpoint > _lastHapticCheckpoint) {
      _lastHapticCheckpoint = checkpoint;
      return true;
    }
    return false;
  }

  /// Whether this attempt has ever accepted an in-tolerance point.
  ///
  /// A contact that has not engaged is not tracing anything — it is resting
  /// somewhere off the path. The canvas uses that to tell a fingertip from
  /// the heel of a hand without needing contact-area data.
  bool get engaged => _inkStarted;

  /// Whether the stroke has been legitimately begun at its start marker.
  bool get started => _started;

  /// How far from the start dot a first contact may land, in tolerance bands.
  static const double startGate = 1.6;

  /// Throw this stroke away and let the child draw it again (the undo button).
  ///
  /// Undo is not scored. A child who asks to start over has *not* made a
  /// mistake worth recording — §5 has no failure state, and a punishment for
  /// pressing undo would be exactly that. Lifts and reversals accumulated on
  /// the discarded attempt go with it.
  void reset() {
    cursor = 0;
    _deviations.clear();
    raw.clear();
    reversals = 0;
    lifts = 0;
    _lastHapticCheckpoint = 0;
    _ink = Path();
    _inkStarted = false;
    _started = false;
  }

  /// Has the child put anything on the page for this stroke yet?
  bool get hasProgress => _started || raw.isNotEmpty;

  void lift() {
    if (!complete) lifts++;
  }

  double get meanDeviationMm => _deviations.isEmpty
      ? 0
      : _deviations.reduce((a, b) => a + b) / _deviations.length;

  double get maxDeviationMm =>
      _deviations.isEmpty ? 0 : _deviations.reduce(math.max);

  /// Assisted ink (§5), accumulated as the child draws rather than recomputed
  /// each frame. Each accepted point is pulled toward its nearest point on the
  /// centreline by [TraceBand.assist]: at assist 0.9 a wobbling toddler scrawl
  /// renders as a clean letter, which is the entire motivation at that age.
  /// Assist decays with level until the child sees what they actually drew.
  ///
  /// Only in-tolerance points extend the ink, so drifting off the path stops
  /// the line rather than flinging it across the canvas.
  Path assistedInk() => _ink;
}

/// Aggregates stroke attempts into one activity score, enforcing stroke order.
class ActivityAttempt {
  ActivityAttempt(this.strokes, this.band, this.pxPerMm)
      : attempts = [
          for (final s in strokes) StrokeAttempt(s, band, pxPerMm),
        ];

  final List<Stroke> strokes;
  final TraceBand band;
  final double pxPerMm;
  final List<StrokeAttempt> attempts;

  int active = 0;
  bool sequenceOk = true;

  StrokeAttempt get current => attempts[active];
  bool get finished => active >= attempts.length;

  /// Advance to the next stroke. Called when the current one completes.
  void advance() {
    if (active < attempts.length) active++;
  }

  /// Rub out the last thing the child drew.
  ///
  /// Undo walks backwards: if the current stroke has ink on it, that stroke is
  /// discarded; if it is untouched, we step back and discard the stroke before
  /// it. So a child who has just finished the stem of a "b" and started the
  /// bowl badly presses once and redraws the bowl, not the whole letter.
  ///
  /// Returns false when there is nothing left to undo, so the button can be
  /// shown as unavailable rather than doing nothing when pressed.
  bool undo() {
    if (finished) active = attempts.length - 1;
    if (!current.hasProgress && active > 0) active--;
    if (!current.hasProgress) return false;
    current.reset();
    // An out-of-order start belongs to the drawing that was just discarded.
    sequenceOk = attempts.every((a) => !a.hasProgress) ? true : sequenceOk;
    return true;
  }

  /// Whether the undo button has anything to act on.
  bool get canUndo => attempts.any((a) => a.hasProgress);

  /// A pointer-down far from the active stroke's start but near a *later*
  /// stroke means the child is drawing out of order (crossbar of A first).
  /// We do not reject it — we record it and keep the guide on the right one.
  void noteOutOfOrderStart(Offset p) {
    for (var i = active + 1; i < attempts.length; i++) {
      if ((attempts[i].stroke.start - p).distance < attempts[i].tolerancePx * 1.5) {
        sequenceOk = false;
        return;
      }
    }
  }

  TraceScore score() {
    final done = attempts.take(math.max(active, 1)).toList();
    final cov = attempts.isEmpty
        ? 0.0
        : attempts.map((a) => a.coverage).reduce((a, b) => a + b) /
            attempts.length;
    final devs = done.where((a) => a.meanDeviationMm > 0).toList();
    return TraceScore(
      coverage: cov,
      meanDeviationMm: devs.isEmpty
          ? 0
          : devs.map((a) => a.meanDeviationMm).reduce((a, b) => a + b) /
              devs.length,
      maxDeviationMm: devs.isEmpty
          ? 0
          : devs.map((a) => a.maxDeviationMm).reduce(math.max),
      reversals: attempts.fold(0, (s, a) => s + a.reversals),
      lifts: attempts.fold(0, (s, a) => s + a.lifts),
      sequenceOk: sequenceOk,
    );
  }
}
