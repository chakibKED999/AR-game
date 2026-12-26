import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:permission_handler/permission_handler.dart';

import 'auth_service.dart';
import 'collection.dart';
import 'effects.dart';
import 'game_api.dart';
import 'games_page.dart';
import 'models.dart';
import 'star_map.dart';
import 'ui.dart';

class HomePage extends StatefulWidget {
  const HomePage({
    super.key,
    required this.service,
    required this.player,
    this.gameApi,
    this.onHostChanged,
  });
  final AuthService service;
  final GameApi? gameApi;
  final Player player;
  final ValueChanged<String>? onHostChanged;
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int tab = 0;
  late final api = widget.gameApi ?? GameApi(apiUrl, widget.service.token);
  late final scores = widget.service.leaderboard();
  late final history = widget.service.history(widget.player.uid);
  final effects = Effects();

  @override
  void initState() {
    super.initState();
    unawaited(effects.load());
  }

  @override
  void dispose() {
    api.close();
    effects.dispose();
    super.dispose();
  }

  void navigate(int index) => setState(() => tab = index);

  Future<void> editWifiHost(BuildContext sheet) async {
    final controller = TextEditingController(text: ServerConfig.host);
    final applied = await showDialog<String>(
      context: sheet,
      builder: (ctx) => AlertDialog(
        backgroundColor: panel,
        title: Text('Wi-Fi Co-op Server', style: type(18, weight: 800, color: brightGold, serif: true)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Enter the host PC IP for same-Wi-Fi co-op, or 127.0.0.1 for USB.',
              style: type(13, color: muted),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Host IP',
                prefixIcon: Icon(Icons.wifi_rounded),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Reconnect'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (applied != null && applied.isNotEmpty && sheet.mounted) {
      Navigator.pop(sheet);
      widget.onHostChanged?.call(applied);
    }
  }

  void settings() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
        child: ListenableBuilder(
          listenable: effects,
          builder: (context, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Identity(widget.player.name, size: 60),
              const SizedBox(height: 10),
              Text(
                widget.player.name,
                style: type(21, weight: 800, serif: true, color: brightGold),
                textAlign: TextAlign.center,
              ),
              Text(widget.player.email, style: type(13, color: muted)),
              const SizedBox(height: 15),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Combat & AI Sound FX'),
                secondary: const Icon(Icons.volume_up_rounded, color: gold),
                value: effects.audio,
                onChanged: effects.soundSetting,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hunt Notifications'),
                subtitle: const Text('Summary notification after each hunt'),
                secondary: const Icon(Icons.notifications_outlined, color: gold),
                value: effects.notices,
                onChanged: (value) async {
                  final enabled = await effects.notificationSetting(value);
                  if (!enabled && sheet.mounted) {
                    await showDialog<void>(
                      context: sheet,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: panel,
                        title: const Text('Notifications Disabled'),
                        content: const Text(
                          'Enable notifications in Android App Settings to receive hunt recaps.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Close'),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              openAppSettings();
                            },
                            child: const Text('Settings'),
                          ),
                        ],
                      ),
                    );
                  }
                },
              ),
              if (isLocal)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.wifi_rounded, color: arcane),
                  title: const Text('Wi-Fi Co-op Host'),
                  subtitle: Text('Connected to ${ServerConfig.host}'),
                  trailing: TextButton(
                    onPressed: () => editWifiHost(sheet),
                    child: const Text('Change'),
                  ),
                ),
              const Divider(),
              const SizedBox(height: 8),
              Text(
                isLocal
                    ? 'Elden Ring Mobile • Local Server (${ServerConfig.host})'
                    : 'Elden Ring Mobile • Firebase Cloud',
                style: type(12, color: muted),
              ),
              TextButton.icon(
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Sign Out'),
                onPressed: () async {
                  Navigator.pop(sheet);
                  await widget.service.logout();
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: CenterPage(
        child: StreamBuilder<List<Standing>>(
          stream: scores,
          builder: (context, snapshot) {
            final rows = snapshot.data ?? const <Standing>[];
            final me = rows
                .where((s) => s.uid == widget.player.uid)
                .firstOrNull;
            void play() => navigate(1);
            return switch (tab) {
              1 => GamesPage(
                api: api,
                effects: effects,
                player: widget.player,
                journal: () => navigate(3),
              ),
              2 => ScoresPage(
                rows,
                me,
                play,
                failed: snapshot.hasError,
                loading: snapshot.connectionState == ConnectionState.waiting,
              ),
              3 => StreamBuilder<List<HistoryEntry>>(
                stream: history,
                builder: (context, data) => data.hasError
                    ? Problem(
                        authMessage(data.error!),
                        () => navigate(0),
                        action: 'Sanctum',
                      )
                    : !data.hasData
                    ? const Waiting()
                    : JournalPage(data.requireData, play),
              ),
              _ => Dashboard(
                player: widget.player,
                score: me,
                rank: rankOf(rows, me),
                play: play,
                settings: settings,
                failed: snapshot.hasError,
              ),
            };
          },
        ),
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: navigate,
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.castle_outlined),
          selectedIcon: Icon(Icons.castle_rounded),
          label: 'Sanctum',
        ),
        NavigationDestination(
          icon: Icon(Icons.center_focus_strong_rounded),
          label: 'Arena',
        ),
        NavigationDestination(
          icon: Icon(Icons.emoji_events_outlined),
          selectedIcon: Icon(Icons.emoji_events_rounded),
          label: 'Leaderboard',
        ),
        NavigationDestination(
          icon: Icon(Icons.auto_stories_outlined),
          selectedIcon: Icon(Icons.auto_stories_rounded),
          label: 'Chronicle',
        ),
      ],
    ),
  );
}

