import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/trace_scorer.dart';
import '../models/content.dart';
import '../models/progress.dart';
import '../theme.dart';
import '../widgets/reward_sheet.dart';
import '../widgets/trace_canvas.dart';

class LessonScreen extends StatefulWidget {
  const LessonScreen({super.key, required this.lesson});

  final Lesson lesson;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  int _index = 0;
  final List<int> _starsPerActivity = [];
  final _replay = ValueNotifier<int>(0);

  @override
  void dispose() {
    _replay.dispose();
    super.dispose();
  }

  Activity get _activity => widget.lesson.activities[_index];
  TraceBand get _band => TraceBand.byId(widget.lesson.band);

  Future<void> _onFinished(TraceScore score) async {
    final state = AppScope.of(context);
    await state.recordAttempt(
      lessonId: widget.lesson.id,
      activityId: _activity.id,
      skill: widget.lesson.skill,
      score: score,
      band: _band,
    );
    _starsPerActivity.add(score.stars(_band));

    if (!mounted) return;

    final isLast = _index == widget.lesson.activities.length - 1;
    if (!isLast) {
      setState(() => _index++);
      return;
    }

    // Lesson stars = rounded mean of the activity stars. A child who finishes
    // every activity always leaves with at least one star (§10).
    final total = _starsPerActivity.fold(0, (a, b) => a + b);
    final stars =
        (total / _starsPerActivity.length).round().clamp(1, 3);
    await state.awardLesson(widget.lesson.id, stars);

    if (!mounted) return;
    await showRewardSheet(context, stars: stars, lesson: widget.lesson);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);

    return Scaffold(
      backgroundColor: Hue.paper,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 16, 0),
              child: Row(
                children: [
                  IconButton(
                    iconSize: 30,
                    icon: const Icon(Icons.arrow_back_rounded, color: Hue.inkSoft),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      // Spoken aloud in production; never required to be read.
                      _activity.prompt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: Hue.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  for (var i = 0; i < widget.lesson.activities.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < _index
                              ? Hue.mint
                              : i == _index
                                  ? Hue.coral
                                  : Hue.locked,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: TraceCanvas(
                  key: ValueKey('${widget.lesson.id}.$_index'),
                  activity: _activity,
                  band: _band,
                  leftHanded: state.leftHanded,
                  onFinished: _onFinished,
                  replaySignal: _replay,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10, right: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  BigButton(
                    label: 'Show me',
                    icon: Icons.play_arrow_rounded,
                    color: Hue.sky,
                    compact: true,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      _replay.value++;
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
