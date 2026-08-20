import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/geometry.dart';
import '../engine/trace_scorer.dart';
import '../models/content.dart';
import '../models/progress.dart';
import '../theme.dart';

/// The tracing surface. Everything here follows §5 of the spec:
/// tolerance in millimetres, assisted ink, ghost demonstration, haptic
/// checkpoints, and — critically — no failure state. Drifting off the path
/// never fails an attempt; the guide pulses and the demo replays.
class TraceCanvas extends StatefulWidget {
  const TraceCanvas({
    super.key,
    required this.activity,
    required this.band,
    required this.leftHanded,
    required this.onFinished,
    this.replaySignal,
    this.undoSignal,
    this.onCanUndoChanged,
    this.showDemo = true,
  });

  final Activity activity;
  final TraceBand band;
  final bool leftHanded;
  /// Reported the same way every engine reports (§7), so the lesson
  /// runner never has to know which one ran.
  final void Function(ActivityOutcome outcome) onFinished;

  /// Bumped by the "Show me" button to replay the demonstration. A signal
  /// rather than a GlobalKey, because the canvas is intentionally rebuilt
  /// from scratch for each activity.
  final ValueListenable<int>? replaySignal;

  /// Bumped by the "Rub out" button. Same signal pattern as [replaySignal].
  final ValueListenable<int>? undoSignal;

  /// Fired when there is, or is no longer, something to rub out — so the
  /// button can be dimmed rather than sitting there doing nothing.
  final void Function(bool canUndo)? onCanUndoChanged;

  /// Whether the ghost hand demonstrates the stroke.
  ///
  /// True everywhere except an exam (§8). Showing a child the answer is the
  /// right call in a lesson and a meaningless one in a test — but note what
  /// stays switched on either way: the start marker, the undo button, and the
  /// absence of any failure state. An exam here is measured, not harsh.
  final bool showDemo;

  @override
  State<TraceCanvas> createState() => TraceCanvasState();
}

