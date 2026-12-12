import 'package:flutter/material.dart';

import 'models.dart';
import 'star_map.dart';
import 'ui.dart';

typedef Pattern = ({String title, String guide, List<StarPosition> points});

const patterns = <Pattern>[
  (
    title: 'Le Sommet',
    guide: 'Place l’objet du milieu plus haut que les deux autres.',
    points: [
      StarPosition(.12, .86),
      StarPosition(.5, .1),
      StarPosition(.88, .86),
    ],
  ),
  (
    title: 'Le Croissant',
    guide: 'Fais descendre l’objet central sous ses voisins.',
    points: [
      StarPosition(.12, .14),
      StarPosition(.5, .9),
      StarPosition(.88, .14),
    ],
  ),
  (
    title: 'La Ceinture',
    guide: 'Dispose les trois objets sur une ligne horizontale.',
    points: [StarPosition(.1, .5), StarPosition(.5, .5), StarPosition(.9, .5)],
  ),
  (
    title: 'La Comète',
    guide: 'Forme une diagonale avec les trois objets.',
    points: [StarPosition(.1, .9), StarPosition(.5, .5), StarPosition(.9, .1)],
  ),
  (
    title: 'Le Phare',
    guide: 'Aligne les trois objets verticalement au centre du cadre.',
    points: [StarPosition(.5, 0), StarPosition(.5, .5), StarPosition(.5, 1)],
  ),
];

class SkyCollection extends StatelessWidget {
  const SkyCollection(this.unlocked, {super.key});
  final List<String> unlocked;

  void open(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(child: CenterPageSheet(unlocked)),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Voir les constellations et les indices',
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => open(context),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: Text('Mon ciel', style: type(18, weight: 800))),
                Text(
                  '${unlocked.length} / ${patterns.length}',
                  style: type(14, color: gold, weight: 800),
                ),
                const Icon(Icons.chevron_right_rounded, color: muted),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final shape in patterns)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: _Emblem(shape, unlocked.contains(shape.title)),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _Emblem extends StatelessWidget {
  const _Emblem(this.shape, this.obtained);
  final Pattern shape;
  final bool obtained;

  @override
  Widget build(BuildContext context) => Semantics(
    label: shape.title,
    child: Surface(
      padding: const EdgeInsets.all(5),
      radius: 15,
      color: obtained ? const Color(0xFF302A3B) : const Color(0xFF1B2140),
      line: obtained ? gold.withValues(alpha: .65) : border,
      child: SizedBox(
        height: 40,
        child: CustomPaint(
          painter: Constellation(
            shape.points,
            1,
            color: obtained ? gold : const Color(0xFF8993BC),
          ),
        ),
      ),
    ),
  );
}

class CenterPageSheet extends StatelessWidget {
  const CenterPageSheet(this.unlocked, {super.key});
  final List<String> unlocked;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Mon ciel', style: type(26, weight: 800)),
        const SizedBox(height: 8),
        Text(
          'Chaque étoile reprend la position d’un objet dans ta photo. Essaie de reproduire ces cinq formes.',
          style: type(14, color: muted),
        ),
        const SizedBox(height: 12),
        for (final p in patterns)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              children: [
                SizedBox(
                  width: 74,
                  child: _Emblem(p, unlocked.contains(p.title)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.title, style: type(16, weight: 800)),
                      const SizedBox(height: 4),
                      Text(p.guide, style: type(13, color: muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                if (unlocked.contains(p.title))
                  const Icon(
                    Icons.check_circle_rounded,
                    color: mint,
                    size: 20,
                    semanticLabel: 'Obtenue',
                  ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        ActionButton('Fermer', () => Navigator.pop(context)),
      ],
    ),
  );
}
