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
  });
  final AuthService service;
  final GameApi? gameApi;
  final Player player;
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
                style: type(21, weight: 800),
                textAlign: TextAlign.center,
              ),
              Text(widget.player.email, style: type(14, color: muted)),
              const SizedBox(height: 15),
              const Divider(),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Sons du jeu'),
                secondary: const Icon(Icons.volume_up_rounded),
                value: effects.audio,
                onChanged: effects.soundSetting,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Notifications'),
                subtitle: const Text('Résumé en fin de partie'),
                secondary: const Icon(Icons.notifications_outlined),
                value: effects.notices,
                onChanged: (value) async {
                  final enabled = await effects.notificationSetting(value);
                  if (!enabled && sheet.mounted) {
                    await showDialog<void>(
                      context: sheet,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Notifications désactivées'),
                        content: const Text(
                          'Tu peux les autoriser dans les paramètres Android.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Fermer'),
                          ),
                          TextButton(
                            onPressed: () {
                              Navigator.pop(ctx);
                              openAppSettings();
                            },
                            child: const Text('Paramètres'),
                          ),
                        ],
                      ),
                    );
                  }
                },
              ),
              const Divider(),
              const SizedBox(height: 12),
              Text(
                isLocal
                    ? 'Mode local • Firebase Emulator Suite'
                    : 'Luma • Firebase',
                style: type(12, color: muted),
              ),
              TextButton.icon(
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Se déconnecter'),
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
                        action: 'Accueil',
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
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home_rounded),
          label: 'Accueil',
        ),
        NavigationDestination(
          icon: Icon(Icons.center_focus_strong_rounded),
          label: 'Jouer',
        ),
        NavigationDestination(
          icon: Icon(Icons.emoji_events_outlined),
          selectedIcon: Icon(Icons.emoji_events_rounded),
          label: 'Classement',
        ),
        NavigationDestination(
          icon: Icon(Icons.history_rounded),
          label: 'Journal',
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
          const Mark(size: 28),
          IconButton(
            tooltip: 'Profil et préférences',
            padding: EdgeInsets.zero,
            onPressed: settings,
            icon: Identity(player.name),
          ),
        ],
      ),
      const SizedBox(height: 21),
      Text('Bonjour, ${player.name}', style: type(26, weight: 800)),
      const SizedBox(height: 16),
      if (failed)
        Text(
          'Classement indisponible pour le moment.',
          style: type(14, color: rose),
        )
      else
        Row(
          children: [
            Expanded(
              child: Stat(
                Icons.auto_awesome_rounded,
                gold,
                'Points',
                '${score?.points ?? 0}',
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Stat(
                Icons.emoji_events_rounded,
                lilac,
                'Classement',
                rank == 0 ? '—' : '#$rank',
              ),
            ),
          ],
        ),
      const SizedBox(height: 22),
      ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: ColoredBox(
          color: panel,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Scene(end: panel, ratio: 1.86),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Eyebrow('Jeu de vision'),
                    const SizedBox(height: 5),
                    Text('Chasse aux étoiles', style: type(25, weight: 800)),
                    const SizedBox(height: 8),
                    Text(
                      'Photographie trois objets autour de toi pour illuminer une constellation.',
                      style: type(14, color: muted),
                    ),
                    const SizedBox(height: 18),
                    ActionButton('Jouer', play, icon: Icons.camera_alt_rounded),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 22),
      SkyCollection(player.unlocked),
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
    radius: 19,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
    child: Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: color.withValues(alpha: .11),
          child: Icon(icon, color: color, size: 21),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: type(12, color: muted)),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(value, style: type(22, weight: 800)),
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
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 22),
      itemCount: (failed ? 0 : rows.length) + 1,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('Tous les joueurs'),
              const SizedBox(height: 6),
              Text('Classement', style: type(30, weight: 800)),
              const SizedBox(height: 20),
              if (failed)
                const EmptyView(
                  Icons.cloud_off_rounded,
                  'Classement indisponible',
                  'Vérifie ta connexion à Firebase.',
                )
              else if (rows.isEmpty)
                EmptyView(
                  Icons.emoji_events_outlined,
                  'La première place est libre',
                  'Termine une partie pour apparaître ici.',
                  play: play,
                )
              else if (me != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: Row(
                    children: [
                      Expanded(
                        child: Stat(
                          Icons.emoji_events_rounded,
                          lilac,
                          'Mon rang',
                          '#${rankOf(rows, me)}',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Stat(
                          Icons.auto_awesome_rounded,
                          gold,
                          'Mes points',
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
          1 => gold,
          2 => const Color(0xFFCEDBF8),
          3 => const Color(0xFFFFAC88),
          _ => lilac,
        };
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Surface(
            line: s == me ? lilac : border,
            radius: 18,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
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
                        s == me ? '${s.nickname} · Moi' : s.nickname,
                        style: type(15, weight: 800),
                      ),
                      Text(
                        '${s.played} partie${s.played == 1 ? '' : 's'}',
                        style: type(12, color: muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '${s.points} pts',
                  style: type(15, color: gold, weight: 800),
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
    padding: const EdgeInsets.fromLTRB(20, 28, 20, 26),
    itemCount: entries.length + 1,
    itemBuilder: (context, i) {
      if (i == 0) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Eyebrow('Historique'),
            const SizedBox(height: 6),
            Text('Mon journal', style: type(30, weight: 800)),
            const SizedBox(height: 22),
            if (entries.isEmpty)
              EmptyView(
                Icons.auto_stories_outlined,
                'Aucune partie pour le moment',
                'Retrouve ici les scores de tes chasses terminées.',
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
                    r.won
                        ? Icons.auto_awesome_rounded
                        : Icons.timelapse_rounded,
                    size: 21,
                    color: r.won ? gold : lilac,
                  ),
                  const SizedBox(width: 9),
                  Expanded(child: Text(r.name, style: type(16, weight: 800))),
                  Text(
                    '+${r.points} pts',
                    style: type(16, color: gold, weight: 800),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                DateFormat('d MMMM yyyy  •  HH:mm', 'fr').format(entry.date),
                style: type(13, color: muted),
              ),
              if (r.stars.isNotEmpty) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    SizedBox(width: 125, child: StarMap(r, height: 56)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        r.won ? r.constellation : 'Ciel partiel',
                        style: type(15, color: gold, weight: 800),
                      ),
                    ),
                  ],
                ),
              ],
              const Divider(height: 28),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  Text(
                    '${r.found.length}/${r.targets.length} étoiles',
                    style: type(13, color: r.won ? mint : snow),
                  ),
                  Text(
                    '${r.attempts} essai${r.attempts > 1 ? 's' : ''}',
                    style: type(13),
                  ),
                  if (r.bonus > 0)
                    Text('Bonus +${r.bonus}', style: type(13, color: lilac)),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
