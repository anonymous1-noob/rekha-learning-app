import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/progress.dart';
import '../theme.dart';

/// The child's entire identity: one tap on an animal. No name, no email, no
/// password, no keyboard (§13 — a child is a profile, not an account).
class AvatarScreen extends StatelessWidget {
  const AvatarScreen({super.key});

  static const _animals = [
    ('🐯', Hue.marigold),
    ('🐘', Hue.sky),
    ('🦚', Hue.mint),
    ('🐒', Hue.coral),
    ('🦁', Hue.marigold),
    ('🐢', Hue.mint),
    ('🦋', Hue.lilac),
    ('🐬', Hue.sky),
  ];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Hue.skyTop, Hue.skyBottom],
          ),
        ),
        child: SafeArea(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Text(
                'Pick your friend!',
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: Hue.ink,
                ),
              ),
              const SizedBox(height: 28),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Row(
                      children: [
                        for (final (emoji, color) in _animals)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: _AvatarTile(
                              emoji: emoji,
                              color: color,
                              onTap: () {
                                HapticFeedback.mediumImpact();
                                state.setAvatar(emoji);
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _AvatarTile extends StatefulWidget {
  const _AvatarTile({
    required this.emoji,
    required this.color,
    required this.onTap,
  });

  final String emoji;
  final Color color;
  final VoidCallback onTap;

  @override
  State<_AvatarTile> createState() => _AvatarTileState();
}

class _AvatarTileState extends State<_AvatarTile> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) {
        setState(() => _down = false);
        widget.onTap();
      },
      child: AnimatedScale(
        scale: _down ? 0.92 : 1,
        duration: const Duration(milliseconds: 110),
        child: Container(
          width: 132,
          height: 132,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(34),
            border: Border.all(color: widget.color, width: 5),
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.3),
                blurRadius: 0,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(widget.emoji, style: const TextStyle(fontSize: 62)),
        ),
      ),
    );
  }
}
