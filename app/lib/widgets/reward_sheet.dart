import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/content.dart';
import '../theme.dart';

/// Stars land one at a time with a beat between them. There is no "you got 1
/// of 3" framing anywhere — a lesson finished is a lesson won (§10).
Future<void> showRewardSheet(
  BuildContext context, {
  required int stars,
  required Lesson lesson,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, _, _) => _RewardSheet(stars: stars, lesson: lesson),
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
  const _RewardSheet({required this.stars, required this.lesson});

  final int stars;
  final Lesson lesson;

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

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Material(
        color: Colors.transparent,
        child: Container(
          width: 460,
          padding: const EdgeInsets.fromLTRB(32, 28, 32, 26),
          decoration: BoxDecoration(
            color: Hue.paper,
            borderRadius: BorderRadius.circular(34),
            border: Border.all(color: Hue.marigold, width: 6),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(widget.lesson.icon, style: const TextStyle(fontSize: 62)),
              const SizedBox(height: 6),
              const Text(
                'You did it!',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  color: Hue.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.lesson.title,
                style: const TextStyle(fontSize: 17, color: Hue.inkSoft),
              ),
              const SizedBox(height: 18),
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
                              size: 62, color: Hue.marigold),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              BigButton(
                label: 'Back to the map',
                icon: Icons.map_rounded,
                onTap: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
