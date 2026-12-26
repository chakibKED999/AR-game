import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';

// Dark Elden Ring PC-inspired obsidian & tarnished gold palette
const obsidian = Color(0xFF09080A);
const sky = obsidian;
const panel = Color(0xFF141115);
const panelElevated = Color(0xFF1C171B);
const border = Color(0xFF3A2F22);
const gold = Color(0xFFD9B25F);
const brightGold = Color(0xFFF6D788);
const lilac = Color(0xFF9E8A6E); // tarnished bronze accent
const arcane = Color(0xFF63D2EB); // player mana / co-op tether cyan
const ember = Color(0xFFFF7D2D); // fire & eclipse ember
const crimson = Color(0xFF9F222A); // boss HP crimson
const mint = Color(0xFF72D6A3);
const muted = Color(0xFFA3998B);
const rose = Color(0xFFE77B7D);
const snow = Color(0xFFF2EBDC); // bone parchment

TextStyle type(
  double size, {
  Color color = snow,
  int weight = 600,
  double? spacing,
  bool serif = false,
}) => TextStyle(
  fontSize: size,
  color: color,
  fontFamily: 'Manrope',
  height: 1.3,
  fontVariations: [FontVariation('wght', weight.toDouble())],
  fontWeight: FontWeight.values[(weight ~/ 100) - 1],
  letterSpacing: spacing ?? (serif ? 1.15 : (size >= 24 ? -.4 : 0)),
);

ThemeData erTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: gold,
    brightness: Brightness.dark,
  ).copyWith(
    primary: gold,
    onPrimary: obsidian,
    secondary: arcane,
    surface: panel,
    error: rose,
  );
  final input = OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: border),
  );
  return ThemeData(
    fontFamily: 'Manrope',
    colorScheme: scheme,
    scaffoldBackgroundColor: obsidian,
    appBarTheme: AppBarTheme(
      systemOverlayStyle: SystemUiOverlayStyle.light,
      backgroundColor: obsidian,
      scrolledUnderElevation: 0,
      foregroundColor: snow,
      centerTitle: true,
      titleTextStyle: type(17, weight: 800, color: brightGold, serif: true),
    ),
    textTheme: TextTheme(
      bodyMedium: type(14),
      bodyLarge: type(16),
      bodySmall: type(12),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: const Color(0xFF241D1B),
      contentTextStyle: type(14, color: snow),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: false,
      filled: true,
      fillColor: panel,
      prefixIconColor: gold,
      suffixIconColor: muted,
      labelStyle: type(14, color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
      border: input,
      enabledBorder: input,
      focusedBorder: input.copyWith(
        borderSide: const BorderSide(color: gold, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: gold,
        foregroundColor: obsidian,
        minimumSize: const Size(0, 54),
        disabledBackgroundColor: const Color(0xFF27211C),
        disabledForegroundColor: muted,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: type(15, weight: 800, spacing: .4),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: gold,
        textStyle: type(14, weight: 800),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 74,
      backgroundColor: const Color(0xFF0E0C0F),
      indicatorColor: const Color(0xFF2B2217),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? brightGold : muted,
          size: 23,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => type(
          11,
          weight: 800,
          color: s.contains(WidgetState.selected) ? brightGold : muted,
        ),
      ),
    ),
    dividerColor: border,
    dividerTheme: const DividerThemeData(color: border),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: panel,
      showDragHandle: true,
    ),
  );
}

ThemeData lumaTheme() => erTheme();

void message(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

class Mark extends StatelessWidget {
  const Mark({super.key, this.size = 24});
  final double size;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(size * .28),
        child: Image.asset(
          'images/elden_logo.png',
          width: size * 1.15,
          height: size * 1.15,
          fit: BoxFit.cover,
        ),
      ),
      const SizedBox(width: 9),
      Flexible(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'ELDEN RING',
              overflow: TextOverflow.ellipsis,
              style: type(size * .76, weight: 800, color: brightGold, serif: true),
            ),
            Text(
              'MOBILE',
              style: type(
                size * .40,
                weight: 800,
                color: gold,
                spacing: 3.2,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.label, {super.key, this.color = gold});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(
    label.toUpperCase(),
    style: type(11, color: color, weight: 800, spacing: 1.7),
  );
}

class ActionButton extends StatelessWidget {
  const ActionButton(
    this.label,
    this.onTap, {
    super.key,
    this.icon,
    this.busy = false,
  });
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool busy;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: FilledButton(
      onPressed: busy ? null : onTap,
      child: busy
          ? const SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2, color: obsidian),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 21),
                  const SizedBox(width: 9),
                ],
                Flexible(child: Text(label, textAlign: TextAlign.center)),
              ],
            ),
    ),
  );
}

