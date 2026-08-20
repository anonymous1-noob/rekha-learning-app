import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/content.dart';
import '../models/progress.dart';
import '../theme.dart';
import 'lesson_screen.dart';
import 'parent_gate.dart';

/// The whole child-facing navigation: a winding path of lessons. No menus,
/// no settings, no store. The next unlocked lesson is always the one that
/// pulses (§12 — a map, a mascot, and a big button).
class MapScreen extends StatefulWidget {
  const MapScreen({super.key, required this.curriculum});

  final Curriculum curriculum;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final _scroll = ScrollController();

  static const _spacing = 190.0;
  static const _amplitude = 62.0;

  bool _didAutoScroll = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  int _nextIndex(AppState state) {
    final ids = widget.curriculum.ids;
    for (var i = 0; i < ids.length; i++) {
      if (!state.isComplete(ids[i])) return i;
    }
    return ids.length - 1;
  }

  /// With two chapters the path is far too long to hand a child at lesson one
  /// of chapter two and expect them to find it. Open on the next lesson.
  void _autoScrollTo(int index) {
    if (_didAutoScroll || !_scroll.hasClients) return;
    _didAutoScroll = true;
    final viewport = _scroll.position.viewportDimension;
    final target = index * _spacing + 62 - viewport / 2 + 40;
    _scroll.jumpTo(target.clamp(0.0, _scroll.position.maxScrollExtent));
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final lessons = widget.curriculum.lessons;
    final ids = widget.curriculum.ids;
    final next = _nextIndex(state);
    // Computed once per build rather than per node: it walks the chapter list.
    final door = widget.curriculum.promotionDoor(state.level);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _autoScrollTo(next);
    });

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Hue.skyTop, Hue.skyBottom],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              _TopBar(curriculum: widget.curriculum),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, c) {
                    final midY = c.maxHeight / 2 - 20;
                    final width = _spacing * lessons.length + 120;
                    return SingleChildScrollView(
                      controller: _scroll,
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 40),
                      child: SizedBox(
                        width: width,
                        height: c.maxHeight,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              child: CustomPaint(
                                painter: _PathPainter(
                                  count: lessons.length,
                                  spacing: _spacing,
                                  amplitude: _amplitude,
                                  midY: midY,
                                ),
                              ),
                            ),
                            for (final entry
                                in widget.curriculum.chapterStarts.entries)
                              Positioned(
                                // Nudged left of its first node, but never
                                // past the Stack's edge — at negative offsets
                                // the first chapter's label gets clipped.
                                left: math.max(0.0, entry.key * _spacing - 34),
                                top: 0,
                                bottom: 0,
                                child: _ChapterMarker(
                                  title: entry.value.title,
                                  // The very first chapter needs no divider —
                                  // there is nothing to divide it from.
                                  showRule: entry.key > 0,
                                ),
                              ),
                            for (var i = 0; i < lessons.length; i++)
                              Positioned(
                                left: i * _spacing,
                                top: midY + math.sin(i * 0.85) * _amplitude - 62,
                                child: _LessonNode(
                                  lesson: lessons[i],
                                  index: i,
                                  stars: state.starsFor(ids[i]),
                                  unlocked: state.isUnlockedWithPromotion(
                                    ids,
                                    i,
                                    doorIndex: door,
                                  ),
                                  affordable: !lessons[i].isExam ||
                                      state.totalStars >= lessons[i].cost,
                                  isNext: i == next,
                                  onTap: () => _open(lessons[i], i),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _open(Lesson lesson, int index) async {
    HapticFeedback.selectionClick();
    final state = AppScope.of(context);
    final chapter = widget.curriculum.chapterOf(index);

    var spent = 0;
    if (lesson.isExam) {
      // Ask before spending. Stars are the child's own, and a test entered by
      // a mis-aimed tap is a test they did not choose to sit.
      final go = await _confirmExam(lesson, state.totalStars);
      if (!go || !mounted) return;
      // Charge first. spendStars is the single place that checks the balance,
      // so an unaffordable exam can never open half-paid.
      if (!await state.spendStars(lesson.cost)) return;
      spent = lesson.cost;
    }

    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LessonScreen(
          lesson: lesson,
          chapterIndex: chapter,
          spent: spent,
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<bool> _confirmExam(Lesson lesson, int balance) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) => _ExamGate(lesson: lesson, balance: balance),
    );
    return ok ?? false;
  }
}

/// A chapter heading on the path. Not a menu — the child cannot jump to a
/// chapter, it simply names where they have arrived.
class _ChapterMarker extends StatelessWidget {
  const _ChapterMarker({required this.title, required this.showRule});

  final String title;
  final bool showRule;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: Hue.inkSoft,
            ),
          ),
        ),
        if (showRule)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 10, top: 6, bottom: 10),
              child: Container(
                width: 2,
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
          ),
      ],
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.curriculum});

  final Curriculum curriculum;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: Hue.coral, width: 3),
            ),
            alignment: Alignment.center,
            child: Text(state.avatar ?? '🐯',
                style: const TextStyle(fontSize: 28)),
          ),
          const SizedBox(width: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              children: [
                const Icon(Icons.star_rounded, color: Hue.marigold, size: 26),
                const SizedBox(width: 6),
                Text(
                  '${state.totalStars}',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Hue.ink,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          // The only door out of the child surface, behind a parental gate.
          IconButton(
            iconSize: 30,
            icon: const Icon(Icons.lock_outline_rounded, color: Hue.inkSoft),
            tooltip: 'Grown-ups',
            onPressed: () => showParentGate(context, curriculum),
          ),
        ],
      ),
    );
  }
}

