import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/content.dart';
import '../models/progress.dart';
import '../theme.dart';

/// The numeric-entry engine (§7): build a number from digits.
///
/// A keypad, not a keyboard. There is no text field anywhere in the child
/// surface (§13), and a six-year-old doing "3 + 2" needs ten big targets and
/// a way to undo, not an OS keyboard with a return key.
///
/// Same rule as everywhere else: no failure state. A wrong answer clears and
/// the sum stays on screen. Right first time is three stars; right after a
/// wrong try is fewer, never none (§10).
class NumericEntryView extends StatefulWidget {
  const NumericEntryView({
    super.key,
    required this.body,
    required this.onFinished,
    this.onWrong,
  });

  final NumericEntryBody body;
  final void Function(ActivityOutcome outcome) onFinished;
  final VoidCallback? onWrong;

  @override
  State<NumericEntryView> createState() => NumericEntryViewState();
}

class NumericEntryViewState extends State<NumericEntryView> {
  String _entry = '';
  int _wrong = 0;
  bool _done = false;

  @visibleForTesting
  int get wrongAnswers => _wrong;

  int get _digits => widget.body.answer.toString().length;

  void _press(int d) {
    if (_done || _entry.length >= _digits) return;
    HapticFeedback.selectionClick();
    setState(() => _entry += '$d');
    if (_entry.length == _digits) _check();
  }

  void _clear() {
    if (_done) return;
    HapticFeedback.selectionClick();
    setState(() => _entry = '');
  }

  void _check() {
    if (int.tryParse(_entry) != widget.body.answer) {
      _wrong++;
      widget.onWrong?.call();
      // Hold the wrong number on screen for a beat so the child sees what
      // they built, then clear it. Nothing is marked wrong.
      Future<void>.delayed(const Duration(milliseconds: 550), () {
        if (mounted && !_done) setState(() => _entry = '');
      });
      return;
    }

    HapticFeedback.mediumImpact();
    setState(() => _done = true);
    final stars = switch (_wrong) {
      0 => 3,
      1 => 2,
      _ => 1,
    };
    widget.onFinished(
      ActivityOutcome.answered(correct: _wrong == 0, stars: stars),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${widget.body.question}  =',
              style: const TextStyle(
                fontSize: 68,
                fontWeight: FontWeight.w800,
                color: Hue.ink,
              ),
            ),
            const SizedBox(width: 22),
            Container(
              width: 132,
              height: 104,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: _done ? Hue.mint : Hue.sky,
                  width: 5,
                ),
              ),
              child: Text(
                _entry,
                style: const TextStyle(
                  fontSize: 60,
                  fontWeight: FontWeight.w800,
                  color: Hue.ink,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 26),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            for (var d = 1; d <= 9; d++) _Key(label: '$d', onTap: () => _press(d)),
            _Key(label: '0', onTap: () => _press(0)),
            _Key(
              label: '←',
              colour: Hue.marigold,
              onTap: _clear,
            ),
          ],
        ),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({required this.label, required this.onTap, this.colour});

  final String label;
  final VoidCallback onTap;
  final Color? colour;

  @override
  Widget build(BuildContext context) {
    final c = colour ?? Hue.sky;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 82,
        height: 74,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c, width: 4),
          boxShadow: [
            BoxShadow(
              color: c.withValues(alpha: 0.3),
              blurRadius: 0,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w800,
            color: Hue.ink,
          ),
        ),
      ),
    );
  }
}
