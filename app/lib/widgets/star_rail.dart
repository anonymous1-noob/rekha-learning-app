import 'package:flutter/material.dart';

import '../models/progress.dart';
import '../theme.dart';

/// The running star total, down the side of the screen.
///
/// Stars stopped being decoration the moment exams started costing them
/// (§8), so the child needs to see the number *while they are earning it* —
/// not only on the reward sheet after a lesson has already ended. A wallet
/// you cannot see is not a wallet you can plan with.
///
/// Deliberately not a progress bar toward anything. There is no target here
/// to fall short of, which is the whole point of §10.
class StarRail extends StatelessWidget {
  const StarRail({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final total = state.totalStars;

    return Semantics(
      label: '$total stars',
      child: Container(
        width: compact ? 62 : 74,
        padding: EdgeInsets.symmetric(vertical: compact ? 8 : 12),
        decoration: BoxDecoration(
          color: Hue.marigold.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: Hue.marigold.withValues(alpha: 0.45),
            width: 2,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.star_rounded,
              color: Hue.marigold,
              size: compact ? 30 : 38,
            ),
            const SizedBox(height: 2),
            // The count animates rather than jumping, so a star landing is
            // visible out of the corner of the eye mid-lesson.
            TweenAnimationBuilder<double>(
              tween: Tween(begin: total.toDouble(), end: total.toDouble()),
              duration: const Duration(milliseconds: 400),
              builder: (context, v, _) => Text(
                v.round().toString(),
                style: TextStyle(
                  fontSize: compact ? 22 : 27,
                  fontWeight: FontWeight.w800,
                  color: Hue.ink,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
