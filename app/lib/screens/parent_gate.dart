import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/progress.dart';
import '../theme.dart';

/// An arithmetic challenge, not an "are you a grown-up?" tap — the latter is
/// rejected by Apple's Kids Category review and is trivially defeated by a
/// four-year-old (§13).
Future<void> showParentGate(BuildContext context) async {
  final rnd = math.Random();
  final a = 3 + rnd.nextInt(7);
  final b = 11 + rnd.nextInt(9);
  final answer = a * b;

  final options = <int>{answer};
  while (options.length < 4) {
    options.add(answer + (rnd.nextInt(24) - 12));
  }
  final shuffled = options.toList()..shuffle(rnd);

  final passed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: Hue.paper,
      title: const Text('Grown-ups only'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'What is $a × $b?',
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final o in shuffled)
                OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(o == answer),
                  child: Text('$o', style: const TextStyle(fontSize: 20)),
                ),
            ],
          ),
        ],
      ),
    ),
  );

  if (passed != true || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => const GrownUpScreen()),
  );
}

/// A stand-in for the Phase 1 parent dashboard. It reads from the same
/// on-device mastery estimates the adaptive engine uses, so what a parent
/// sees and what drives item selection can never drift apart.
class GrownUpScreen extends StatelessWidget {
  const GrownUpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final skills = <String, double>{};
    for (final e in state.log) {
      skills[e.skill] = state.masteryFor(e.skill);
    }
    final sorted = skills.entries.toList()
      ..sort((x, y) => x.value.compareTo(y.value));

    return Scaffold(
      backgroundColor: Hue.paper,
      appBar: AppBar(
        backgroundColor: Hue.paper,
        title: const Text('Grown-ups'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          _Stat(label: 'Stars earned', value: '${state.totalStars}'),
          _Stat(label: 'Activities completed', value: '${state.log.length}'),
          const SizedBox(height: 8),
          SwitchListTile(
            value: state.leftHanded,
            onChanged: state.setLeftHanded,
            title: const Text('Left-handed'),
            subtitle: const Text(
              'Moves the shape and the guide hand so your child’s wrist '
              'does not cover what they are tracing.',
            ),
          ),
          const Divider(height: 32),
          const Text(
            'What we are seeing',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          const Text(
            'Weakest skills first. These same numbers choose what your child '
            'is shown next — nothing is measured that is not used.',
            style: TextStyle(color: Hue.inkSoft, fontSize: 13),
          ),
          const SizedBox(height: 12),
          if (sorted.isEmpty)
            const Text('No activities yet.',
                style: TextStyle(color: Hue.inkSoft))
          else
            for (final e in sorted.take(8)) _SkillBar(skill: e.key, p: e.value),
          const Divider(height: 36),
          TextButton(
            onPressed: () async {
              await state.resetProgress();
              if (context.mounted) Navigator.of(context).pop();
            },
            child: const Text('Reset all progress',
                style: TextStyle(color: Hue.coral)),
          ),
          const SizedBox(height: 8),
          const Text(
            'Phase 0 build. Nothing leaves this device: no account, no '
            'network calls, no analytics, no ads.',
            style: TextStyle(color: Hue.inkSoft, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 16)),
            Text(value,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800)),
          ],
        ),
      );
}

class _SkillBar extends StatelessWidget {
  const _SkillBar({required this.skill, required this.p});
  final String skill;
  final double p;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(skill, style: const TextStyle(fontSize: 13)),
              Text('${(p * 100).round()}%',
                  style: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: p,
              minHeight: 9,
              backgroundColor: Hue.locked,
              valueColor: AlwaysStoppedAnimation(
                p > 0.85 ? Hue.mint : (p > 0.5 ? Hue.marigold : Hue.coral),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
