import 'package:flutter/material.dart';

/// Child-facing palette. Deliberately different from the design-doc palette:
/// the spec asks for bright, high-contrast colour for the player surface.
class Hue {
  static const paper = Color(0xFFFFF9EF);
  static const skyTop = Color(0xFFBFE4F5);
  static const skyBottom = Color(0xFFFFF0D6);
  static const ink = Color(0xFF2E3B44);
  static const inkSoft = Color(0xFF6B7A85);

  static const coral = Color(0xFFF2542D); // brand — the margin rule of the doc
  static const marigold = Color(0xFFFFB627); // rewards
  static const mint = Color(0xFF3DBE8B); // success
  static const lilac = Color(0xFF8B7BD8);
  static const sky = Color(0xFF41A7DC);

  /// The pale "road" the child traces along.
  static const road = Color(0xFFD9E6EE);
  static const roadEdge = Color(0xFFC2D6E2);

  static const locked = Color(0xFFCFD8DE);

  /// Rotating accent used to colour lesson nodes on the map.
  static const List<Color> nodeColors = [coral, marigold, mint, sky, lilac];
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: ColorScheme.fromSeed(
      seedColor: Hue.coral,
      surface: Hue.paper,
    ),
    scaffoldBackgroundColor: Hue.paper,
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: Hue.ink,
      displayColor: Hue.ink,
    ),
  );
}

/// Big, soft, obviously-tappable. Children aim badly; targets are generous.
class BigButton extends StatelessWidget {
  const BigButton({
    super.key,
    required this.label,
    required this.onTap,
    this.color = Hue.coral,
    this.icon,
    this.compact = false,
  });

  final String label;
  final VoidCallback? onTap;
  final Color color;
  final IconData? icon;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 20 : 30,
            vertical: compact ? 12 : 18,
          ),
          decoration: BoxDecoration(
            color: enabled ? color : Hue.locked,
            borderRadius: BorderRadius.circular(compact ? 18 : 26),
            boxShadow: enabled
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.34),
                      blurRadius: 0,
                      offset: const Offset(0, 5),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, color: Colors.white, size: compact ? 20 : 26),
                const SizedBox(width: 10),
              ],
              // Flexible so a long label shrinks the Row rather than
              // overflowing it — labels are translated, and Hindi and Tamil
              // run considerably longer than English.
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: compact ? 16 : 22,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
