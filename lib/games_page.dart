import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'effects.dart';
import 'game_api.dart';
import 'models.dart';
import 'play_page.dart';
import 'ui.dart';

class GamesPage extends StatefulWidget {
  const GamesPage({
    super.key,
    required this.api,
    required this.effects,
    required this.player,
    required this.journal,
  });
  final GameApi api;
  final Effects effects;
  final Player player;
  final VoidCallback journal;

  @override
  State<GamesPage> createState() => _GamesPageState();
}

class _GamesPageState extends State<GamesPage> {
  late Future<Catalog> catalog = widget.api.games();
  void reload() => setState(() => catalog = widget.api.games());

  Future<void> open(
    Game game,
    RoundState round, {
    CoopLobby? lobby,
  }) async {
    final journal = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => PlayPage(
          game: game,
          initial: round,
          api: widget.api,
          effects: widget.effects,
          playerUid: widget.player.uid,
          initialLobby: lobby,
        ),
      ),
    );
    if (!mounted) return;
    if (journal == true) {
      widget.journal();
    } else {
      reload();
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Catalog>(
    future: catalog,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Waiting();
      }
      if (snapshot.hasError) {
        return Problem(
          snapshot.error is ApiError
              ? snapshot.error.toString()
              : 'Unable to load Arena catalog. Check backend server.',
          reload,
        );
      }
      final data = snapshot.requireData;
      if (data.games.isEmpty) {
        return Problem('No hunts available right now.', reload);
      }
      final active = data.active;
      final game = data.games.firstWhere(
        (g) => g.id == active?.gameId,
        orElse: () => data.games.first,
      );
      return SetupPage(
        key: ValueKey(active?.id),
        game: game,
        active: active,
        api: widget.api,
        start: (objects, {required mode, required weapon, required timed, lobby}) async {
          final state = active ??
              await widget.api.start(
                game.id,
                objects,
                mode: mode,
                weapon: weapon,
                timed: timed,
                coopCode: lobby?.code ?? '',
                partySize: lobby?.players.length ?? 1,
              );
          if (mounted) await open(game, state, lobby: lobby);
        },
      );
    },
  );
}

class SetupPage extends StatefulWidget {
  const SetupPage({
    super.key,
    required this.game,
    this.active,
    this.api,
    required this.start,
  });
  final Game game;
  final RoundState? active;
  final GameApi? api;
  final Future<void> Function(
    List<String> targets, {
    required String mode,
    required String weapon,
    required bool timed,
    CoopLobby? lobby,
  }) start;
  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  late final List<String> chosen =
      widget.active?.targets.toList() ??
      widget.game.targets.skip(3).take(3).map((t) => t.id).toList();
  String mode = 'solo';
  String weapon = 'bow';
  bool timed = false;
  bool sending = false;
  bool loadingLobbies = false;
  List<LobbySummary> openLobbies = const [];
  List<String> lanHosts = const [];
  final codeController = TextEditingController();

  @override
  void dispose() {
    codeController.dispose();
    super.dispose();
  }

  Future<void> refreshLobbies() async {
    final api = widget.api;
    if (api == null || loadingLobbies) return;
    setState(() => loadingLobbies = true);
    try {
      final res = await api.lobbies();
      if (mounted) {
        setState(() {
          openLobbies = res.lobbies;
          lanHosts = res.hosts;
        });
      }
    } catch (_) {
      if (mounted) message(context, 'Could not fetch local Wi-Fi lobbies.');
    } finally {
      if (mounted) setState(() => loadingLobbies = false);
    }
  }