class Surface extends StatelessWidget {
  const Surface({
    super.key,
    required this.child,
    this.color = panel,
    this.line = border,
    this.padding = const EdgeInsets.all(16),
    this.radius = 18,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color color, line;
  @override
  Widget build(BuildContext context) => Material(
    color: color,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: line),
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class CenterPage extends StatelessWidget {
  const CenterPage({super.key, required this.child, this.width = 550});
  final Widget child;
  final double width;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: child,
    ),
  );
}

class Scene extends StatelessWidget {
  const Scene({super.key, this.end = obsidian, this.ratio = 1.68});
  final Color end;
  final double ratio;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AspectRatio(
      aspectRatio: ratio,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'images/elden_hero.png',
            cacheWidth: 1080,
            fit: BoxFit.cover,
            alignment: const Alignment(0, -.3),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  end.withValues(alpha: .15),
                  end.withValues(alpha: .35),
                  end,
                ],
                stops: const [.35, .68, 1],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class ObjectIcon extends StatelessWidget {
  const ObjectIcon(this.item, {super.key, this.size = 56});
  final Target item;
  final double size;

  static IconData iconFor(String id) => switch (id) {
    'laptop' => Icons.bolt_rounded,
    'mouse' => Icons.adjust_rounded,
    'keyboard' => Icons.grid_view_rounded,
    'cup' => Icons.local_cafe_rounded,
    'bottle' => Icons.science_rounded,
    'bowl' => Icons.local_fire_department_rounded,
    'book' => Icons.menu_book_rounded,
    'chair' => Icons.chair_alt_rounded,
    'backpack' => Icons.shield_rounded,
    _ => Icons.auto_awesome_rounded,
  };

  static Color accentFor(String id) => switch (id) {
    'laptop' || 'mouse' => arcane,
    'bowl' => ember,
    'bottle' => rose,
    'chair' || 'backpack' => gold,
    _ => brightGold,
  };

  @override
  Widget build(BuildContext context) {
    final accent = accentFor(item.id);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              accent.withValues(alpha: .22),
              panel,
            ],
          ),
          border: Border.all(color: accent.withValues(alpha: .55), width: 1.5),
        ),
        child: Icon(iconFor(item.id), color: accent, size: size * .52),
      ),
    );
  }
}

class Waiting extends StatelessWidget {
  const Waiting({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator(strokeWidth: 2.5, color: gold));
}

class Problem extends StatelessWidget {
  const Problem(
    this.detail,
    this.retry, {
    super.key,
    this.action = 'Retry',
    this.icon = Icons.cloud_off_rounded,
  });
  final String detail, action;
  final VoidCallback retry;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: gold, size: 46),
          const SizedBox(height: 18),
          Text(
            detail,
            textAlign: TextAlign.center,
            style: type(15, color: muted),
          ),
          const SizedBox(height: 14),
          TextButton(onPressed: retry, child: Text(action)),
        ],
      ),
    ),
  );
}

class EmptyView extends StatelessWidget {
  const EmptyView(this.icon, this.title, this.subtitle, {super.key, this.play});
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? play;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 36),
    child: Column(
      children: [
        CircleAvatar(
          radius: 34,
          backgroundColor: panel,
          child: Icon(icon, color: gold, size: 32),
        ),
        const SizedBox(height: 18),
        Text(title, style: type(19, weight: 800, serif: true), textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: type(14, color: muted),
          textAlign: TextAlign.center,
        ),
        if (play != null)
          TextButton(onPressed: play, child: const Text('Enter the Arena')),
      ],
    ),
  );
}

class Identity extends StatelessWidget {
  const Identity(this.name, {super.key, this.size = 42, this.tint = gold});
  final String name;
  final double size;
  final Color tint;
  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: size / 2,
    backgroundColor: tint.withValues(alpha: .14),
    child: Text(
      name
          .trim()
          .split(RegExp(r'\s+'))
          .where((s) => s.isNotEmpty)
          .take(2)
          .map((s) => s.characters.first.toUpperCase())
          .join(),
      style: type(size * .36, color: tint, weight: 800),
    ),
  );
}
