import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../audio/music.dart';
import '../models/content.dart';
import '../models/parent_report.dart';
import '../models/progress.dart';
import '../theme.dart';

/// An arithmetic challenge, not an "are you a grown-up?" tap — the latter is
/// rejected by Apple's Kids Category review and is trivially defeated by a
/// four-year-old (§13).
Future<void> showParentGate(BuildContext context, Curriculum curriculum) async {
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
    MaterialPageRoute(builder: (_) => GrownUpScreen(curriculum: curriculum)),
  );
}


/// The parent dashboard (§12).
///
/// Reads from the same on-device attempt log and mastery estimates the
/// adaptive engine acts on, so what a parent is shown and what decides the
/// next item can never drift apart. Nothing is measured that is not used.
class GrownUpScreen extends StatelessWidget {
  const GrownUpScreen({super.key, required this.curriculum});

  final Curriculum curriculum;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final r = ParentReport.from(state, curriculum);

    return Scaffold(
      backgroundColor: Hue.paper,
      appBar: AppBar(
        backgroundColor: Hue.paper,
        title: const Text('Grown-ups'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          if (!r.hasData)
            const _Empty()
          else ...[
            _Tiles(report: r),
            const SizedBox(height: 20),
            const _Heading(
              'Where they are',
              'Chapters run in order — each one unlocks the next.',
            ),
            for (final c in r.chapters) _ChapterRow(chapter: c),
            const SizedBox(height: 20),
            const _Heading(
              'Doing well',
              'Strongest skills, by the same estimate the app adapts on.',
            ),
            for (final s in r.strengths) _SkillBar(standing: s),
            const SizedBox(height: 16),
            const _Heading(
              'Needs practice',
              'These come up more often until they stop being hard.',
            ),
            for (final s in r.needsWork) _SkillBar(standing: s),
          ],
          const Divider(height: 36),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: state.leftHanded,
            onChanged: state.setLeftHanded,
            title: const Text('Left-handed'),
            subtitle: const Text(
              'Moves the shape and the guide hand so your child’s wrist '
              'does not cover what they are tracing.',
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: state.musicOn,
            onChanged: (v) async {
              await state.setMusicOn(v);
              if (context.mounted) await MusicScope.of(context).setEnabled(v);
            },
            title: const Text('Background music'),
            subtitle: const Text(
              'A quiet tune while your child works. It drops under every '
              'spoken instruction, and the rewards still play without it.',
            ),
          ),
          const Divider(height: 28),
          TextButton(
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  backgroundColor: Hue.paper,
                  title: const Text('Reset all progress?'),
                  content: const Text(
                    'Every star, every lesson and the whole practice history '
                    'will be erased. This cannot be undone.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('Keep it'),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(true),
                      child: const Text('Erase',
                          style: TextStyle(color: Hue.coral)),
                    ),
                  ],
                ),
              );
              if (ok != true) return;
              await state.resetProgress();
              if (context.mounted) Navigator.of(context).pop();
            },
            child: const Text('Reset all progress',
                style: TextStyle(color: Hue.coral)),
          ),
          const SizedBox(height: 8),
          const Text(
            'Nothing leaves this device: no account, no network calls, no '
            'analytics, no ads. This screen is built from a log that only '
            'exists here.',
            style: TextStyle(color: Hue.inkSoft, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Text(
          'Nothing to show yet. Once your child finishes an activity this '
          'is where their practice appears — what they are good at, what '
          'they are finding hard, and how often they play.',
          style: TextStyle(color: Hue.inkSoft, fontSize: 15, height: 1.4),
        ),
      );
}

class _Heading extends StatelessWidget {
  const _Heading(this.title, this.subtitle);
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(subtitle,
                style: const TextStyle(color: Hue.inkSoft, fontSize: 13)),
          ],
        ),
      );
}

class _Tiles extends StatelessWidget {
  const _Tiles({required this.report});
  final ParentReport report;

  static String _mins(Duration d) {
    if (d.inMinutes < 1) return 'under a minute';
    if (d.inMinutes < 60) return '${d.inMinutes} min';
    return '${d.inHours}h ${d.inMinutes % 60}m';
  }

  @override
  Widget build(BuildContext context) {
    final acc = report.accuracy;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _Tile(label: 'Lessons done',
            value: '${report.lessonsComplete}/${report.lessonsTotal}'),
        _Tile(label: 'Stars', value: '${report.totalStars}'),
        _Tile(label: 'Activities', value: '${report.activitiesDone}'),
        _Tile(
          label: 'Right first time',
          value: acc == null ? '—' : '${(acc * 100).round()}%',
        ),
        _Tile(label: 'Days this week', value: '${report.daysPractisedThisWeek}/7'),
        _Tile(label: 'Day streak', value: '${report.streakDays}'),
        _Tile(label: 'Time practising', value: _mins(report.timeOnTask)),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
        width: 154,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w800, color: Hue.ink)),
            const SizedBox(height: 2),
            Text(label,
                style: const TextStyle(color: Hue.inkSoft, fontSize: 12)),
          ],
        ),
      );
}

class _ChapterRow extends StatelessWidget {
  const _ChapterRow({required this.chapter});
  final ChapterProgress chapter;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(chapter.title,
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
                Text('${chapter.complete}/${chapter.total}',
                    style: const TextStyle(color: Hue.inkSoft, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: chapter.fraction,
                minHeight: 8,
                backgroundColor: Hue.locked.withValues(alpha: 0.5),
                valueColor: AlwaysStoppedAnimation(
                    chapter.started ? Hue.mint : Hue.locked),
              ),
            ),
          ],
        ),
      );
}

class _SkillBar extends StatelessWidget {
  const _SkillBar({required this.standing});
  final SkillStanding standing;

  @override
  Widget build(BuildContext context) {
    final p = standing.mastery;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(standing.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14)),
              ),
              Text('${(p * 100).round()}%  ·  ${standing.attempts} tries',
                  style: const TextStyle(color: Hue.inkSoft, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 5),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: p.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: Hue.locked.withValues(alpha: 0.5),
              valueColor: AlwaysStoppedAnimation(
                  p > 0.85 ? Hue.mint : (p > 0.5 ? Hue.marigold : Hue.coral)),
            ),
          ),
        ],
      ),
    );
  }
}
