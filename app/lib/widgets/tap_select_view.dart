import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/content.dart';
import '../models/progress.dart';
import '../theme.dart';

/// The tap-select engine (§7): choose one of a few things.
///
/// This is what makes vocabulary and number recognition possible at all — a
/// child who cannot yet write "5" can still point at it.
///
/// It keeps the tracing engine's rule: **no failure state**. A wrong choice
/// does not end the activity, score a zero, or show an X. It dims, the guide
/// narrows to fewer options, and the child tries again. Getting there
/// unaided is worth three stars; getting there after the field is narrowed is
/// worth one — but it is always worth something (§10).
class TapSelectView extends StatefulWidget {
  const TapSelectView({
    super.key,
    required this.body,
    required this.onFinished,
    this.onWrong,
  });

  final TapSelectBody body;
  final void Function(ActivityOutcome outcome) onFinished;

  /// Fired on each wrong tap, so the screen can say the prompt again.
  final VoidCallback? onWrong;

  @override
  State<TapSelectView> createState() => TapSelectViewState();
}

class TapSelectViewState extends State<TapSelectView> {
  /// Choices ruled out by a wrong tap. Removing a wrong answer rather than
  /// rejecting the child is the whole difference in feel.
  final Set<int> _ruledOut = {};
  int? _chosen;
  bool _done = false;

  @visibleForTesting
  int get wrongTaps => _ruledOut.length;

  void _tap(int i) {
    if (_done || _ruledOut.contains(i)) return;

    if (i != widget.body.answer) {
      HapticFeedback.selectionClick();
      setState(() => _ruledOut.add(i));
      widget.onWrong?.call();
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _chosen = i;
      _done = true;
    });

    // Three stars unaided, two after one nudge, one after more. Finishing
    // always earns something.
    final stars = switch (_ruledOut.length) {
      0 => 3,
      1 => 2,
      _ => 1,
    };
    widget.onFinished(ActivityOutcome.answered(
      correct: _ruledOut.isEmpty,
      stars: stars,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final choices = widget.body.choices;
    final stem = widget.body.stem;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (stem != null) ...[
          // Sized to be countable at arm's length on a tablet: five apples
          // have to read as five without being tapped.
          Flexible(
            child: FittedBox(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  stem,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 72, height: 1.2),
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
        ],
        Wrap(
        alignment: WrapAlignment.center,
        runAlignment: WrapAlignment.center,
        spacing: 22,
        runSpacing: 22,
        children: [
          for (var i = 0; i < choices.length; i++)
            _ChoiceTile(
              label: choices[i],
              colour: Hue.nodeColors[i % Hue.nodeColors.length],
              ruledOut: _ruledOut.contains(i),
              chosen: _chosen == i,
              onTap: () => _tap(i),
            ),
        ],
        ),
      ],
    );
  }
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({
    required this.label,
    required this.colour,
    required this.ruledOut,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final Color colour;
  final bool ruledOut;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 220),
      opacity: ruledOut ? 0.25 : 1,
      child: GestureDetector(
        onTap: ruledOut ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 168,
          height: 148,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: chosen ? Hue.mint.withValues(alpha: 0.18) : Colors.white,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: chosen ? Hue.mint : colour, width: 6),
            boxShadow: ruledOut
                ? null
                : [
                    BoxShadow(
                      color: (chosen ? Hue.mint : colour).withValues(alpha: 0.3),
                      blurRadius: 0,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 54,
              fontWeight: FontWeight.w800,
              color: Hue.ink,
            ),
          ),
        ),
      ),
    );
  }
}