class Dashboard extends StatelessWidget {
  const Dashboard({
    super.key,
    required this.player,
    required this.score,
    required this.rank,
    required this.play,
    required this.settings,
    this.failed = false,
  });
  final Player player;
  final Standing? score;
  final int rank;
  final VoidCallback play, settings;
  final bool failed;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
    children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Expanded(child: Mark(size: 26)),
          IconButton(
            tooltip: 'Profile & Settings',
            padding: EdgeInsets.zero,
            onPressed: settings,
            icon: Identity(player.name),
          ),
        ],
      ),
      const SizedBox(height: 18),
      Text(
        'Welcome, ${player.name}',
        style: type(24, weight: 800, color: brightGold, serif: true),
      ),
      const SizedBox(height: 14),
      if (failed)
        Text(
          'Leaderboard currently unreachable.',
          style: type(14, color: rose),
        )
      else
        Row(
          children: [
            Expanded(
              child: Stat(
                Icons.flare_rounded,
                brightGold,
                'Total Runes',
                '${score?.points ?? 0}',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Stat(
                Icons.emoji_events_rounded,
                arcane,
                'Global Rank',
                rank == 0 ? '—' : '#$rank',
              ),
            ),
          ],
        ),
      const SizedBox(height: 14),
      Surface(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _MiniStat('Bosses', '${player.stats.bossesSlain}', ember),
            _MiniStat('Imps', '${player.stats.impsSlain}', rose),
            _MiniStat('AI Scans', '${player.stats.scansVerified}', arcane),
            _MiniStat('Parries', '${player.stats.parries}', gold),
          ],
        ),
      ),
      const SizedBox(height: 18),
      Container(
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Scene(end: panel, ratio: 1.82),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Eyebrow('AR Boss Hunt • Solo & Wi-Fi Co-op'),
                  const SizedBox(height: 4),
                  Text(
                    'Veyr, the Hollow Bell',
                    style: type(23, weight: 800, color: brightGold, serif: true),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    'Scan your room with backend AI to anchor doorways & cover, unleash Bow & Flame arts, and survive 3 escalating phases.',
                    style: type(13, color: muted),
                  ),
                  const SizedBox(height: 16),
                  ActionButton(
                    'Enter the Arena',
                    play,
                    icon: Icons.camera_alt_rounded,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 18),
      BossCollection(player.unlocked),
    ],
  );
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value, this.color);
  final String label, value;
  final Color color;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(value, style: type(17, weight: 800, color: color)),
      Text(label, style: type(11, color: muted)),
    ],
  );
}

