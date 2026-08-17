import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/voice.dart';
import '../engine/trace_scorer.dart';
import '../models/content.dart';
import '../models/progress.dart';
import '../theme.dart';
import '../widgets/numeric_entry_view.dart';
import '../widgets/reward_sheet.dart';
import '../widgets/tap_select_view.dart';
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

  /// Held rather than read from context on demand, because it is needed in
  /// dispose, after the element is already detached from the tree.
  Voice? _voice;
  bool _spokeFirst = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _voice = VoiceScope.of(context);
    // The prompt is the instruction. A child who cannot read has to hear it
    // before anything on screen means anything.
    if (!_spokeFirst) {
      _spokeFirst = true;
      _speakPrompt();
    }
  }

  void _speakPrompt() => _voice?.speak(VoiceClip.prompt(_activity.id));

  @override
  void dispose() {
    _voice?.stop();
    _replay.dispose();
    super.dispose();
  }

  Activity get _activity => widget.lesson.activities[_index];
  TraceBand get _band => TraceBand.byId(widget.lesson.band);

  Future<void> _onFinished(ActivityOutcome outcome) async {
    final state = AppScope.of(context);
    await state.recordAttempt(
      lessonId: widget.lesson.id,
      activityId: _activity.id,
      skill: widget.lesson.skill,
      outcome: outcome,
    );
    _starsPerActivity.add(outcome.stars);

    if (!mounted) return;

    final isLast = _index == widget.lesson.activities.length - 1;
    if (!isLast) {
      setState(() => _index++);
      _speakPrompt();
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

  /// Pick the engine the activity asks for (§7). The lesson runner does not
  /// care which one it is — every engine reports the same [ActivityOutcome].
  Widget _engineFor(Activity activity, AppState state) {
    final key = ValueKey('${widget.lesson.id}.$_index');
    return switch (activity.body) {
      TraceBody() => TraceCanvas(
          key: key,
          activity: activity,
          band: _band,
          leftHanded: state.leftHanded,
          onFinished: _onFinished,
          replaySignal: _replay,
        ),
      TapSelectBody(:final choices, :final answer) => TapSelectView(
          key: key,
          body: TapSelectBody(choices: choices, answer: answer),
          onFinished: _onFinished,
          // A wrong tap is not a scolding — it is a reason to say the
          // question again.
          onWrong: _speakPrompt,
        ),
      NumericEntryBody(:final question, :final answer) => NumericEntryView(
          key: key,
          body: NumericEntryBody(question: question, answer: answer),
          onFinished: _onFinished,
          onWrong: _speakPrompt,
        ),
    };
  }

  /// Only the tracing engine has a demonstration to replay.
  bool get _canDemo => _activity.body is TraceBody;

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
                    // The prompt is spoken on arrival; this replays it. The
                    // whole line is the target, not just the icon — a
                    // four-year-old aims badly, and the text is decoration to
                    // them anyway.
                    child: GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        _speakPrompt();
                      },
                      behavior: HitTestBehavior.opaque,
                      child: Row(
                        children: [
                          const Icon(Icons.volume_up_rounded,
                              size: 28, color: Hue.sky),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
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
                        ],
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
                child: _engineFor(_activity, state),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 10, right: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  // Only tracing has a demonstration. Showing a dead button
                  // on a quiz would be a lie about what it does.
                  if (_canDemo)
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
