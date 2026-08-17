import 'dart:math' as math;
import 'dart:ui';

/// Design space every authored path lives in. Content is authored once at this
/// resolution and scaled to whatever canvas it lands on, so a tolerance
/// expressed in millimetres means the same thing on a phone and a tablet.
const Size kDesignSpace = Size(1000, 600);

/// How the authored design space maps onto a real canvas.
///
/// Pure, so the same math the canvas paints with is the math a test can
/// compute expected touch coordinates from.
class TraceLayout {
  const TraceLayout(this.scale, this.origin);

  final double scale;
  final Offset origin;

  static TraceLayout fit(Size size, {required bool leftHanded}) {
    final scale = math.min(
      size.width / kDesignSpace.width,
      size.height / kDesignSpace.height,
    );
    final drawnW = kDesignSpace.width * scale;
    final drawnH = kDesignSpace.height * scale;

    // Shift the glyph away from the tracing hand so the child's own wrist
    // doesn't cover what they are copying (§5, left-handed mode).
    final slack = (size.width - drawnW) / 2;
    final bias = (slack * 0.55).clamp(0.0, 28.0);

    return TraceLayout(
      scale,
      Offset(
        slack + (leftHanded ? bias : -bias),
        (size.height - drawnH) / 2,
      ),
    );
  }

  Stroke apply(Stroke s) => s.scaled(scale, scale, origin);
}

/// A stroke resampled to evenly-spaced points along its arc length.
///
/// Even spacing is what makes the scorer cheap: index into [points] *is* the
/// normalised arc-length parameter `t`, so "did the child move forward along
/// the stroke" is an integer comparison rather than a projection.
class Stroke {
  Stroke(this.points, this.length);

  final List<Offset> points;
  final double length;

  Offset get start => points.first;
  Offset get end => points.last;

  /// Direction of travel at the start, used to aim the "go this way" arrow.
  double get startAngle {
    final a = points.first;
    final b = points[math.min(6, points.length - 1)];
    return math.atan2(b.dy - a.dy, b.dx - a.dx);
  }

  /// Parse an SVG-ish path (absolute M / L / C / Q / Z) and resample it.
  static Stroke parse(String d, {double spacing = 3.0}) {
    final flat = _flatten(d);
    return _resample(flat, spacing);
  }

  Stroke scaled(double sx, double sy, Offset origin) {
    final pts = [
      for (final p in points) Offset(origin.dx + p.dx * sx, origin.dy + p.dy * sy),
    ];
    double len = 0;
    for (var i = 1; i < pts.length; i++) {
      len += (pts[i] - pts[i - 1]).distance;
    }
    return Stroke(pts, len);
  }

  Path? _path;
  Path? _dashed;

  /// Built once and reused. A stroke is immutable, so rebuilding its Path on
  /// every frame is pure waste — and dashing in particular (computeMetrics +
  /// extractPath per segment) is expensive enough to drop frames on the
  /// low-end devices this has to run on.
  Path toPath() {
    if (_path != null) return _path!;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    return _path = path;
  }

  /// The dashed centre line shown inside the guide channel.
  Path dashedPath({double on = 4, double off = 20}) {
    if (_dashed != null) return _dashed!;
    final out = Path();
    for (final metric in toPath().computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        out.addPath(metric.extractPath(d, math.min(d + on, metric.length)),
            Offset.zero);
        d += on + off;
      }
    }
    return _dashed = out;
  }

  /// Path covering only points [0, upTo] — used to draw partial ink.
  Path toPartialPath(int upTo) {
    final n = upTo.clamp(0, points.length - 1);
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i <= n; i++) {
      path.lineTo(points[i].dx, points[i].dy);
    }
    return path;
  }
}

// ── path parsing ─────────────────────────────────────────────────────────

List<Offset> _flatten(String d) {
  final tokens = RegExp(r'[MLCQZmlcqz]|-?\d*\.?\d+')
      .allMatches(d)
      .map((m) => m.group(0)!)
      .toList();

  final out = <Offset>[];
  var cursor = Offset.zero;
  Offset? subpathStart;
  var i = 0;
  var cmd = 'M';

  double num_() => double.parse(tokens[i++]);

  while (i < tokens.length) {
    final t = tokens[i];
    if (RegExp(r'[A-Za-z]').hasMatch(t)) {
      cmd = t.toUpperCase();
      i++;
      if (cmd == 'Z') {
        if (subpathStart != null) {
          _line(out, cursor, subpathStart);
          cursor = subpathStart;
        }
        continue;
      }
    }
    switch (cmd) {
      case 'M':
        cursor = Offset(num_(), num_());
        subpathStart = cursor;
        out.add(cursor);
        // A repeated coordinate pair after M is an implicit L.
        cmd = 'L';
      case 'L':
        final p = Offset(num_(), num_());
        _line(out, cursor, p);
        cursor = p;
      case 'C':
        final c1 = Offset(num_(), num_());
        final c2 = Offset(num_(), num_());
        final p = Offset(num_(), num_());
        _cubic(out, cursor, c1, c2, p);
        cursor = p;
      case 'Q':
        final c = Offset(num_(), num_());
        final p = Offset(num_(), num_());
        // Elevate the quadratic to a cubic so there is one flattener.
        final c1 = cursor + (c - cursor) * (2 / 3);
        final c2 = p + (c - p) * (2 / 3);
        _cubic(out, cursor, c1, c2, p);
        cursor = p;
      default:
        i++; // unknown command — skip the token rather than loop forever
    }
  }
  return out;
}

void _line(List<Offset> out, Offset a, Offset b) {
  const steps = 12;
  for (var s = 1; s <= steps; s++) {
    out.add(Offset.lerp(a, b, s / steps)!);
  }
}

void _cubic(List<Offset> out, Offset p0, Offset p1, Offset p2, Offset p3) {
  const steps = 48;
  for (var s = 1; s <= steps; s++) {
    final t = s / steps;
    final u = 1 - t;
    final x = u * u * u * p0.dx +
        3 * u * u * t * p1.dx +
        3 * u * t * t * p2.dx +
        t * t * t * p3.dx;
    final y = u * u * u * p0.dy +
        3 * u * u * t * p1.dy +
        3 * u * t * t * p2.dy +
        t * t * t * p3.dy;
    out.add(Offset(x, y));
  }
}

/// Walk the flattened polyline and emit points at fixed arc-length intervals.
Stroke _resample(List<Offset> flat, double spacing) {
  if (flat.length < 2) {
    return Stroke(flat.isEmpty ? [Offset.zero] : flat, 0);
  }

  var total = 0.0;
  for (var i = 1; i < flat.length; i++) {
    total += (flat[i] - flat[i - 1]).distance;
  }

  final out = <Offset>[flat.first];
  var carried = 0.0;

  for (var i = 1; i < flat.length; i++) {
    final a = flat[i - 1];
    final b = flat[i];
    var segLen = (b - a).distance;
    if (segLen <= 0) continue;

    var offset = spacing - carried;
    while (offset <= segLen) {
      out.add(Offset.lerp(a, b, offset / segLen)!);
      offset += spacing;
    }
    carried = segLen - (offset - spacing);
  }

  if ((out.last - flat.last).distance > 0.01) out.add(flat.last);
  return Stroke(out, total);
}