class Stat extends StatelessWidget {
  const Stat(this.icon, this.color, this.label, this.value, {super.key});
  final IconData icon;
  final Color color;
  final String label, value;
  @override
  Widget build(BuildContext context) => Surface(
    radius: 16,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    child: Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: color.withValues(alpha: .12),
          child: Icon(icon, color: color, size: 20),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: type(11, color: muted)),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value, style: type(21, weight: 800)),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class ScoresPage extends StatelessWidget {
  const ScoresPage(
    this.rows,
    this.me,
    this.play, {
    super.key,
    this.failed = false,
    this.loading = false,
  });
  final List<Standing> rows;
  final Standing? me;
  final VoidCallback play;
  final bool failed, loading;
  @override
  Widget build(BuildContext context) {
    if (loading) return const Waiting();
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 22),
      itemCount: (failed ? 0 : rows.length) + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('Hall of Tarnished'),
              const SizedBox(height: 6),
              Text(
                'Leaderboard',
                style: type(28, weight: 800, color: brightGold, serif: true),
              ),
              const SizedBox(height: 18),
              if (failed)
                const EmptyView(
                  Icons.cloud_off_rounded,
                  'Leaderboard Unavailable',
                  'Check your Firebase connection.',
                )
              else if (rows.isEmpty)
                EmptyView(
                  Icons.emoji_events_outlined,
                  'The Throne Awaits',
                  'Complete a hunt to claim your rank.',
                  play: play,
                )
              else if (me != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Row(
                    children: [
                      Expanded(
                        child: Stat(
                          Icons.emoji_events_rounded,
                          arcane,
                          'My Rank',
                          '#${rankOf(rows, me)}',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Stat(
                          Icons.flare_rounded,
                          brightGold,
                          'My Runes',
                          '${me!.points}',
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        }
        final s = rows[i - 1];
        final rank = rankOf(rows, s);
        final tint = switch (rank) {
          1 => brightGold,
          2 => arcane,
          3 => ember,
          _ => lilac,
        };
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Surface(
            line: s == me ? gold : border,
            radius: 16,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            child: Row(
              children: [
                SizedBox(
                  width: 34,
                  child: Text(
                    '#$rank',
                    style: type(14, color: tint, weight: 800),
                  ),
                ),
                Identity(s.nickname, tint: tint, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s == me ? '${s.nickname} • You' : s.nickname,
                        style: type(15, weight: 800),
                      ),
                      Text(
                        '${s.played} hunt${s.played == 1 ? '' : 's'} • ${s.won} felled',
                        style: type(12, color: muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${s.points} Runes',
                  style: type(14, color: brightGold, weight: 800),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class JournalPage extends StatelessWidget {
  const JournalPage(this.entries, this.play, {super.key});
  final List<HistoryEntry> entries;
  final VoidCallback play;
  @override
  Widget build(BuildContext context) => ListView.builder(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 26),
    itemCount: entries.length + 1,
    itemBuilder: (context, i) {
      if (i == 0) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Eyebrow('Battle Log'),
            const SizedBox(height: 6),
            Text(
              'Chronicle',
              style: type(28, weight: 800, color: brightGold, serif: true),
            ),
            const SizedBox(height: 18),
            if (entries.isEmpty)
              EmptyView(
                Icons.auto_stories_outlined,
                'No Hunts Recorded',
                'Your defeated bosses, AI scans, and Rune rewards appear here.',
                play: play,
              ),
          ],
        );
      }
      final entry = entries[i - 1], r = entry.round;
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Surface(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    r.won ? Icons.workspace_premium_rounded : Icons.timelapse_rounded,
                    size: 21,
                    color: r.won ? brightGold : ember,
                  ),
                  const SizedBox(width: 9),
                  Expanded(child: Text(r.name, style: type(15, weight: 800))),
                  Text(
                    '+${r.points} Runes',
                    style: type(15, color: brightGold, weight: 800),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                DateFormat('MMM d, yyyy  •  HH:mm', 'en').format(entry.date),
                style: type(12, color: muted),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(width: 118, child: StarMap(r, height: 58)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r.won ? 'DEMIGOD FELLED' : 'Stage ${r.phase} Reached',
                          style: type(14, color: r.won ? brightGold : rose, weight: 800),
                        ),
                        Text(
                          '${r.mode.toUpperCase()}${r.timed ? ' • Timed Trial' : ''}',
                          style: type(12, color: muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Divider(height: 24),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  Text(
                    '${r.attempts} scan${r.attempts == 1 ? '' : 's'}',
                    style: type(12, color: arcane),
                  ),
                  Text(
                    '${r.impsSlain} imps slain',
                    style: type(12),
                  ),
                  if (r.bonus > 0)
                    Text('Bonus +${r.bonus}', style: type(12, color: gold)),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
