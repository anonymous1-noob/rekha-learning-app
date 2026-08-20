import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/exam_result.dart';
import '../theme.dart';

/// The end of an exam session: a score, feedback, and the whole paper.
///
/// A full screen rather than the reward sheet used everywhere else, because
/// this one has two readers. The child needs the medal and the stars and
/// needs them instantly. The parent needs to know what to do on Tuesday, and
/// "your child got 72%" does not tell them that — "some strokes went the
/// wrong way, four times" does.
///
/// Every line of feedback comes from the scorer's own five terms (§5), so
/// none of it is invented and all of it can be checked against the attempt
/// log. See [ExamResult].
class ExamResultScreen extends StatelessWidget {
  const ExamResultScreen({super.key, required this.result});

  final ExamResult result;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Hue.paper,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left: the bit the child looks at.
              SizedBox(
                width: 300,
                child: _Score(result: result),
              ),
              const SizedBox(width: 24),
              // Right: the bit the grown-up reads.
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(
                        result.verdict,
                        style: const TextStyle(
                          fontSize: 19,
                          height: 1.3,
                          fontWeight: FontWeight.w700,
                          color: Hue.ink,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (result.didWell.isNotEmpty)
                        _Notes(
                          title: 'What went well',
                          notes: result.didWell,
                          tone: Hue.mint,
                        ),
                      if (result.toPractise.isNotEmpty)
                        _Notes(
                          title: 'Worth practising',
                          notes: result.toPractise,
                          tone: Hue.sky,
                        ),
                      const SizedBox(height: 6),
                      _Paper(result: result),
                      const SizedBox(height: 16),
                      Center(
                        child: BigButton(
                          label: 'Back to the map',
                          icon: Icons.map_rounded,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Score extends StatelessWidget {
  const _Score({required this.result});

  final ExamResult result;

  @override
  Widget build(BuildContext context) {
    final passed = result.passed;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          passed ? '🏅' : result.lesson.icon,
          style: const TextStyle(fontSize: 54),
        ),
        const SizedBox(height: 2),
        Text(
          passed ? 'You passed!' : 'Good try!',
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: passed ? Hue.mint : Hue.ink,
          ),
        ),
        Text(
          result.lesson.title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, color: Hue.inkSoft),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: 172,
          height: 172,
          child: CustomPaint(
            painter: _DialPainter(
              fraction: result.scoreFraction,
              passed: passed,
              passMark: ExamResult.passMarkPercent / 100,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${result.score}%',
                    style: const TextStyle(
                      fontSize: 44,
                      fontWeight: FontWeight.w800,
                      color: Hue.ink,
                    ),
                  ),
                  Text(
                    '${result.starsEarned} of ${result.starsPossible} stars',
                    style: const TextStyle(fontSize: 13, color: Hue.inkSoft),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < 3; i++)
              Icon(
                Icons.star_rounded,
                size: 40,
                color: i < result.stars
                    ? Hue.marigold
                    : Hue.locked.withValues(alpha: 0.6),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${result.rightFirstTime} of ${result.questions} '
          'right first time',
          style: const TextStyle(fontSize: 14, color: Hue.inkSoft),
        ),
      ],
    );
  }
}

/// The score ring, with the pass mark notched onto it so a parent can see how
/// close it was without doing arithmetic.
class _DialPainter extends CustomPainter {
  _DialPainter({
    required this.fraction,
    required this.passed,
    required this.passMark,
  });

  final double fraction;
  final bool passed;
  final double passMark;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.width / 2 - 12;
    const start = -math.pi / 2;

    canvas.drawCircle(
      centre,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..color = Hue.road,
    );

    canvas.drawArc(
      Rect.fromCircle(center: centre, radius: radius),
      start,
      2 * math.pi * fraction,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.round
        ..color = passed ? Hue.mint : Hue.marigold,
    );

    // The pass mark.
    final a = start + 2 * math.pi * passMark;
    final inner = centre + Offset(math.cos(a), math.sin(a)) * (radius - 12);
    final outer = centre + Offset(math.cos(a), math.sin(a)) * (radius + 12);
    canvas.drawLine(
      inner,
      outer,
      Paint()
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = Hue.inkSoft.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(covariant _DialPainter old) =>
      old.fraction != fraction || old.passed != passed;
}

class _Notes extends StatelessWidget {
  const _Notes({required this.title, required this.notes, required this.tone});

  final String title;
  final List<ExamNote> notes;
  final Color tone;

  static IconData _icon(ExamTopic t) => switch (t) {
        ExamTopic.order => Icons.flag_rounded,
        ExamTopic.direction => Icons.turn_slight_right_rounded,
        ExamTopic.completion => Icons.done_all_rounded,
        ExamTopic.accuracy => Icons.straighten_rounded,
        ExamTopic.lifts => Icons.touch_app_rounded,
        ExamTopic.answers => Icons.help_center_rounded,
      };

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: Hue.inkSoft,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: 6),
        for (final n in notes)
          Padding(
            padding: const EdgeInsets.only(bottom: 7),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: tone.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(_icon(n.topic), size: 18, color: tone),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(
                      n.text,
                      style: const TextStyle(fontSize: 15, color: Hue.ink),
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
      ],
    );
  }
}

/// The paper itself, question by question, in the order they were asked.
class _Paper extends StatelessWidget {
  const _Paper({required this.result});

  final ExamResult result;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'THE PAPER'.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: Hue.inkSoft,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < result.answers.length; i++)
          _Question(index: i, answer: result.answers[i]),
      ],
    );
  }
}

class _Question extends StatelessWidget {
  const _Question({required this.index, required this.answer});

  final int index;
  final ExamAnswer answer;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Hue.road,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              '${index + 1}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Hue.ink,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              answer.prompt,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, color: Hue.inkSoft),
            ),
          ),
          const SizedBox(width: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var s = 0; s < 3; s++)
                Icon(
                  Icons.star_rounded,
                  size: 17,
                  color: s < answer.stars
                      ? Hue.marigold
                      : Hue.locked.withValues(alpha: 0.55),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