class TraceCanvasState extends State<TraceCanvas>
    with TickerProviderStateMixin {
  late AnimationController _demo;
  late AnimationController _pulse;

  Size _lastSize = Size.zero;
  List<Stroke> _scaled = const [];
  ActivityAttempt? _attempt;
  bool _drawing = false;
  bool _finished = false;
  Timer? _settle;

  /// The live attempt, so tests can inspect what a given contact actually did
  /// to the trace rather than inferring it from what was painted.
  @visibleForTesting
  ActivityAttempt? get debugAttempt => _attempt;

  @override
  void initState() {
    super.initState();
    _demo = AnimationController(vsync: this, duration: const Duration(seconds: 2))
      ..addListener(_repaint);
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
    _pulse.addListener(_repaint);
    widget.replaySignal?.addListener(replay);
    widget.undoSignal?.addListener(undo);
  }

  /// Last value pushed to [TraceCanvas.onCanUndoChanged], so the callback
  /// fires on genuine transitions rather than every pointer sample.
  bool _reportedCanUndo = false;

  void _reportCanUndo() {
    final v = _attempt?.canUndo ?? false;
    if (v == _reportedCanUndo) return;
    _reportedCanUndo = v;
    widget.onCanUndoChanged?.call(v);
  }

  void _repaint() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(TraceCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.replaySignal != widget.replaySignal) {
      oldWidget.replaySignal?.removeListener(replay);
      widget.replaySignal?.addListener(replay);
    }
    if (oldWidget.undoSignal != widget.undoSignal) {
      oldWidget.undoSignal?.removeListener(undo);
      widget.undoSignal?.addListener(undo);
    }
    if (oldWidget.activity.id != widget.activity.id) {
      _finished = false;
      _lastSize = Size.zero; // force a rebuild of the scaled geometry
    }
  }

  @override
  void dispose() {
    _settle?.cancel();
    widget.replaySignal?.removeListener(replay);
    widget.undoSignal?.removeListener(undo);
    _demo.dispose();
    _pulse.dispose();
    super.dispose();
  }

  /// Rebuild the scaled geometry for a new canvas size.
  ///
  /// This runs inside LayoutBuilder's build, so it must stay pure: starting
  /// the demo animation here would notify listeners and call setState during
  /// build, which the framework forbids. The demo is scheduled for after the
  /// frame instead.
  void _rescale(Size size) {
    if (size == _lastSize) return;
    _lastSize = size;

    final layout = TraceLayout.fit(size, leftHanded: widget.leftHanded);
    _scaled = [for (final s in widget.activity.strokes) layout.apply(s)];
    _attempt = ActivityAttempt(_scaled, widget.band, kLogicalPxPerMm);
    // The old attempt's contact means nothing to the new one.
    _activePointer = null;
    _drawing = false;
    _reportedCanUndo = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onCanUndoChanged?.call(false);
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _playDemo();
    });
  }

  void _playDemo() {
    final a = _attempt;
    if (a == null || a.finished || !widget.showDemo) return;
    final len = a.current.stroke.length;
    _demo
      ..duration = Duration(
        milliseconds: (len * 3.2).clamp(900, 3200).toInt(),
      )
      ..forward(from: 0);
  }

  /// Exactly one contact draws (§5 palm rejection).
  ///
  /// Children aged three to five rest a hand on the glass. Every contact used
  /// to be fed into the same stroke, so palm and fingertip positions
  /// interleaved into one line, and lifting *either* ended the stroke
  /// mid-letter. The surface now picks one contact and ignores the rest.
  int? _activePointer;

  void _onPointerDown(PointerDownEvent e) {
    final a = _attempt;
    if (a == null || a.finished || _finished) return;

    if (_activePointer != null) {
      // Something is already down. Hand over only if it never engaged the
      // guide — that is the palm-first case, where the heel of the hand
      // lands before the fingertip does. Once a contact is genuinely
      // tracing, nothing can steal the stroke from it.
      if (a.current.engaged) return;
      _drawing = false;
    }

    _activePointer = e.pointer;
    _onDown(e.localPosition);
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (e.pointer != _activePointer) return;
    _onMove(e.localPosition);
  }

  void _onPointerEnd(PointerEvent e) {
    // A resting palm lifting is not a pen lift, and must not end the stroke
    // or count against the child's score.
    if (e.pointer != _activePointer) return;
    _activePointer = null;
    _onUp();
  }

  void _onDown(Offset p) {
    final a = _attempt;
    if (a == null || a.finished || _finished) return;
    _demo.stop();
    a.noteOutOfOrderStart(p);
    _drawing = true;
    a.current.addPoint(p);
    // Touched somewhere that is not the start of this stroke. Nothing is
    // scored against them for it (§5) — they are simply shown, again, where
    // the stroke begins.
    if (!a.current.started) _playDemo();
    _reportCanUndo();
    setState(() {});
  }

  void _onMove(Offset p) {
    final a = _attempt;
    if (!_drawing || a == null || a.finished) return;
    final checkpoint = a.current.addPoint(p);
    if (checkpoint) HapticFeedback.selectionClick();
    _reportCanUndo();

    if (a.current.complete) {
      HapticFeedback.mediumImpact();
      a.advance();
      _drawing = false;
      if (a.finished) {
        _finish();
      } else {
        _playDemo();
      }
    }
    setState(() {});
  }

  void _onUp() {
    final a = _attempt;
    if (!_drawing || a == null) return;
    _drawing = false;
    if (!a.finished) {
      a.current.lift();
      // No failure state. The demo simply replays from where they are.
      _playDemo();
    }
    setState(() {});
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    HapticFeedback.heavyImpact();
    final score = _attempt!.score();
    // Let the last frame of ink paint before the reward sheet arrives.
    // A cancellable Timer, not Future.delayed: a child who taps back within
    // this window would otherwise leave the callback dangling on a dead tree.
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 420), () {
      if (mounted) {
        widget.onFinished(ActivityOutcome.traced(score, widget.band));
      }
    });
  }

  void replay() => _playDemo();

  /// Rub out the last stroke and let the child draw it again.
  ///
  /// Deliberately silent about *why* — there is no "that was wrong" anywhere
  /// in the child surface. The ink disappears, the ghost shows the shape
  /// again, and they go.
  void undo() {
    final a = _attempt;
    if (a == null || _finished) return;
    if (!a.undo()) return;
    HapticFeedback.mediumImpact();
    _drawing = false;
    _activePointer = null;
    _reportCanUndo();
    _playDemo();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (size != _lastSize) _rescale(size);

        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerEnd,
          onPointerCancel: _onPointerEnd,
          child: CustomPaint(
            size: size,
            painter: _TracePainter(
              attempt: _attempt,
              demo: _demo.isAnimating ? _demo.value : null,
              pulse: _pulse.value,
            ),
          ),
        );
      },
    );
  }
}

