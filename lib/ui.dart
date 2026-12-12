import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'models.dart';

const sky = Color(0xFF0B0F25);
const panel = Color(0xFF161C38);
const border = Color(0xFF2C3456);
const gold = Color(0xFFFFD379);
const lilac = Color(0xFFBCB3FF);
const mint = Color(0xFF7BE4C2);
const muted = Color(0xFFB1BAD6);
const rose = Color(0xFFFF9CA4);
const snow = Color(0xFFF7F7FF);

TextStyle type(
  double size, {
  Color color = snow,
  int weight = 600,
  double? spacing,
}) => TextStyle(
  fontSize: size,
  color: color,
  fontFamily: 'Manrope',
  height: 1.3,
  fontVariations: [FontVariation('wght', weight.toDouble())],
  fontWeight: FontWeight.values[(weight ~/ 100) - 1],
  letterSpacing: spacing ?? (size >= 24 ? -.7 : 0),
);

ThemeData lumaTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: lilac,
    brightness: Brightness.dark,
  ).copyWith(primary: gold, onPrimary: sky, surface: panel, error: rose);
  final input = OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: border),
  );
  return ThemeData(
    fontFamily: 'Manrope',
    colorScheme: scheme,
    scaffoldBackgroundColor: sky,
    appBarTheme: AppBarTheme(
      systemOverlayStyle: SystemUiOverlayStyle.light,
      backgroundColor: sky,
      scrolledUnderElevation: 0,
      foregroundColor: snow,
      centerTitle: true,
      titleTextStyle: type(18, weight: 800),
    ),
    textTheme: TextTheme(
      bodyMedium: type(14),
      bodyLarge: type(16),
      bodySmall: type(12),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: const Color(0xFF333A60),
      contentTextStyle: type(14),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: false,
      filled: true,
      fillColor: panel,
      prefixIconColor: muted,
      suffixIconColor: muted,
      labelStyle: type(14, color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
      border: input,
      enabledBorder: input,
      focusedBorder: input.copyWith(
        borderSide: const BorderSide(color: lilac, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: gold,
        foregroundColor: sky,
        minimumSize: const Size(0, 56),
        disabledBackgroundColor: border,
        disabledForegroundColor: muted,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: type(16, weight: 800),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: lilac,
        textStyle: type(14, weight: 800),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 76,
      backgroundColor: const Color(0xFF10152D),
      indicatorColor: const Color(0xFF383253),
      iconTheme: WidgetStateProperty.resolveWith(
        (s) => IconThemeData(
          color: s.contains(WidgetState.selected) ? gold : muted,
          size: 23,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) => type(
          11,
          weight: 800,
          color: s.contains(WidgetState.selected) ? gold : muted,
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

void message(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

class Mark extends StatelessWidget {
  const Mark({super.key, this.size = 25});
  final double size;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.auto_awesome_rounded, size: size * .98, color: gold),
      const SizedBox(width: 7),
      Text('Luma', style: type(size, weight: 800, spacing: -1)),
    ],
  );
}

class Eyebrow extends StatelessWidget {
  const Eyebrow(this.label, {super.key, this.color = lilac});
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Text(
    label.toUpperCase(),
    style: type(11, color: color, weight: 800, spacing: 1.55),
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
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 22),
                  const SizedBox(width: 10),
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
    this.padding = const EdgeInsets.all(18),
    this.radius = 22,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color color, line;
  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: BoxDecoration(
      border: Border.all(color: line),
      color: color,
      borderRadius: BorderRadius.circular(radius),
    ),
    child: child,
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
  const Scene({super.key, this.end = sky, this.ratio = 1.62});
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
            'images/luma.png',
            cacheWidth: 1080,
            fit: BoxFit.cover,
            alignment: const Alignment(.25, -.65),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  end.withValues(alpha: 0),
                  end.withValues(alpha: .12),
                  end,
                ],
                stops: const [.48, .66, 1],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class ObjectIcon extends StatelessWidget {
  const ObjectIcon(this.item, {super.key, this.size = 60});
  final Target item;
  final double size;
  @override
  Widget build(BuildContext context) {
    final i = item.sprite;
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          children: [
            Positioned(
              left: -(i % 3) * size,
              top: -(i ~/ 3) * size,
              width: size * 3,
              height: size * 3,
              child: Image.asset(
                'images/targets.png',
                cacheWidth: 720,
                fit: BoxFit.fill,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Waiting extends StatelessWidget {
  const Waiting({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: CircularProgressIndicator(strokeWidth: 2.5));
}

class Problem extends StatelessWidget {
  const Problem(
    this.detail,
    this.retry, {
    super.key,
    this.action = 'Réessayer',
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
          Icon(icon, color: lilac, size: 46),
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
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 40),
    child: Column(
      children: [
        CircleAvatar(
          radius: 34,
          backgroundColor: panel,
          child: Icon(icon, color: gold, size: 32),
        ),
        const SizedBox(height: 18),
        Text(title, style: type(19, weight: 800), textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(
          subtitle,
          style: type(14, color: muted),
          textAlign: TextAlign.center,
        ),
        if (play != null)
          TextButton(onPressed: play, child: const Text('Choisir mes objets')),
      ],
    ),
  );
}

class Identity extends StatelessWidget {
  const Identity(this.name, {super.key, this.size = 42, this.tint = lilac});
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