class _PathPainter extends CustomPainter {
  _PathPainter({
    required this.count,
    required this.spacing,
    required this.amplitude,
    required this.midY,
  });

  final int count;
  final double spacing;
  final double amplitude;
  final double midY;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    for (var i = 0; i < count; i++) {
      final p = Offset(i * spacing + 62, midY + math.sin(i * 0.85) * amplitude);
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        final prev = Offset(
          (i - 1) * spacing + 62,
          midY + math.sin((i - 1) * 0.85) * amplitude,
        );
        final mid = (prev + p) / 2;
        path.cubicTo(mid.dx, prev.dy, mid.dx, p.dy, p.dx, p.dy);
      }
    }

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 22
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.55),
    );

    // Dashed centre line — the same visual language as the tracing guide.
    final dashed = Path();
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        dashed.addPath(
          m.extractPath(d, math.min(d + 6, m.length)),
          Offset.zero,
        );
        d += 22;
      }
    }
    canvas.drawPath(
      dashed,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = Hue.inkSoft.withValues(alpha: 0.35),
    );
  }

  @override
  bool shouldRepaint(covariant _PathPainter old) =>
      old.count != count || old.midY != midY;
}

class _LessonNode extends StatefulWidget {
  const _LessonNode({
    required this.lesson,
    required this.index,
    required this.stars,
    required this.unlocked,
    required this.affordable,
    required this.isNext,
    required this.onTap,
  });

  final Lesson lesson;
  final int index;
  final int stars;
  final bool unlocked;

  /// Exams cost stars (§8). A child who cannot pay yet sees the price rather
  /// than a padlock — the difference between "not yet" and "go and earn six
  /// more" matters, and only one of them is actionable.
  final bool affordable;
  final bool isNext;
  final VoidCallback onTap;

  @override
  State<_LessonNode> createState() => _LessonNodeState();
}

