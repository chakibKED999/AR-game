import 'package:flutter/material.dart';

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
    required this.journal,
  });
  final GameApi api;
  final Effects effects;
  final VoidCallback journal;

  @override
  State<GamesPage> createState() => _GamesPageState();
}

class _GamesPageState extends State<GamesPage> {
  late Future<Catalog> catalog = widget.api.games();
  void reload() => setState(() => catalog = widget.api.games());

  Future<void> open(Game game, RoundState round) async {
    final journal = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (context) => PlayPage(
          game: game,
          initial: round,
          api: widget.api,
          effects: widget.effects,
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
              : 'Impossible de lire les jeux. Vérifie le serveur.',
          reload,
        );
      }
      final data = snapshot.requireData;
      if (data.games.isEmpty) {
        return Problem('Aucun jeu disponible pour le moment.', reload);
      }
      final active = data.active;
      // Une seule entrée dans cette version. Le catalogue est fourni par le serveur.
      final game = data.games.firstWhere(
        (g) => g.id == active?.gameId,
        orElse: () => data.games.first,
      );
      return SetupPage(
        key: ValueKey(active?.id),
        game: game,
        active: active,
        start: (objects) async {
          final state = active ?? await widget.api.start(game.id, objects);
          if (mounted) await open(game, state);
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
    required this.start,
  });
  final Game game;
  final RoundState? active;
  final Future<void> Function(List<String>) start;
  @override
  State<SetupPage> createState() => _SetupPageState();
}

class _SetupPageState extends State<SetupPage> {
  late final List<String> chosen =
      widget.active?.targets.toList() ??
      widget.game.targets.skip(3).take(3).map((t) => t.id).toList();
  bool sending = false;

  Future<void> launch() async {
    if (sending) return;
    setState(() => sending = true);
    try {
      await widget.start(List.of(chosen));
    } catch (e) {
      if (mounted) {
        message(
          context,
          e is ApiError ? e.message : 'Impossible de lancer la partie.',
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  void toggle(Target item) {
    if (sending) return;
    if (!chosen.contains(item.id) && chosen.length >= widget.game.targetCount) {
      message(context, 'Retire un objet sélectionné pour le remplacer.');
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
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Eyebrow(
                active == null ? 'Sélection du jeu' : 'Partie en cours',
              ),
            ),
            const Icon(Icons.camera_alt_outlined, size: 17, color: muted),
            const SizedBox(width: 6),
            Text('${game.maxShots} essais', style: type(13, color: muted)),
          ],
        ),
        const SizedBox(height: 6),
        Text(game.name, style: type(28, weight: 800)),
        const SizedBox(height: 9),
        Text(
          active == null
              ? 'Choisis ${game.targetCount} objets. Leur position sur tes photos dessine ta constellation. Chaque objet vaut ${game.base} pts.'
              : 'Ta constellation est sauvegardée. Reprends là où tu t’es arrêté.',
          style: type(14, color: muted),
        ),
        const SizedBox(height: 18),
        if (active != null) ...[
          Surface(
            child: Column(
              children: [
                const Scene(end: panel, ratio: 2.1),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    for (final t in active.targets)
                      Expanded(
                        child: Column(
                          children: [
                            ObjectIcon(game.object(t)),
                            Text(
                              game.object(t).name,
                              textAlign: TextAlign.center,
                              style: type(13),
                            ),
                            const SizedBox(height: 6),
                            Icon(
                              active.found.contains(t)
                                  ? Icons.check_circle_rounded
                                  : Icons.radio_button_unchecked,
                              color: active.found.contains(t) ? mint : muted,
                              size: 19,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const Divider(height: 32),
                Text(
                  '${active.points} points  •  ${game.maxShots - active.attempts} essais restants',
                  textAlign: TextAlign.center,
                  style: type(15, color: gold),
                ),
              ],
            ),
          ),
        ] else ...[
          Row(
            children: [
              Expanded(child: Text('Mes objets', style: type(17, weight: 800))),
              TextButton(
                onPressed: sending ? null : () => setState(chosen.clear),
                child: const Text('Effacer'),
              ),
              Text(
                '${chosen.length}/${game.targetCount}',
                style: type(15, color: gold, weight: 800),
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
                : .95,
            children: [
              for (final t in game.targets)
                ObjectTile(t, chosen.contains(t.id), () => toggle(t)),
            ],
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            const Icon(Icons.bolt_rounded, color: gold, size: 26),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                'Combo  +${game.bonus} pts par objet supplémentaire trouvé sur une même photo.',
                style: type(13, color: gold),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        ActionButton(
          active != null
              ? 'Reprendre la partie'
              : ready
              ? 'Ouvrir la caméra'
              : 'Choisis ${game.targetCount} objets',
          ready ? launch : null,
          busy: sending,
          icon: Icons.center_focus_strong_rounded,
        ),
        const SizedBox(height: 12),
        Text(
          'Seules les photos que tu valides sont envoyées au serveur. Elles sont analysées sans être conservées.',
          textAlign: TextAlign.center,
          style: type(12, color: muted),
        ),
      ],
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
        borderRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: picked ? const Color(0xFF342D34) : panel,
            border: Border.all(
              color: picked ? gold : border,
              width: picked ? 1.6 : 1,
            ),
            borderRadius: BorderRadius.circular(18),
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
                          child: FittedBox(child: ObjectIcon(target, size: 74)),
                        ),
                      ),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          target.name,
                          style: type(
                            13,
                            weight: 800,
                            color: picked ? gold : snow,
                          ),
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
                    backgroundColor: gold,
                    child: Icon(Icons.check_rounded, size: 14, color: sky),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
