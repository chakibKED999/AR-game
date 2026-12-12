import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'camera_panel.dart';
import 'effects.dart';
import 'game_api.dart';
import 'models.dart';
import 'star_map.dart';
import 'ui.dart';

class PlayPage extends StatefulWidget {
  const PlayPage({
    super.key,
    required this.initial,
    required this.game,
    required this.api,
    required this.effects,
  });
  final RoundState initial;
  final Game game;
  final GameApi api;
  final Effects effects;
  @override
  State<PlayPage> createState() => _PlayPageState();
}

class _PlayPageState extends State<PlayPage> {
  late RoundState round = widget.initial;
  Uint8List? photo;
  Shot? result;
  bool busy = false;

  void again() => setState(() {
    photo = null;
    result = null;
  });

  Future<void> analyze() async {
    if (busy || photo == null || result != null) return;
    setState(() => busy = true);
    try {
      final shot = await widget.api.send(round.id, photo!);
      if (!mounted) return;
      setState(() {
        result = shot;
        round = shot.state;
      });
      unawaited(widget.effects.play(shot));
      if (round.ended) unawaited(widget.effects.report(round));
    } catch (e) {
      if (mounted) {
        message(
          context,
          e is ApiError ? e.message : 'Analyse interrompue. Réessaie.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> finish() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          round.attempts == 0 ? 'Annuler la partie ?' : 'Terminer la partie ?',
        ),
        content: Text(
          round.attempts == 0
              ? 'Aucune photo analysée. Cette partie ne figurera pas dans ton journal.'
              : 'Tu conserveras tes ${round.points} points. Pour reprendre plus tard, utilise la flèche de retour.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Continuer'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
    if (quit != true || !mounted) return;
    setState(() => busy = true);
    try {
      final state = await widget.api.finish(round.id);
      if (!mounted) return;
      if (state.attempts == 0) {
        Navigator.pop(context);
        return;
      }
      unawaited(widget.effects.report(state));
      setState(() {
        round = state;
        photo = null;
        result = null;
      });
    } catch (e) {
      if (mounted) {
        message(
          context,
          e is ApiError ? e.message : 'Impossible de terminer la partie.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final shot = result;
    final bytes = photo;
    final ended = round.ended;
    final remaining = round.targets.where((id) => !round.found.contains(id));
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: ended ? 'Retour' : 'Mettre en pause',
            onPressed: busy ? null : () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text(
            ended ? 'Résultat' : '${round.points} pts',
            style: type(19, color: gold, weight: 800),
          ),
          actions: [
            if (!ended)
              TextButton(
                onPressed: busy ? null : finish,
                child: Text(round.attempts == 0 ? 'Annuler' : 'Terminer'),
              ),
          ],
        ),
        body: SafeArea(
          child: CenterPage(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: ended
                  ? ResultView(
                      round: round,
                      game: game,
                      photo: bytes,
                      shot: shot,
                      replay: () => Navigator.pop(context, false),
                      journal: () => Navigator.pop(context, true),
                    )
                  : Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '${round.found.length}/${round.targets.length} étoiles',
                              style: type(14, weight: 800),
                            ),
                            Text(
                              'Essai ${math.min(round.attempts + (shot == null ? 1 : 0), game.maxShots)}/${game.maxShots}',
                              style: type(14, color: muted),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            for (final id in round.targets)
                              Expanded(
                                child: TargetStatus(
                                  game.object(id),
                                  round.found.contains(id),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (bytes == null) ...[
                          if (remaining.isNotEmpty &&
                              MediaQuery.sizeOf(context).height > 590)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Text(
                                game.object(remaining.first).hint,
                                textAlign: TextAlign.center,
                                style: type(13, color: muted),
                              ),
                            ),
                          Expanded(
                            child: CameraPanel(
                              onPhoto: (data) => setState(() => photo = data),
                            ),
                          ),
                        ] else ...[
                          Expanded(child: PhotoView(bytes, shot)),
                          const SizedBox(height: 14),
                          if (shot == null) ...[
                            ActionButton(
                              busy ? 'Analyse…' : 'Analyser la photo',
                              analyze,
                              busy: busy,
                              icon: Icons.center_focus_strong_rounded,
                            ),
                            TextButton(
                              onPressed: busy ? null : again,
                              child: const Text('Reprendre la photo'),
                            ),
                          ] else ...[
                            ShotCaption(shot, game),
                            const SizedBox(height: 16),
                            ActionButton(
                              shot.hits.isEmpty ? 'Réessayer' : 'Continuer',
                              again,
                              icon: Icons.camera_alt_rounded,
                            ),
                            const SizedBox(height: 14),
                          ],
                        ],
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class TargetStatus extends StatelessWidget {
  const TargetStatus(this.target, this.found, {super.key});
  final Target target;
  final bool found;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: target.hint,
    child: Column(
      children: [
        SizedBox(
          height: 47,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: found ? .4 : 1,
                child: ObjectIcon(target, size: 47),
              ),
              if (found)
                const CircleAvatar(
                  radius: 12,
                  backgroundColor: mint,
                  child: Icon(Icons.check_rounded, color: sky, size: 18),
                ),
            ],
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(target.name, style: type(12, color: found ? mint : snow)),
        ),
      ],
    ),
  );
}

class PhotoView extends StatelessWidget {
  const PhotoView(this.bytes, this.shot, {super.key});
  final Uint8List bytes;
  final Shot? shot;
  @override
  Widget build(BuildContext context) => Center(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Stack(
        children: [
          Image.memory(bytes, fit: BoxFit.contain, gaplessPlayback: true),
          if (shot != null)
            Positioned.fill(child: CustomPaint(painter: Boxes(shot!))),
        ],
      ),
    ),
  );
}

class Boxes extends CustomPainter {
  const Boxes(this.shot);
  final Shot shot;
  @override
  void paint(Canvas canvas, Size size) {
    for (final d in shot.detections) {
      final b = d.box;
      final rect = Rect.fromLTRB(
        b[0] * size.width,
        b[1] * size.height,
        b[2] * size.width,
        b[3] * size.height,
      );
      final color = shot.hits.contains(d.id) ? mint : lilac;
      final outline = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(8)),
        outline,
      );
      final text = TextPainter(
        text: TextSpan(
          text: '${(100 * d.confidence).round()} %',
          style: type(11, color: sky, weight: 800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final label = Rect.fromLTWH(
        math.min(rect.left, math.max(0, size.width - text.width - 12)),
        math.min(rect.top, math.max(0, size.height - 21)),
        text.width + 12,
        21,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(label, const Radius.circular(6)),
        Paint()..color = color,
      );
      text.paint(canvas, label.topLeft + const Offset(6, 3));
    }
  }

  @override
  bool shouldRepaint(Boxes oldDelegate) => shot != oldDelegate.shot;
}

class ShotCaption extends StatelessWidget {
  const ShotCaption(this.shot, this.game, {super.key});
  final Shot shot;
  final Game game;
  @override
  Widget build(BuildContext context) {
    final hit = shot.hits.isNotEmpty;
    final ids = hit ? shot.hits : shot.detections.map((d) => d.id);
    final names = ids.map((id) => game.object(id).name).join(' · ');
    return Column(
      children: [
        Text(
          hit
              ? '+${shot.awarded} pts${shot.extra > 0 ? '  •  Combo !' : ''}'
              : 'Pas de nouvelle étoile',
          textAlign: TextAlign.center,
          style: type(20, color: hit ? mint : rose, weight: 800),
        ),
        const SizedBox(height: 5),
        Text(
          names.isEmpty ? 'Rapproche-toi et cadre bien l’objet.' : names,
          textAlign: TextAlign.center,
          style: type(14, color: muted),
        ),
      ],
    );
  }
}

class ResultView extends StatelessWidget {
  const ResultView({
    super.key,
    required this.round,
    required this.game,
    this.photo,
    this.shot,
    required this.replay,
    required this.journal,
  });
  final RoundState round;
  final Game game;
  final Uint8List? photo;
  final Shot? shot;
  final VoidCallback replay, journal;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.only(bottom: 18),
    children: [
      StarMap(round, animate: true),
      if (round.won) Center(child: Eyebrow(round.constellation, color: gold)),
      const SizedBox(height: 4),
      Text(
        round.won ? 'Constellation complète !' : 'Chasse terminée',
        textAlign: TextAlign.center,
        style: type(25, weight: 800),
      ),
      const SizedBox(height: 5),
      Text(
        '+${round.points} pts',
        textAlign: TextAlign.center,
        style: type(38, color: gold, weight: 800),
      ),
      const SizedBox(height: 16),
      Surface(
        child: Column(
          children: [
            Row(
              children: [
                for (final id in round.targets)
                  Expanded(
                    child: TargetStatus(
                      game.object(id),
                      round.found.contains(id),
                    ),
                  ),
              ],
            ),
            const Divider(height: 28),
            Text(
              '${round.attempts} essai${round.attempts > 1 ? 's' : ''}  •  ${round.found.length} / ${round.targets.length} étoiles',
              style: type(15, color: muted),
            ),
            if (round.bonus > 0)
              Text(
                'Dont ${round.bonus} points de combo',
                style: type(14, color: gold),
              ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      ActionButton('Rejouer', replay, icon: Icons.replay_rounded),
      TextButton(onPressed: journal, child: const Text('Voir mon journal')),
      if (photo != null && shot != null) ...[
        const SizedBox(height: 10),
        const Eyebrow('Dernière analyse'),
        const SizedBox(height: 12),
        SizedBox(height: 230, child: PhotoView(photo!, shot)),
        const SizedBox(height: 12),
        ShotCaption(shot!, game),
      ],
    ],
  );
}
