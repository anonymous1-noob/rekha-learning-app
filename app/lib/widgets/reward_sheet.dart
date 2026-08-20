import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/content.dart';
import '../theme.dart';

/// What the child sees when a lesson ends.
///
/// Stars land one at a time with a beat between them. There is no "you got 1
/// of 3" framing anywhere for an ordinary lesson — a lesson finished is a
/// lesson won (§10) — and the per-activity strip underneath is a record of
/// what they did, not a mark out of anything.
///
/// An exam (§8) is the one place a result is stated, because a test the child
/// cannot pass or fail is not a test and the parent paid stars for it. Even
/// there the wording is "keep practising", never "failed": §2's no-failure
/// rule governs the language, not just the scoring.
Future<void> showRewardSheet(
  BuildContext context, {
  required int stars,
  required Lesson lesson,
  List<int> activityStars = const [],
  int totalStars = 0,
  int spent = 0,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, _, _) => _RewardSheet(
      stars: stars,
      lesson: lesson,
      activityStars: activityStars,
      totalStars: totalStars,
      spent: spent,
    ),
    transitionBuilder: (_, anim, _, child) => FadeTransition(
      opacity: anim,
      child: ScaleTransition(
        scale: Tween(begin: 0.86, end: 1.0).animate(
          CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        ),
        child: child,
      ),
    ),
  );
}

class _RewardSheet extends StatefulWidget {
  const _RewardSheet({
    required this.stars,
    required this.lesson,
    required this.activityStars,
    required this.totalStars,
    required this.spent,
  });

  final int stars;
  final Lesson lesson;
  final List<int> activityStars;
  final int totalStars;
  final int spent;

  @override
  State<_RewardSheet> createState() => _RewardSheetState();
}

class _RewardSheetState extends State<_RewardSheet> {
  int _shown = 0;
  Timer? _cascade;

  @override
  void initState() {
    super.initState();
    // One cancellable timer rather than a chain of awaited delays, so
    // dismissing the sheet early can't leave callbacks pending.
    _cascade = Timer.periodic(const Duration(milliseconds: 420), (t) {
      if (!mounted || _shown >= widget.stars) {
        t.cancel();
        return;
      }
      HapticFeedback.mediumImpact();
      setState(() => _shown++);
      if (_shown >= widget.stars) t.cancel();
    });
  }

  @override
  void dispose() {
    _cascade?.cancel();
    super.dispose();
  }

  bool get _isExam => widget.lesson.isExam;

  /// An exam is passed at two stars, the same bar the promotion rule uses.
  bool get _passed => widget.stars >= 2;

  String get _headline {
    if (!_isExam) return 'You did it!';
    return _passed ? 'You passed!' : 'Good try!';
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: Colors.transparent,
        child: SingleChildScrollView(
          child: Container(
            width: 480,
            padding: const EdgeInsets.fromLTRB(30, 24, 30, 22),
            decoration: BoxDecoration(
              color: Hue.paper,
              borderRadius: BorderRadius.circular(34),
              border: Border.all(
                color: _isExam && _passed ? Hue.mint : Hue.marigold,
                width: 6,
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _isExam && _passed ? '🏅' : widget.lesson.icon,
                  style: const TextStyle(fontSize: 56),
                ),
                const SizedBox(height: 4),
                Text(
                  _headline,
                  style: const TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: Hue.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.lesson.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 16, color: Hue.inkSoft),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < 3; i++)
                      AnimatedScale(
                        scale: i < _shown ? 1 : 0.55,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutBack,
                        child: AnimatedOpacity(
                          opacity: i < _shown ? 1 : 0.22,
                          duration: const Duration(milliseconds: 260),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 5),
                            child: Icon(Icons.star_rounded,
                                size: 56, color: Hue.marigold),
                          ),
                        ),
                      ),
                  ],
                ),
                if (widget.activityStars.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _WorkDone(activityStars: widget.activityStars),
                ],
                const SizedBox(height: 14),
                _Wallet(total: widget.totalStars, spent: widget.spent),
                const SizedBox(height: 16),
                BigButton(
                  label: 'Back to the map',
                  icon: Icons.map_rounded,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One tile per activity, in the order they were done.
///
/// This is the "what did they actually do" strip. It exists because a single
/// rounded-mean star count hides the shape of a sitting: three activities at
/// three, two, three stars and three at one, three, three average the same
/// and mean very different things to a parent reading over a shoulder.
class _WorkDone extends StatelessWidget {
  const _WorkDone({required this.activityStars});

  final List<int> activityStars;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const Text(
          'What you did',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: Hue.inkSoft,
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var i = 0; i < activityStars.length; i++)
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: _tint(activityStars[i]),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${i + 1}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: Hue.ink,
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var s = 0; s < activityStars[i]; s++)
                            const Icon(Icons.star_rounded,
                                size: 11, color: Hue.marigold),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// Warmer for more stars. Never red, and never grey enough to read as a
  /// cross — every tile here is a thing the child finished.
  static Color _tint(int stars) => switch (stars) {
        >= 3 => Hue.mint.withValues(alpha: 0.30),
        2 => Hue.marigold.withValues(alpha: 0.30),
        _ => Hue.sky.withValues(alpha: 0.20),
      };
}

/// The star wallet, and what an exam cost.
class _Wallet extends StatelessWidget {
  const _Wallet({required this.total, required this.spent});

  final int total;
  final int spent;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Icon(Icons.star_rounded, size: 24, color: Hue.marigold),
        const SizedBox(width: 6),
        Text(
          '$total stars',
          style: const TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: Hue.ink,
          ),
        ),
        if (spent > 0) ...[
          const SizedBox(width: 10),
          Text(
            '(the test cost $spent)',
            style: const TextStyle(fontSize: 14, color: Hue.inkSoft),
          ),
        ],
      ],
    );
  }
}
