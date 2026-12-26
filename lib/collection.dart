import 'package:flutter/material.dart';

import 'ui.dart';

typedef BadgeDef = ({String title, String guide, IconData icon, Color tint});

const bossBadges = <BadgeDef>[
  (
    title: 'Bellbreaker',
    guide: 'Fell Veyr, the Hollow Bell in solo or co-op AR combat.',
    icon: Icons.notifications_off_rounded,
    tint: brightGold,
  ),
  (
    title: 'Relic Seeker',
    guide: 'Scan all 3 real-world room catalysts with the AI camera.',
    icon: Icons.center_focus_strong_rounded,
    tint: arcane,
  ),
  (
    title: 'Solar Speedrunner',
    guide: 'Defeat Veyr within 180s during a Timed Eclipse Trial.',
    icon: Icons.timer_rounded,
    tint: ember,
  ),
  (
    title: 'Oath of Co-op',
    guide: 'Slay Veyr alongside allies on the same local Wi-Fi.',
    icon: Icons.groups_rounded,
    tint: mint,
  ),
  (
    title: 'Imp Slayer',
    guide: 'Banish at least 3 Ash Imps during a single hunt.',
    icon: Icons.whatshot_rounded,
    tint: rose,
  ),
  (
    title: 'Iron Parry',
    guide: 'Parry 2 telegraphed bell slams using the Shield Guard.',
    icon: Icons.shield_rounded,
    tint: gold,
  ),
];

class BossCollection extends StatelessWidget {
  const BossCollection(this.unlocked, {super.key});
  final List<String> unlocked;

  void open(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(child: CompendiumSheet(unlocked)),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'View Elden Ring Mobile badges and boss stages',
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => open(context),
        child: Surface(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Trophies & Great Runes',
                      style: type(17, weight: 800, serif: true, color: brightGold),
                    ),
                  ),
                  Text(
                    '${unlocked.length} / ${bossBadges.length}',
                    style: type(14, color: gold, weight: 800),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: muted),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  for (final b in bossBadges)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: _BadgeEmblem(b, unlocked.contains(b.title)),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _BadgeEmblem extends StatelessWidget {
  const _BadgeEmblem(this.badge, this.obtained);
  final BadgeDef badge;
  final bool obtained;

  @override
  Widget build(BuildContext context) => Semantics(
    label: badge.title,
    child: Container(
      height: 48,
      decoration: BoxDecoration(
        color: obtained
            ? badge.tint.withValues(alpha: .16)
            : const Color(0xFF100E12),
        border: Border.all(
          color: obtained ? badge.tint.withValues(alpha: .8) : border,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        badge.icon,
        color: obtained ? badge.tint : muted.withValues(alpha: .45),
        size: 22,
      ),
    ),
  );
}

class CompendiumSheet extends StatelessWidget {
  const CompendiumSheet(this.unlocked, {super.key});
  final List<String> unlocked;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Veyr, the Hollow Bell',
          style: type(24, weight: 800, color: brightGold, serif: true),
        ),
        const SizedBox(height: 6),
        Text(
          'Scan your room so the AI server maps your doorway and furniture cover. Veyr stalks through 3 escalating stages:',
          style: type(13, color: muted),
        ),
        const SizedBox(height: 12),
        const _StageRow('Stage I • Threshold Stalker', 'Peeks behind your doorway wall and summons Ash Imps.'),
        const _StageRow('Stage II • Bell of Cinders', 'Faster advances & opens the glowing Solar Eclipse weakpoint.'),
        const _StageRow('Stage III • Eclipse Unchained', 'Enraged multi-slams, cover ambushes, and imp swarms.'),
        const Divider(height: 28),
        Text('Trophies', style: type(18, weight: 800, serif: true)),
        const SizedBox(height: 8),
        for (final b in bossBadges)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              children: [
                SizedBox(width: 52, child: _BadgeEmblem(b, unlocked.contains(b.title))),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(b.title, style: type(15, weight: 800)),
                      const SizedBox(height: 2),
                      Text(b.guide, style: type(12, color: muted)),
                    ],
                  ),
                ),
                if (unlocked.contains(b.title))
                  const Icon(Icons.check_circle_rounded, color: mint, size: 20),
              ],
            ),
          ),
        const SizedBox(height: 12),
        ActionButton('Close', () => Navigator.pop(context)),
      ],
    ),
  );
}

class _StageRow extends StatelessWidget {
  const _StageRow(this.title, this.desc);
  final String title, desc;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Surface(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      radius: 12,
      child: Row(
        children: [
          const Icon(Icons.local_fire_department_rounded, color: ember, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: type(13, weight: 800, color: brightGold)),
                Text(desc, style: type(12, color: muted)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