class _TracePainter extends CustomPainter {
  _TracePainter({
    required this.attempt,
    required this.demo,
    required this.pulse,
  });

  final ActivityAttempt? attempt;
  final double? demo;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final a = attempt;
    if (a == null) return;

    for (var i = 0; i < a.attempts.length; i++) {
      final sa = a.attempts[i];
      final isActive = i == a.active;
      final isDone = i < a.active;

      _paintRoad(canvas, sa, active: isActive, done: isDone);
    }

    // Ink last, so it sits on top of every road.
    for (var i = 0; i < a.attempts.length; i++) {
      _paintInk(canvas, a.attempts[i], done: i < a.active);
    }

    if (!a.finished) {
      _paintStartMarker(canvas, a.current);
      if (demo != null) _paintGhost(canvas, a.current, demo!);
    }
  }

  void _paintRoad(Canvas canvas, StrokeAttempt sa,
      {required bool active, required bool done}) {
    final path = sa.stroke.toPath();
    final width = sa.tolerancePx * 2;

    // The pale channel the child stays inside. Its width *is* the tolerance,
    // so what looks traceable and what scores as traceable are the same thing.
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = done
            ? Hue.mint.withValues(alpha: 0.16)
            : active
                ? Hue.road.withValues(alpha: 0.9 + 0.1 * pulse)
                : Hue.road.withValues(alpha: 0.4),
    );

    if (!done) {
      canvas.drawPath(
        sa.stroke.dashedPath(),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..color = (active ? Hue.inkSoft : Hue.inkSoft.withValues(alpha: 0.35)),
      );
    }
  }

  void _paintInk(Canvas canvas, StrokeAttempt sa, {required bool done}) {
    if (sa.raw.isEmpty) return;
    // Completed strokes render as the clean centreline; in-progress strokes
    // render the assisted version of what the child actually drew.
    final path = done ? sa.stroke.toPath() : sa.assistedInk();
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 15
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = done ? Hue.mint : Hue.coral,
    );
  }

  void _paintStartMarker(Canvas canvas, StrokeAttempt sa) {
    // Show the dot until the stroke is genuinely under way.
    //
    // This used to hide at `cursor > 3` — three samples, about nine design
    // pixels. A child who rested a fingertip on the dot and paused, or wobbled
    // once before setting off, watched the target vanish while they were still
    // looking for it. Worse, a stroke abandoned early kept the marker hidden
    // for good. Now it is tied to real progress along the stroke, and to
    // whether the child has actually started at all.
    if (sa.started && sa.coverage > 0.12) return;
    final p = sa.stroke.start;
    final r = 16 + 6 * pulse;

    canvas.drawCircle(
      p,
      r + 8,
      Paint()..color = Hue.marigold.withValues(alpha: 0.22 * (1 - pulse * 0.5)),
    );
    canvas.drawCircle(p, 15, Paint()..color = Hue.marigold);
    canvas.drawCircle(
      p,
      15,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white,
    );

    // A small arrow showing which way to go — direction matters to the scorer,
    // so it has to be visible to the child.
    final angle = sa.stroke.startAngle;
    final tip = p + Offset(math.cos(angle), math.sin(angle)) * 34;
    final left = tip +
        Offset(math.cos(angle + 2.6), math.sin(angle + 2.6)) * 12;
    final right = tip +
        Offset(math.cos(angle - 2.6), math.sin(angle - 2.6)) * 12;
    final arrow = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(left.dx, left.dy)
      ..lineTo(right.dx, right.dy)
      ..close();
    canvas.drawPath(arrow, Paint()..color = Hue.marigold);
  }

  void _paintGhost(Canvas canvas, StrokeAttempt sa, double t) {
    final pts = sa.stroke.points;
    final i = (t * (pts.length - 1)).clamp(0, pts.length - 1).toInt();
    final p = pts[i];

    canvas.drawCircle(p, 26, Paint()..color = Hue.sky.withValues(alpha: 0.18));
    canvas.drawCircle(p, 13, Paint()..color = Hue.sky);
    canvas.drawCircle(
      p,
      13,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white,
    );

    // Faint trail behind the ghost so the shape reads as a whole, not a dot.
    canvas.drawPath(
      sa.stroke.toPartialPath(i),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 8
        ..strokeCap = StrokeCap.round
        ..color = Hue.sky.withValues(alpha: 0.32),
    );
  }

  @override
  bool shouldRepaint(covariant _TracePainter old) =>
      old.attempt != attempt || old.demo != demo || old.pulse != pulse;
}