class _LessonNodeState extends State<_LessonNode>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final exam = widget.lesson.isExam;
    final color = exam
        ? Hue.marigold
        : Hue.nodeColors[widget.index % Hue.nodeColors.length];
    final done = widget.stars > 0;
    final open = widget.unlocked && widget.affordable;

    return SizedBox(
      width: 124,
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, child) {
          final s = widget.isNext ? 1 + 0.05 * _pulse.value : 1.0;
          return Transform.scale(scale: s, child: child);
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            GestureDetector(
              onTap: open ? widget.onTap : null,
              child: Container(
                width: 96,
                height: 96,
                decoration: BoxDecoration(
                  color: widget.unlocked ? Colors.white : Hue.locked,
                  // An exam is a medal on the path, not another bead.
                  shape: exam ? BoxShape.rectangle : BoxShape.circle,
                  borderRadius: exam ? BorderRadius.circular(26) : null,
                  border: Border.all(
                    color: widget.unlocked ? color : Hue.locked,
                    width: 6,
                  ),
                  boxShadow: open
                      ? [
                          BoxShadow(
                            color: color.withValues(alpha: 0.35),
                            blurRadius: 0,
                            offset: const Offset(0, 6),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: widget.unlocked
                    ? Text(widget.lesson.icon,
                        style: const TextStyle(fontSize: 42))
                    : const Icon(Icons.lock_rounded,
                        color: Colors.white, size: 34),
              ),
            ),
            if (exam && widget.unlocked) ...[
              const SizedBox(height: 4),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: widget.affordable ? Hue.marigold : Hue.locked,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.star_rounded,
                        size: 15, color: Colors.white),
                    const SizedBox(width: 3),
                    Text(
                      '${widget.lesson.cost}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 6),
            SizedBox(
              height: 22,
              child: done
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < 3; i++)
                          Icon(
                            Icons.star_rounded,
                            size: 20,
                            color: i < widget.stars
                                ? Hue.marigold
                                : Colors.white.withValues(alpha: 0.8),
                          ),
                      ],
                    )
                  : null,
            ),
            const SizedBox(height: 2),
            Text(
              widget.lesson.title,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                height: 1.15,
                fontWeight: FontWeight.w700,
                color: widget.unlocked ? Hue.ink : Hue.inkSoft,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The exam gate: what it costs, what you have, and a way out.
///
/// Not a parental gate — the child decides this one. It exists because stars
/// are spent here and nowhere else in the app, and a resource that can be
/// spent by accident is a resource the child will stop trusting. Both buttons
/// are safe: "Not now" costs nothing and the barrier dismisses.
class _ExamGate extends StatelessWidget {
  const _ExamGate({required this.lesson, required this.balance});

  final Lesson lesson;
  final int balance;

  @override
  Widget build(BuildContext context) {
    final after = balance - lesson.cost;
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 440,
          padding: const EdgeInsets.fromLTRB(30, 26, 30, 22),
          decoration: BoxDecoration(
            color: Hue.paper,
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: Hue.marigold, width: 6),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('🏅', style: TextStyle(fontSize: 54)),
              const SizedBox(height: 6),
              Text(
                lesson.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: Hue.ink,
                ),
              ),
              const SizedBox(height: 14),
              // Said in stars rather than words, because the child deciding
              // this cannot read the words.
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.star_rounded, size: 34, color: Hue.marigold),
                  const SizedBox(width: 8),
                  Text(
                    '${lesson.cost}',
                    style: const TextStyle(
                      fontSize: 34,
                      fontWeight: FontWeight.w800,
                      color: Hue.ink,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'You have $balance. After the test you will have $after.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15, color: Hue.inkSoft),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  BigButton(
                    label: 'Not now',
                    icon: Icons.close_rounded,
                    color: Hue.locked,
                    compact: true,
                    onTap: () => Navigator.of(context).pop(false),
                  ),
                  const SizedBox(width: 14),
                  BigButton(
                    label: 'Start the test',
                    icon: Icons.play_arrow_rounded,
                    color: Hue.mint,
                    onTap: () => Navigator.of(context).pop(true),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
