import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../audio/music.dart';
import '../audio/voice.dart';
import '../engine/trace_scorer.dart';
import '../models/content.dart';
import '../models/exam_result.dart';
import '../models/progress.dart';
import '../theme.dart';
import '../widgets/colour_view.dart';
import 'exam_result_screen.dart';
import '../widgets/numeric_entry_view.dart';
import '../widgets/reward_sheet.dart';
import '../widgets/star_rail.dart';
import '../widgets/tap_select_view.dart';
import '../widgets/trace_canvas.dart';

class LessonScreen extends StatefulWidget {
  const LessonScreen({
    super.key,
    required this.lesson,
    this.chapterIndex = 0,
    this.spent = 0,
  });

  final Lesson lesson;

  /// Which chapter this lesson belongs to, so the result can feed the
  /// promotion rule (§8). The lesson itself does not know where it sits in
  /// the journey; the map does.
  final int chapterIndex;

  /// Stars already taken for entry, shown on the summary. Charging happens
  /// before the screen opens — a child must never pay for a lesson they then
  /// could not start.
  final int spent;

  @override
  State<LessonScreen> createState() => _LessonScreenState();
}

class _LessonScreenState extends State<LessonScreen> {
  int _index = 0;

  /// Every question and how it went, in the order they were asked. An exam
  /// reports on all of it (§8); an ordinary lesson uses only the star counts.
  final List<ExamAnswer> _answers = [];

  List<int> get _starsPerActivity => [for (final a in _answers) a.stars];
  final _replay = ValueNotifier<int>(0);
  final _undo = ValueNotifier<int>(0);
  bool _canUndo = false;

  /// Held rather than read from context on demand, because they are needed in
  /// dispose, after the element is already detached from the tree.
  Voice? _voice;
  Music? _music;
  bool _spokeFirst = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _voice = VoiceScope.of(context);
    _music = MusicScope.of(context);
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
    _undo.dispose();
    super.dispose();
  }

  Activity get _activity => widget.lesson.activities[_index];
  TraceBand get _band => TraceBand.byId(widget.lesson.band);
  bool get _isExam => widget.lesson.isExam;

  Future<void> _onFinished(ActivityOutcome outcome) async {
    final state = AppScope.of(context);
    await state.recordAttempt(
      lessonId: widget.lesson.id,
      activityId: _activity.id,
      skill: widget.lesson.skill,
      outcome: outcome,
    );
    _answers.add(ExamAnswer(
      activityId: _activity.id,
      prompt: _activity.prompt,
      outcome: outcome,
    ));

    if (!mounted) return;

    final isLast = _index == widget.lesson.activities.length - 1;
    if (!isLast) {
      setState(() {
        _index++;
        _canUndo = false;
      });
      _speakPrompt();
      return;
    }

    // One result object, computed the same way for both endings, so an exam
    // cannot pass by one rule and be awarded stars by another.
    final result = ExamResult(
      lesson: widget.lesson,
      answers: List.of(_answers),
      band: _band,
    );
    final stars = result.stars;

    await state.awardLesson(widget.lesson.id, stars);
    // Whether this counts toward moving up a class, or toward being moved
    // back down (§8).
    await state.noteLevelResult(
      chapterIndex: widget.chapterIndex,
      stars: stars,
    );

    if (!mounted) return;
    _music?.fanfare();

    if (_isExam) {
      // An exam ends in a result, not a reward sheet: a score, what went
      // well, what to practise, and the whole paper question by question.
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ExamResultScreen(result: result)),
      );
    } else {
      await showRewardSheet(
        context,
        stars: stars,
        lesson: widget.lesson,
        activityStars: _starsPerActivity,
        totalStars: state.totalStars,
        spent: widget.spent,
      );
    }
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
          undoSignal: _undo,
          onCanUndoChanged: (v) {
            if (mounted && v != _canUndo) setState(() => _canUndo = v);
          },
          // A test does not show you the answer.
          showDemo: !_isExam,
        ),
      TapSelectBody(:final choices, :final answer, :final stem) => TapSelectView(
          key: key,
          body: TapSelectBody(choices: choices, answer: answer, stem: stem),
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
      ColourBody() => ColourView(
          key: key,
          body: activity.body as ColourBody,
          onFinished: _onFinished,
        ),
    };
  }

  /// Only the tracing engine has a demonstration to replay, or ink to rub out.
  bool get _isTrace => _activity.body is TraceBody;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);

    return Scaffold(
      backgroundColor: Hue.paper,
      body: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: Column(
                children: [
                  _Header(
                    lesson: widget.lesson,
                    activity: _activity,
                    index: _index,
                    onReplayPrompt: () {
                      HapticFeedback.selectionClick();
                      _speakPrompt();
                    },
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
                      child: _engineFor(_activity, state),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10, right: 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        // Rub out. Present whenever there is ink, dimmed when
                        // there is not — a button that does nothing when
                        // pressed teaches a child that buttons do nothing.
                        if (_isTrace)
                          BigButton(
                            label: 'Rub out',
                            icon: Icons.undo_rounded,
                            color: Hue.lilac,
                            compact: true,
                            onTap: _canUndo
                                ? () {
                                    HapticFeedback.selectionClick();
                                    _undo.value++;
                                  }
                                : null,
                          ),
                        const SizedBox(width: 12),
                        // Only tracing has a demonstration, and an exam does
                        // not get one. Showing a dead button on a quiz would
                        // be a lie about what it does.
                        if (_isTrace && !_isExam)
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
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 8, 12, 8),
              child: StarRail(compact: true),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.lesson,
    required this.activity,
    required this.index,
    required this.onReplayPrompt,
  });

  final Lesson lesson;
  final Activity activity;
  final int index;
  final VoidCallback onReplayPrompt;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 0),
      child: Row(
        children: [
          IconButton(
            iconSize: 30,
            icon: const Icon(Icons.arrow_back_rounded, color: Hue.inkSoft),
            onPressed: () => Navigator.of(context).pop(),
          ),
          if (lesson.isExam)
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: Text('🏅', style: TextStyle(fontSize: 26)),
            ),
          const SizedBox(width: 4),
          Expanded(
            // The prompt is spoken on arrival; this replays it. The whole
            // line is the target, not just the icon — a four-year-old aims
            // badly, and the text is decoration to them anyway.
            child: GestureDetector(
              onTap: onReplayPrompt,
              behavior: HitTestBehavior.opaque,
              child: Row(
                children: [
                  const Icon(Icons.volume_up_rounded, size: 28, color: Hue.sky),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      activity.prompt,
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
          for (var i = 0; i < lesson.activities.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Container(
                width: 14,
                height: 14,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < index
                      ? Hue.mint
                      : i == index
                          ? Hue.coral
                          : Hue.locked,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