  Future<void> launchSolo() async {
    if (sending) return;
    setState(() => sending = true);
    try {
      await widget.start(
        List.of(chosen),
        mode: widget.active?.mode ?? 'solo',
        weapon: weapon,
        timed: timed,
      );
    } catch (e) {
      if (mounted) {
        message(context, e is ApiError ? e.message : 'Unable to start hunt.');
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> hostCoop() async {
    final api = widget.api;
    if (api == null || sending || chosen.length != widget.game.targetCount) return;
    setState(() => sending = true);
    try {
      final lobby = await api.createLobby(
        List.of(chosen),
        weapon: weapon,
        timed: timed,
      );
      await widget.start(
        List.of(chosen),
        mode: 'coop',
        weapon: weapon,
        timed: timed,
        lobby: lobby,
      );
    } catch (e) {
      if (mounted) {
        message(context, e is ApiError ? e.message : 'Could not host co-op lobby.');
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  Future<void> joinCoop(String code) async {
    final api = widget.api;
    final clean = code.trim().toUpperCase();
    if (api == null || sending || clean.isEmpty) return;
    setState(() => sending = true);
    try {
      final lobby = await api.joinLobby(clean, weapon: weapon);
      await widget.start(
        lobby.targets,
        mode: 'coop',
        weapon: weapon,
        timed: lobby.timed,
        lobby: lobby,
      );
    } catch (e) {
      if (mounted) {
        message(context, e is ApiError ? e.message : 'Could not join lobby $clean.');
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  void toggle(Target item) {
    if (sending) return;
    if (!chosen.contains(item.id) && chosen.length >= widget.game.targetCount) {
      message(context, 'Deselect a relic catalyst first to swap.');
      return;
    }
    setState(() {
      if (!chosen.remove(item.id)) chosen.add(item.id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final active = widget.active;
    final ready = chosen.length == game.targetCount;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Eyebrow(active == null ? 'Prepare for Battle' : 'Active Hunt'),
            ),
            const Icon(Icons.camera_alt_outlined, size: 16, color: muted),
            const SizedBox(width: 5),
            Text('${game.maxShots} AI scans', style: type(12, color: muted)),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          game.name,
          style: type(24, weight: 800, color: brightGold, serif: true),
        ),
        const SizedBox(height: 6),
        Text(
          active == null
              ? 'Choose Solo or Local Wi-Fi Co-op, equip your weapon, and attune 3 room catalysts for the AI camera.'
              : 'Your encounter is saved. Resume your battle against Veyr.',
          style: type(13, color: muted),
        ),
        const SizedBox(height: 16),
        if (active != null) ...[
          Surface(
            child: Column(
              children: [
                const Scene(end: panel, ratio: 2.1),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final t in active.targets)
                      Expanded(
                        child: Column(
                          children: [
                            ObjectIcon(game.object(t), size: 50),
                            const SizedBox(height: 4),
                            Text(
                              game.object(t).name,
                              textAlign: TextAlign.center,
                              style: type(12),
                            ),
                            const SizedBox(height: 4),
                            Icon(
                              active.found.contains(t)
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked,
                              color: active.found.contains(t) ? mint : muted,
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const Divider(height: 26),
                Text(
                  'Boss HP: ${active.bossHp}/${active.bossMaxHp} • ${active.points} Runes',
                  textAlign: TextAlign.center,
                  style: type(14, color: brightGold, weight: 800),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          ActionButton(
            'Resume Hunt',
            launchSolo,
            busy: sending,
            icon: Icons.play_arrow_rounded,
          ),
        ] else ...[
          // Solo vs Local Wi-Fi Co-op Selector
          Row(
            children: [
              Expanded(
                child: _ModeCard(
                  title: 'Solo Hunt',
                  subtitle: 'Face Veyr alone',
                  icon: Icons.person_rounded,
                  selected: mode == 'solo',
                  onTap: () => setState(() => mode = 'solo'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ModeCard(
                  title: 'Wi-Fi Co-op',
                  subtitle: '2–4 friends LAN',
                  icon: Icons.groups_rounded,
                  selected: mode == 'coop',
                  onTap: () {
                    setState(() => mode = 'coop');
                    refreshLobbies();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Weapon Selection
          Text('Primary Armament', style: type(15, weight: 800, color: brightGold)),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _WeaponChip('bow', 'Eclipse Bow', Icons.gps_fixed_rounded, weapon, (w) => setState(() => weapon = w)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _WeaponChip('fire', 'Cinder Flame', Icons.local_fire_department_rounded, weapon, (w) => setState(() => weapon = w)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _WeaponChip('blade', 'Rune Blade', Icons.shield_moon_rounded, weapon, (w) => setState(() => weapon = w)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Surface(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Timed Eclipse Trial (180s)', style: type(14, weight: 700)),
              subtitle: Text('Fell Veyr before the eclipse fades for +200 Runes', style: type(12, color: muted)),
              secondary: const Icon(Icons.timer_rounded, color: ember),
              value: timed,
              onChanged: (v) => setState(() => timed = v),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text('Room Catalysts (AI Vision)', style: type(15, weight: 800, color: brightGold)),
              ),
              TextButton(
                onPressed: sending ? null : () => setState(chosen.clear),
                child: const Text('Clear'),
              ),
              Text(
                '${chosen.length}/${game.targetCount}',
                style: type(14, color: brightGold, weight: 800),
              ),
            ],
          ),
          GridView.count(
            crossAxisCount: 3,
            mainAxisSpacing: 9,
            crossAxisSpacing: 9,
            physics: const NeverScrollableScrollPhysics(),
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            childAspectRatio: MediaQuery.textScalerOf(context).scale(14) > 18
                ? .72
                : .92,
            children: [
              for (final t in game.targets)
                ObjectTile(t, chosen.contains(t.id), () => toggle(t)),
            ],
          ),
          const SizedBox(height: 16),
          if (mode == 'solo')
            ActionButton(
              ready ? 'Enter AR Arena' : 'Select ${game.targetCount} Catalysts',
              ready ? launchSolo : null,
              busy: sending,
              icon: Icons.center_focus_strong_rounded,
            )
          else ...[
            ActionButton(
              ready ? 'Host Wi-Fi Co-op Lobby' : 'Select ${game.targetCount} Catalysts',
              ready ? hostCoop : null,
              busy: sending,
              icon: Icons.wifi_tethering_rounded,
            ),
            const SizedBox(height: 12),
            Surface(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text('Join Friend on Same Wi-Fi', style: type(15, weight: 800)),
                      ),
                      IconButton(
                        tooltip: 'Refresh Wi-Fi Lobbies',
                        onPressed: loadingLobbies ? null : refreshLobbies,
                        icon: const Icon(Icons.refresh_rounded, color: arcane),
                      ),
                    ],
                  ),
                  if (lanHosts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Host LAN IP: ${lanHosts.first}  •  Server: ${ServerConfig.host}',
                        style: type(11, color: arcane),
                      ),
                    ),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: codeController,
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(
                            labelText: 'Lobby Code',
                            prefixIcon: Icon(Icons.key_rounded),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: sending ? null : () => joinCoop(codeController.text),
                        child: const Text('Join'),
                      ),
                    ],
                  ),
                  if (openLobbies.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    for (final l in openLobbies)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.groups_rounded, color: brightGold),
                        title: Text('${l.hostName} • Code ${l.code}'),
                        subtitle: Text('${l.playerCount}/4 Tarnished • ${l.status}'),
                        trailing: TextButton(
                          onPressed: sending ? null : () => joinCoop(l.code),
                          child: const Text('Join'),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Camera scans are sent via HTTP JSON to the backend YOLOX-S AI to map room cover & validate catalysts.',
            textAlign: TextAlign.center,
            style: type(12, color: muted),
          ),
        ],
      ],
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String title, subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(16),
    child: AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: selected ? const Color(0xFF261E17) : panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: selected ? brightGold : border, width: selected ? 1.5 : 1),
      ),
      child: Row(
        children: [
          Icon(icon, color: selected ? brightGold : muted, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: type(14, weight: 800, color: selected ? brightGold : snow)),
                Text(subtitle, style: type(11, color: muted)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _WeaponChip extends StatelessWidget {
  const _WeaponChip(this.id, this.label, this.icon, this.current, this.onPick);
  final String id, label, current;
  final IconData icon;
  final ValueChanged<String> onPick;
  @override
  Widget build(BuildContext context) {
    final active = id == current;
    return InkWell(
      onTap: () => onPick(id),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF251D17) : panel,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: active ? gold : border),
        ),
        child: Column(
          children: [
            Icon(icon, color: active ? brightGold : muted, size: 20),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label, style: type(11, weight: 800, color: active ? brightGold : snow)),
            ),
          ],
        ),
      ),
    );
  }
}

class ObjectTile extends StatelessWidget {
  const ObjectTile(this.target, this.picked, this.tap, {super.key});
  final Target target;
  final bool picked;
  final VoidCallback tap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: picked,
    button: true,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: tap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: picked ? const Color(0xFF271F18) : panel,
            border: Border.all(
              color: picked ? brightGold : border,
              width: picked ? 1.6 : 1,
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Stack(
            children: [
              Positioned.fill(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 10, 6, 8),
                  child: Column(
                    children: [
                      Expanded(
                        child: Center(
                          child: FittedBox(child: ObjectIcon(target, size: 54)),
                        ),
                      ),
                      const SizedBox(height: 4),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          target.name,
                          style: type(
                            12,
                            weight: 800,
                            color: picked ? brightGold : snow,
                          ),
                        ),
                      ),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          target.power,
                          style: type(10, color: muted),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (picked)
                const Positioned(
                  right: 6,
                  top: 6,
                  child: CircleAvatar(
                    radius: 9,
                    backgroundColor: brightGold,
                    child: Icon(Icons.check_rounded, size: 13, color: obsidian),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
