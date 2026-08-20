import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/geometry.dart';
import '../models/content.dart';
import '../models/progress.dart';
import '../theme.dart';

/// The colouring surface (§7).
///
/// Pick a crayon, tap a shape, the shape fills. That is the whole interaction,
/// and it is deliberately the whole interaction: it is the one place in the
/// app where the child is not being measured, so there is nothing here to get
/// wrong. Tapping a filled shape recolours it — changing your mind is not an
/// error either.
///
/// The activity completes when every region has been coloured *and* the child
/// has stopped for a moment. The pause matters: finishing the instant the last
/// gap is filled would snatch the picture away exactly when they want to look
/// at it, and would stop a child who fills everything and then goes back to
/// redo the roof.
class ColourView extends StatefulWidget {
  const ColourView({
    super.key,
    required this.body,
    required this.onFinished,
    this.settle = const Duration(milliseconds: 1800),
  });

  final ColourBody body;
  final void Function(ActivityOutcome outcome) onFinished;

  /// How long the child must stop for before the picture counts as finished.
  final Duration settle;

  @override
  State<ColourView> createState() => ColourViewState();
}

class ColourViewState extends State<ColourView> {
  /// Fill colour per region, null until the child colours it.
  late List<int?> _fills = List.filled(widget.body.regions.length, null);
  int _crayon = 0;
  bool _done = false;
  Timer? _settle;

  Size _lastSize = Size.zero;
  List<Stroke> _scaled = const [];

  @visibleForTesting
  List<int?> get debugFills => List.unmodifiable(_fills);

  @visibleForTesting
  int get debugCrayon => _crayon;

  @override
  void didUpdateWidget(ColourView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.body != widget.body) {
      _fills = List.filled(widget.body.regions.length, null);
      _done = false;
      _lastSize = Size.zero;
      _settle?.cancel();
    }
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  void _rescale(Size size) {
    if (size == _lastSize) return;
    _lastSize = size;
    // leftHanded is false on purpose: there is no guide to copy here, so
    // shifting the picture away from the drawing hand would only make the
    // targets smaller for no gain.
    final layout = TraceLayout.fit(size, leftHanded: false);
    _scaled = [for (final r in widget.body.regions) layout.apply(r)];
  }

  /// Topmost region containing the point, or null.
  ///
  /// Walked back to front, because regions are authored back to front: the
  /// door is inside the wall, and the child who taps the door means the door.
  int? _hitTest(Offset p) {
    for (var i = _scaled.length - 1; i >= 0; i--) {
      if (_contains(_scaled[i].points, p)) return i;
    }
    return null;
  }

  /// Even-odd point-in-polygon over the resampled outline.
  static bool _contains(List<Offset> poly, Offset p) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final a = poly[i], b = poly[j];
      if ((a.dy > p.dy) != (b.dy > p.dy) &&
          p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
        inside = !inside;
      }
    }
    return inside;
  }

  void _tap(Offset p) {
    if (_done) return;
    final hit = _hitTest(p);
    if (hit == null) return;
    HapticFeedback.selectionClick();
    // A fresh list rather than an in-place write: the painter decides whether
    // to repaint by identity, and mutating the list it already holds would
    // leave the fill invisible until something else forced a frame.
    setState(() => _fills = List.of(_fills)..[hit] = widget.body.palette[_crayon]);
    _armSettle();
  }

  /// Restarted on every tap, so a child still working is never interrupted.
  void _armSettle() {
    _settle?.cancel();
    if (_fills.any((f) => f == null)) return;
    _settle = Timer(widget.settle, _finish);
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    HapticFeedback.heavyImpact();
    // Three stars, always. Judging a child's choice of colour would be
    // inventing the failure state this activity exists to not have.
    widget.onFinished(
      const ActivityOutcome.answered(correct: true, stars: 3),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = Size(constraints.maxWidth, constraints.maxHeight);
              if (size != _lastSize) _rescale(size);
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) => _tap(d.localPosition),
                child: CustomPaint(
                  size: size,
                  painter: _ColourPainter(regions: _scaled, fills: _fills),
                ),
              );
            },
          ),
        ),
        _Crayons(
          palette: widget.body.palette,
          selected: _crayon,
          onPick: (i) {
            HapticFeedback.selectionClick();
            setState(() => _crayon = i);
          },
        ),
      ],
    );
  }
}

/// The crayon box. Big circular targets in one row — children aim badly, and
/// a colour they cannot hit is a colour they do not have.
class _Crayons extends StatelessWidget {
  const _Crayons({
    required this.palette,
    required this.selected,
    required this.onPick,
  });

  final List<int> palette;
  final int selected;
  final ValueChanged<int> onPick;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < palette.length; i++)
            GestureDetector(
              onTap: () => onPick(i),
              behavior: HitTestBehavior.opaque,
              child: Semantics(
                button: true,
                selected: i == selected,
                label: 'Crayon ${i + 1}',
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutBack,
                  margin: const EdgeInsets.symmetric(horizontal: 7),
                  width: i == selected ? 58 : 46,
                  height: i == selected ? 58 : 46,
                  decoration: BoxDecoration(
                    color: Color(palette[i]),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: i == selected ? Hue.ink : Colors.white,
                      width: i == selected ? 5 : 3,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ColourPainter extends CustomPainter {
  _ColourPainter({required this.regions, required this.fills});

  final List<Stroke> regions;
  final List<int?> fills;

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < regions.length; i++) {
      final path = regions[i].toPath();
      final fill = i < fills.length ? fills[i] : null;
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.fill
          // Unfilled shapes are paper white rather than transparent, so a
          // region on top of another still reads as its own shape to colour.
          ..color = fill == null ? Colors.white : Color(fill),
      );
    }
    // Outlines last, over every fill, so the picture stays line art rather
    // than turning into a heap of coloured blobs.
    for (final r in regions) {
      canvas.drawPath(
        r.toPath(),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeJoin = StrokeJoin.round
          ..color = Hue.ink,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ColourPainter old) =>
      old.regions != regions || !identical(old.fills, fills);
}
