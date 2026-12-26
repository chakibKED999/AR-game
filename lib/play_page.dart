import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'ar_arena.dart';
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
    this.playerUid = 'me',
    this.initialLobby,
  });
  final RoundState initial;
  final Game game;
  final GameApi api;
  final Effects effects;
  final String playerUid;
  final CoopLobby? initialLobby;
  @override
  State<PlayPage> createState() => _PlayPageState();
}

class _PlayPageState extends State<PlayPage> {
  final _camKey = GlobalKey<CameraPanelState>();
  final _arenaKey = GlobalKey<ArArenaViewState>();

  late RoundState round = widget.initial;
  CoopLobby? lobby;
  WebSocketChannel? _ws;
  StreamSubscription? _wsSub;
  Timer? _soloTimer;
  Timer? _clockTimer;

  Uint8List? photo;
  Shot? result;
  bool busy = false;
  bool finishing = false;

  // Live AR Combat State
  int playerHp = 100;
  int playerMaxHp = 100;
  int playerMana = 100;
  late String weapon = widget.initial.weapon;
  bool shieldUp = false;
  DateTime dodgeUntil = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime staggerUntil = DateTime.fromMillisecondsSinceEpoch(0);
  late int bossHp = widget.initial.bossHp;
  late int bossMaxHp = widget.initial.bossMaxHp;
  late int phase = widget.initial.phase;
  String bossAction = 'peeking';
  double bossX = -0.55;
  double bossZ = -4.4;
  bool weakpointOpen = false;
  late RoomGeometry room = widget.initial.room;
  List<ImpEntity> imps = [];
  int impsSlain = 0;
  int parries = 0;
  int elapsedSec = 0;
  int soloTick = 0;
  int impSeq = 0;
  String? combatCallout;
  Color calloutColor = brightGold;

  bool get isCoop => lobby != null || round.mode == 'coop';

  @override
  void initState() {
    super.initState();
    lobby = widget.initialLobby;
    if (lobby != null) {
      bossHp = lobby!.bossHp;
      bossMaxHp = lobby!.bossMaxHp;
      phase = lobby!.phase;
      room = lobby!.room;
      _connectCoop(lobby!.code);
    } else {
      imps = [
        const ImpEntity(id: 'imp_1', x: -1.1, z: -3.2, hp: 90, maxHp: 90, coverId: 'couch'),
      ];
      _startSoloLoop();
    }
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || round.ended || photo != null) return;
      if (lobby != null && lobby!.status == 'waiting') return;
      setState(() {
        elapsedSec++;
        playerMana = math.min(100, playerMana + 5);
      });
      if (round.timed && elapsedSec >= widget.game.timedLimitSec) {
        _showCallout('Eclipse Timer Expired — Finish Hunt!', rose);
      }
    });
  }

  Future<void> _connectCoop(String code) async {
    try {
      final ch = await widget.api.connectCoop(code);
      if (!mounted) {
        await ch.sink.close();
        return;
      }
      _ws = ch;
      _wsSub = ch.stream.listen(
        (raw) {
          if (!mounted) return;
          try {
            final msg = jsonDecode(raw as String) as Json;
            _handleCoopMessage(msg);
          } catch (_) {}
        },
        onError: (_) {
          if (mounted) _showCallout('Co-op socket interrupted', rose);
        },
      );
    } catch (_) {
      if (mounted) _showCallout('Could not connect Co-op WebSocket', rose);
    }
  }

  void _handleCoopMessage(Json msg) {
    final typeName = msg['type'] as String?;
    if (msg['lobby'] is Json) {
      final next = CoopLobby.fromJson(msg['lobby'] as Json);
      final prevPhase = phase;
      setState(() {
        lobby = next;
        bossHp = next.bossHp;
        bossMaxHp = next.bossMaxHp;
        phase = next.phase;
        bossAction = next.bossAction;
        bossX = next.bossX;
        bossZ = next.bossZ;
        weakpointOpen = next.weakpointOpen;
        imps = next.imps;
        room = next.room;
      });
      if (next.phase > prevPhase) {
        unawaited(widget.effects.playSfx('boss_roar'));
        _showCallout('STAGE ${next.phase} AWAKENS!', ember);
      }
      if (next.status == 'won' && !round.ended && !finishing) {
        _concludeRound(victory: true);
      }
    }
    if (typeName == 'ally_action' && msg['uid'] != widget.playerUid) {
      _arenaKey.currentState?.triggerAllyBeam();
      _showCallout('${msg['nickname']} dealt ${msg['damage']}!', arcane);
    } else if (typeName == 'parry_success') {
      unawaited(widget.effects.playSfx('shield'));
      _showCallout('${msg['nickname']} PARRIED VEYR!', brightGold);
    } else if (typeName == 'boss_attack') {
      _applyIncomingDamage((msg['damage'] as num?)?.toInt() ?? 16);
    }
  }

  void _startSoloLoop() {
    _soloTimer = Timer.periodic(const Duration(milliseconds: 650), (_) {
      if (!mounted || round.ended || photo != null) return;
      soloTick++;
      final now = DateTime.now();
      if (now.isBefore(staggerUntil)) return;

      final speed = 0.22 + (phase - 1) * 0.12;
      final cycle = soloTick % (10 - phase);
      String nextAction = bossAction;
      double nextX = bossX;
      double nextZ = bossZ;
      bool openWeak = phase >= 2;

      if (cycle == 0 || cycle == 1) {
        nextAction = 'peeking';
        nextX = room.peekSide == 'left' ? -0.68 : 0.68;
        nextZ = -4.6;
      } else if (cycle >= 2 && cycle <= 4) {
        nextAction = 'emerging';
        nextX *= 0.55;
        nextZ = math.min(-1.95, nextZ + speed * 2.2);
      } else if (cycle == 5) {
        nextAction = 'telegraph';
        openWeak = true;
        unawaited(widget.effects.playSfx('boss_roar'));
      } else if (cycle == 6) {
        nextAction = 'slam';
        _applyIncomingDamage(12 + phase * 5);
      } else {
        nextAction = 'retreating';
        nextZ = math.max(-4.4, nextZ - speed * 1.8);
        nextX = math.sin(soloTick * 0.7) * 0.85;
      }

      if (soloTick % math.max(5, 11 - phase * 2) == 0 && imps.length < 1 + phase) {
        impSeq++;
        final side = impSeq.isOdd ? -1.05 : 1.05;
        final cId = room.coverBoxes.isNotEmpty
            ? room.coverBoxes[impSeq % room.coverBoxes.length].id
            : 'couch';
        imps = [
          ...imps,
          ImpEntity(
            id: 'imp_$impSeq',
            x: side,
            z: -3.4,
            hp: 90 + (phase - 1) * 35,
            maxHp: 90 + (phase - 1) * 35,
            coverId: cId,
          ),
        ];
      }

      final movedImps = [
        for (final i in imps)
          ImpEntity(
            id: i.id,
            x: i.x,
            z: math.min(-1.4, i.z + 0.14 * phase),
            hp: i.hp,
            maxHp: i.maxHp,
            coverId: i.coverId,
          ),
      ];

      setState(() {
        bossAction = nextAction;
        bossX = nextX;
        bossZ = nextZ;
        weakpointOpen = openWeak;
        imps = movedImps;
      });
    });
  }

  void _applyIncomingDamage(int raw) {
    final now = DateTime.now();
    if (now.isBefore(dodgeUntil)) {
      _showCallout('EVADED!', mint);
      return;
    }
    if (shieldUp) {
      unawaited(widget.effects.playSfx('shield'));
      if (bossAction == 'telegraph' || bossAction == 'slam') {
        parries++;
        if (isCoop) {
          _ws?.sink.add(jsonEncode({'type': 'parry'}));
        } else {
          setState(() {
            bossAction = 'staggered';
            staggerUntil = DateTime.now().add(const Duration(seconds: 3));
            weakpointOpen = true;
          });
        }
        _showCallout('IRON PARRY! STRIKE CORE!', brightGold);
        return;
      }
      setState(() => playerHp = math.max(0, playerHp - (raw ~/ 3)));
      _showCallout('BLOCKED (-${raw ~/ 3} HP)', gold);
    } else {
      unawaited(widget.effects.playSfx('miss'));
      setState(() => playerHp = math.max(0, playerHp - raw));
      _showCallout('STRUCK BY VEYR (-$raw HP)', rose);
    }
    if (playerHp == 0 && !round.ended && !finishing) {
      _concludeRound(victory: false);
    }
  }

  void _showCallout(String text, Color color) {
    if (!mounted) return;
    setState(() {
      combatCallout = text;
      calloutColor = color;
    });
  }

  void _fireWeapon(String w) {
    if (round.ended || busy || finishing) return;
    if (lobby != null && lobby!.status == 'waiting') return;
    if (w == 'fire' && playerMana < 22) {
      _showCallout('Not enough Mana!', arcane);
      return;
    }
    setState(() {
      weapon = w;
      if (w == 'fire') playerMana = math.max(0, playerMana - 22);
    });
    unawaited(widget.effects.playSfx(w == 'fire' ? 'fire' : 'arrow'));
    _arenaKey.currentState?.fireWeapon(w);
  }

  void _handleArenaEvent(ArenaHitEvent ev) {
    if (ev.type == 'miss_swing') {
      _showCallout('Missed — Aim at Veyr or an Imp', muted);
      return;
    }
    if (ev.type != 'hit') return;

    if (ev.target == 'imp') {
      final dmg = ev.weapon == 'fire' ? 85 : 55;
      if (isCoop) {
        _ws?.sink.add(jsonEncode({'type': 'imp_hit', 'impId': ev.impId, 'damage': dmg}));
      } else {
        final nextImps = <ImpEntity>[];
        for (final imp in imps) {
          if (imp.id == ev.impId) {
            final rem = imp.hp - dmg;
            if (rem <= 0) {
              impsSlain++;
              _showCallout('ASH IMP BANISHED! (+25)', ember);
            } else {
              nextImps.add(
                ImpEntity(
                  id: imp.id,
                  x: imp.x,
                  z: imp.z,
                  hp: rem,
                  maxHp: imp.maxHp,
                  coverId: imp.coverId,
                ),
              );
              _showCallout('IMP HIT -$dmg', gold);
            }
          } else {
            nextImps.add(imp);
          }
        }
        setState(() => imps = nextImps);
      }
      return;
    }

    // Boss hit
    var dmg = switch (ev.weapon) {
      'fire' => 65,
      'blade' => 58,
      _ => 48,
    };
    final crit = ev.weakpoint && (weakpointOpen || phase >= 2);
    if (crit) dmg = (dmg * 1.85).round();
    if (DateTime.now().isBefore(staggerUntil)) dmg = (dmg * 1.35).round();

    if (isCoop) {
      _ws?.sink.add(jsonEncode({
        'type': 'attack',
        'weapon': ev.weapon,
        'weakpoint': ev.weakpoint,
      }));
      _showCallout(crit ? 'ECLIPSE CRITICAL -$dmg!' : 'HIT -$dmg', crit ? brightGold : gold);
    } else {
      final nextHp = math.max(0, bossHp - dmg);
      final ratio = bossMaxHp > 0 ? nextHp / bossMaxHp : 0.0;
      final nextPhase = ratio > 0.66 ? 1 : (ratio > 0.33 ? 2 : 3);
      if (nextPhase > phase) {
        unawaited(widget.effects.playSfx('boss_roar'));
        _showCallout('STAGE $nextPhase: ECLIPSE SURGES!', ember);
      } else {
        _showCallout(crit ? 'ECLIPSE CORE -$dmg!' : 'HIT -$dmg', crit ? brightGold : gold);
      }
      setState(() {
        bossHp = nextHp;
        phase = nextPhase;
        if (nextHp == 0) bossAction = 'defeated';
      });
      if (nextHp == 0 && !finishing) {
        _concludeRound(victory: true);
      }
    }
  }

  void _triggerDodge() {
    if (playerMana < 12) return;
    setState(() {
      playerMana = math.max(0, playerMana - 12);
      dodgeUntil = DateTime.now().add(const Duration(milliseconds: 600));
    });
    _arenaKey.currentState?.triggerDodge();
    _showCallout('DODGE ROLL', arcane);
  }

  void _again() => setState(() {
    photo = null;
    result = null;
  });

  Future<void> _analyze() async {
    if (busy || photo == null || result != null) return;
    setState(() => busy = true);
    try {
      final shot = await widget.api.send(round.id, photo!);
      if (!mounted) return;
      final nextRoom = shot.room;
      setState(() {
        result = shot;
        round = shot.state;
        room = nextRoom;
        if (!isCoop) {
          bossHp = math.min(bossHp, shot.state.bossHp);
          phase = math.max(phase, shot.state.phase);
        }
      });
      if (isCoop) {
        _ws?.sink.add(jsonEncode({'type': 'room_sync', 'room': nextRoom.toJson()}));
        if (shot.aiDamage > 0) {
          _ws?.sink.add(jsonEncode({'type': 'ai_scan_hit', 'damage': shot.aiDamage}));
        }
      }
      // Heal crimson flask if bottle/cup catalyst matched
      if (shot.hits.contains('bottle')) {
        setState(() => playerHp = math.min(playerMaxHp, playerHp + 35));
      }
      if (shot.hits.contains('cup')) {
        setState(() => playerMana = 100);
      }
      unawaited(widget.effects.play(shot));
      if (shot.state.won) {
        unawaited(_concludeRound(victory: true));
      }
    } catch (e) {
      if (mounted) {
        message(
          context,
          e is ApiError ? e.message : 'AI analysis interrupted. Retry.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _concludeRound({required bool victory}) async {
    if (finishing) return;
    setState(() => finishing = true);
    try {
      final state = await widget.api.finish(
        round.id,
        victory: victory || bossHp == 0,
        bossHp: victory ? 0 : bossHp,
        impsSlain: impsSlain,
        parries: parries,
        durationSec: elapsedSec,
        coopPlayers: lobby?.players.length ?? 1,
      );
      if (!mounted) return;
      if (state.won) {
        unawaited(widget.effects.playSfx('win'));
      }
      unawaited(widget.effects.report(state));
      setState(() {
        round = state;
        photo = null;
        result = null;
      });
    } catch (e) {
      if (mounted) {
        message(context, e is ApiError ? e.message : 'Could not save hunt result.');
      }
    } finally {
      if (mounted) setState(() => finishing = false);
    }
  }

  Future<void> _confirmEnd() async {
    final quit = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: panel,
        title: Text(
          round.attempts == 0 && impsSlain == 0 ? 'Abandon Hunt?' : 'Conclude Hunt?',
        ),
        content: Text(
          round.attempts == 0 && impsSlain == 0
              ? 'No AI scans or kills recorded yet. This hunt will not enter your Chronicle.'
              : 'Your earned Runes will be recorded to Firebase and the Leaderboard.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep Fighting'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (quit != true || !mounted) return;
    if (round.attempts == 0 && impsSlain == 0 && parries == 0) {
      try {
        await widget.api.finish(round.id);
      } catch (_) {}
      if (mounted) Navigator.pop(context);
      return;
    }
    await _concludeRound(victory: bossHp == 0);
  }

  @override
  void dispose() {
    _soloTimer?.cancel();
    _clockTimer?.cancel();
    _wsSub?.cancel();
    unawaited(_ws?.sink.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final game = widget.game;
    final ended = round.ended;
    final bytes = photo;
    final shot = result;
    final waitingCoop = lobby != null && lobby!.status == 'waiting';

    if (ended) {
      return Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.arrow_back_rounded),
          ),
          title: Text('Hunt Summary', style: type(18, color: brightGold, weight: 800, serif: true)),
        ),
        body: SafeArea(
          child: CenterPage(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: ResultView(
                round: round,
                game: game,
                photo: bytes,
                shot: shot,
                replay: () => Navigator.pop(context, false),
                journal: () => Navigator.pop(context, true),
              ),
            ),
          ),
        ),
      );
    }

    // Photo Confirmation / Backend AI Scan View
    if (bytes != null) {
      return PopScope(
        canPop: !busy,
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              onPressed: busy ? null : _again,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            title: Text(
              'AI Room Scan',
              style: type(18, color: brightGold, weight: 800, serif: true),
            ),
          ),
          body: SafeArea(
            child: CenterPage(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 16),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${round.found.length}/${round.targets.length} Catalysts',
                          style: type(14, weight: 800, color: brightGold),
                        ),
                        Text(
                          'Scan ${math.min(round.attempts + (shot == null ? 1 : 0), game.maxShots)}/${game.maxShots}',
                          style: type(14, color: muted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(child: PhotoView(bytes, shot)),
                    const SizedBox(height: 14),
                    if (shot == null) ...[
                      ActionButton(
                        busy ? 'Analyzing via Server AI...' : 'Analyze Room Photo',
                        _analyze,
                        busy: busy,
                        icon: Icons.center_focus_strong_rounded,
                      ),
                      TextButton(
                        onPressed: busy ? null : _again,
                        child: const Text('Retake Photo'),
                      ),
                    ] else ...[
                      ShotCaption(shot, game),
                      const SizedBox(height: 14),
                      ActionButton(
                        'Return to AR Combat',
                        _again,
                        icon: Icons.shield_moon_rounded,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    // Live AR Boss Combat View
    final bossPct = bossMaxHp > 0 ? (bossHp / bossMaxHp).clamp(0.0, 1.0) : 0.0;
    final actionText = switch (bossAction) {
      'peeking' => 'LURKING BEHIND ${room.peekSide.toUpperCase()} COVER',
      'emerging' => 'EMERGING FROM DOORWAY',
      'telegraph' => 'INCOMING SLAM — PARRY OR DODGE!',
      'slam' => 'BELL SHOCKWAVE!',
      'staggered' => 'STAGGERED — STRIKE ECLIPSE CORE!',
      'retreating' => 'RETREATING INTO SHADOW',
      _ => 'STALKING',
    };

    return PopScope(
      canPop: !busy && !finishing,
      child: Scaffold(
        backgroundColor: obsidian,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Layer 1: Live Android Camera Feed
            CameraPanel(
              key: _camKey,
              arBackdrop: true,
              onPhoto: (data) => setState(() => photo = data),
            ),
            // Layer 2: Subtle dark vignette for atmospheric Elden Ring contrast
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    radius: 1.15,
                    colors: [
                      Colors.transparent,
                      obsidian.withValues(alpha: .58),
                    ],
                  ),
                ),
              ),
            ),
            // Layer 3: Transparent 3D Three.js .glb Boss, Imps, Occluders & Bow
            ArArenaView(
              key: _arenaKey,
              state: ArArenaStatePayload(
                phase: phase,
                bossAction: bossAction,
                bossX: bossX,
                bossZ: bossZ,
                weakpointOpen: weakpointOpen,
                shieldUp: shieldUp,
                weapon: weapon,
                imps: imps,
                room: room,
              ),
              onEvent: _handleArenaEvent,
            ),
            // Layer 4: Center Eclipse Aim Reticle
            IgnorePointer(
              child: Center(
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: weakpointOpen ? brightGold : gold.withValues(alpha: .65),
                      width: weakpointOpen ? 2.2 : 1.4,
                    ),
                  ),
                  child: Center(
                    child: Container(
                      width: 5,
                      height: 5,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: brightGold,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Layer 5: Elden Ring HUD (Top Bars + Bottom Combat Controls)
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                    child: Column(
                      children: [
                        // Top Row: Player Vitality/Mana + Actions
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Pause / Back',
                              onPressed: busy || finishing ? null : () => Navigator.pop(context),
                              icon: const Icon(Icons.arrow_back_rounded, color: snow),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _HudBar(playerHp / playerMaxHp, crimson, 'HP $playerHp'),
                                  const SizedBox(height: 4),
                                  _HudBar(playerMana / 100.0, arcane, 'FP $playerMana'),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${round.points} Runes',
                                  style: type(13, color: brightGold, weight: 800),
                                ),
                                if (round.timed)
                                  Text(
                                    '${math.max(0, widget.game.timedLimitSec - elapsedSec)}s',
                                    style: type(12, color: ember, weight: 800),
                                  ),
                              ],
                            ),
                            IconButton(
                              tooltip: 'Recenter Boss',
                              onPressed: () => _arenaKey.currentState?.calibrate(),
                              icon: const Icon(Icons.my_location_rounded, color: gold, size: 20),
                            ),
                            TextButton(
                              onPressed: busy || finishing ? null : _confirmEnd,
                              child: const Text('End'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        // Boss Name & Crimson Boss Health Bar
                        Text(
                          'VEYR, THE HOLLOW BELL',
                          style: type(15, weight: 800, color: brightGold, serif: true, spacing: 1.8),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          height: 12,
                          decoration: BoxDecoration(
                            color: obsidian.withValues(alpha: .85),
                            border: Border.all(color: gold, width: 1.2),
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: bossPct,
                            child: Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [crimson, phase == 3 ? ember : const Color(0xFFD13A3A)],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'STAGE $phase / 3',
                              style: type(10, color: gold, weight: 800, spacing: 1.2),
                            ),
                            Text(
                              actionText,
                              style: type(
                                10,
                                color: bossAction == 'telegraph' ? rose : muted,
                                weight: 800,
                              ),
                            ),
                          ],
                        ),
                        if (isCoop && lobby != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                              decoration: BoxDecoration(
                                color: panel.withValues(alpha: .85),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: arcane.withValues(alpha: .5)),
                              ),
                              child: Wrap(
                                spacing: 10,
                                children: [
                                  Text(
                                    'CO-OP ${lobby!.code}',
                                    style: type(11, color: arcane, weight: 800),
                                  ),
                                  for (final p in lobby!.players)
                                    Text(
                                      '${p.nickname} (${p.damageDealt})',
                                      style: type(11, color: snow),
                                    ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (combatCallout != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                        decoration: BoxDecoration(
                          color: obsidian.withValues(alpha: .78),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(color: calloutColor.withValues(alpha: .7)),
                        ),
                        child: Text(
                          combatCallout!,
                          style: type(12, color: calloutColor, weight: 800),
                        ),
                      ),
                    ),
                  const Spacer(),
                  if (waitingCoop)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                      child: Surface(
                        color: panel.withValues(alpha: .94),
                        child: Column(
                          children: [
                            Text(
                              'Wi-Fi Co-op Chamber • Code ${lobby!.code}',
                              style: type(16, weight: 800, color: brightGold, serif: true),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Allies joined: ${lobby!.players.map((p) => p.nickname).join(', ')}',
                              style: type(13, color: snow),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            if (lobby!.hostUid == widget.playerUid)
                              ActionButton(
                                'Begin Boss Fight',
                                () => _ws?.sink.add(jsonEncode({'type': 'start_battle'})),
                                icon: Icons.local_fire_department_rounded,
                              )
                            else
                              Text(
                                'Waiting for ${lobby!.hostName} to start the hunt...',
                                style: type(13, color: arcane),
                              ),
                          ],
                        ),
                      ),
                    )
                  else
                    // Bottom Combat HUD (Matching reference image: Shield left, Fire/Bow/Dodge right + AI Scan)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          // Bottom-Left: Shield Parry + AI Room Scan
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _HudCircleButton(
                                icon: Icons.center_focus_strong_rounded,
                                label: 'AI Scan',
                                color: arcane,
                                size: 48,
                                onTap: () => _camKey.currentState?.capture(),
                              ),
                              const SizedBox(height: 10),
                              GestureDetector(
                                onTapDown: (_) => setState(() => shieldUp = true),
                                onTapUp: (_) => setState(() => shieldUp = false),
                                onTapCancel: () => setState(() => shieldUp = false),
                                onTap: () {
                                  setState(() => shieldUp = true);
                                  Future.delayed(const Duration(milliseconds: 550), () {
                                    if (mounted) setState(() => shieldUp = false);
                                  });
                                },
                                child: Container(
                                  width: 68,
                                  height: 68,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: shieldUp
                                        ? gold.withValues(alpha: .32)
                                        : obsidian.withValues(alpha: .72),
                                    border: Border.all(
                                      color: shieldUp ? brightGold : gold,
                                      width: 2.2,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.shield_rounded,
                                    color: brightGold,
                                    size: 30,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const Spacer(),
                          // Weapon Swap Pill
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: InkWell(
                              onTap: () => setState(() {
                                weapon = switch (weapon) {
                                  'bow' => 'fire',
                                  'fire' => 'blade',
                                  _ => 'bow',
                                };
                              }),
                              borderRadius: BorderRadius.circular(20),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: obsidian.withValues(alpha: .78),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: border),
                                ),
                                child: Text(
                                  weapon == 'bow'
                                      ? 'BOW'
                                      : weapon == 'fire'
                                      ? 'FLAME'
                                      : 'BLADE',
                                  style: type(11, color: brightGold, weight: 800, spacing: 1.1),
                                ),
                              ),
                            ),
                          ),
                          const Spacer(),
                          // Bottom-Right: Fire Spell, Primary Bow/Attack, Dodge Roll
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              _HudCircleButton(
                                icon: Icons.local_fire_department_rounded,
                                label: 'Fire',
                                color: ember,
                                size: 50,
                                onTap: () => _fireWeapon('fire'),
                              ),
                              const SizedBox(width: 10),
                              _HudCircleButton(
                                icon: weapon == 'blade'
                                    ? Icons.flash_on_rounded
                                    : Icons.gps_fixed_rounded,
                                label: 'Attack',
                                color: brightGold,
                                size: 70,
                                onTap: () => _fireWeapon(weapon),
                              ),
                              const SizedBox(width: 10),
                              _HudCircleButton(
                                icon: Icons.directions_run_rounded,
                                label: 'Dodge',
                                color: snow,
                                size: 50,
                                onTap: _triggerDodge,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HudBar extends StatelessWidget {
  const _HudBar(this.pct, this.color, this.label);
  final double pct;
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Container(
    height: 11,
    decoration: BoxDecoration(
      color: obsidian.withValues(alpha: .82),
      border: Border.all(color: border),
      borderRadius: BorderRadius.circular(4),
    ),
    child: Stack(
      children: [
        FractionallySizedBox(
          widthFactor: pct.clamp(0.0, 1.0),
          child: Container(color: color),
        ),
        Positioned.fill(
          child: Center(
            child: Text(label, style: type(8, weight: 800, color: snow)),
          ),
        ),
      ],
    ),
  );
}

class _HudCircleButton extends StatelessWidget {
  const _HudCircleButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.size,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Color color;
  final double size;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: InkResponse(
      onTap: onTap,
      radius: size * .6,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: obsidian.withValues(alpha: .76),
          border: Border.all(color: color.withValues(alpha: .85), width: size > 60 ? 2.4 : 1.6),
          boxShadow: [
            BoxShadow(color: color.withValues(alpha: .22), blurRadius: 10),
          ],
        ),
        child: Icon(icon, color: color, size: size * .46),
      ),
    ),
  );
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
          height: 46,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: found ? .45 : 1,
                child: ObjectIcon(target, size: 46),
              ),
              if (found)
                const CircleAvatar(
                  radius: 12,
                  backgroundColor: mint,
                  child: Icon(Icons.check_rounded, color: obsidian, size: 17),
                ),
            ],
          ),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(target.name, style: type(11, color: found ? mint : snow)),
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
      borderRadius: BorderRadius.circular(18),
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
    final dw = shot.room.doorwayBox;
    final doorRect = Rect.fromLTRB(
      dw[0] * size.width,
      dw[1] * size.height,
      dw[2] * size.width,
      dw[3] * size.height,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(doorRect, const Radius.circular(6)),
      Paint()
        ..color = arcane.withValues(alpha: .7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );

    for (final d in shot.detections) {
      final b = d.box;
      final rect = Rect.fromLTRB(
        b[0] * size.width,
        b[1] * size.height,
        b[2] * size.width,
        b[3] * size.height,
      );
      final color = shot.hits.contains(d.id)
          ? mint
          : (d.category == 'cover' ? arcane : gold);
      final outline = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(8)),
        outline,
      );
      final text = TextPainter(
        text: TextSpan(
          text: '${d.id} ${(100 * d.confidence).round()}%',
          style: type(10, color: obsidian, weight: 800),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final label = Rect.fromLTWH(
        math.min(rect.left, math.max(0, size.width - text.width - 12)),
        math.min(rect.top, math.max(0, size.height - 20)),
        text.width + 12,
        20,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(label, const Radius.circular(5)),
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
    final names = ids.map((id) => game.object(id).name).join(' • ');
    return Column(
      children: [
        Text(
          hit
              ? '+${shot.awarded} Runes • -${shot.aiDamage} Boss HP${shot.extra > 0 ? ' (Combo!)' : ''}'
              : 'Room Cover Mapped (${shot.detections.length} objects)',
          textAlign: TextAlign.center,
          style: type(18, color: hit ? mint : gold, weight: 800),
        ),
        const SizedBox(height: 5),
        Text(
          names.isEmpty ? 'Move closer and frame room catalysts clearly.' : names,
          textAlign: TextAlign.center,
          style: type(13, color: muted),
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
      Center(
        child: Eyebrow(
          round.won ? 'DEMIGOD FELLED' : 'STAGE ${round.phase} REACHED',
          color: round.won ? brightGold : ember,
        ),
      ),
      const SizedBox(height: 4),
      Text(
        round.won ? 'Veyr, the Hollow Bell Defeated' : 'Hunt Concluded',
        textAlign: TextAlign.center,
        style: type(23, weight: 800, color: brightGold, serif: true),
      ),
      const SizedBox(height: 5),
      Text(
        '+${round.points} Runes',
        textAlign: TextAlign.center,
        style: type(36, color: brightGold, weight: 800),
      ),
      const SizedBox(height: 14),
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
            const Divider(height: 24),
            Text(
              '${round.attempts} AI Scan${round.attempts == 1 ? '' : 's'}  •  ${round.impsSlain} Imps  •  ${round.parries} Parries',
              style: type(13, color: muted),
            ),
            if (round.bonus > 0)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Includes +${round.bonus} Combat & Combo Bonus',
                  style: type(13, color: gold, weight: 700),
                ),
              ),
            if (round.badgesEarned.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final b in round.badgesEarned)
                    Chip(
                      label: Text(b, style: type(11, color: brightGold, weight: 800)),
                      backgroundColor: const Color(0xFF261E16),
                      side: const BorderSide(color: gold),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      const SizedBox(height: 18),
      ActionButton('Hunt Again', replay, icon: Icons.replay_rounded),
      TextButton(onPressed: journal, child: const Text('View Chronicle')),
      if (photo != null && shot != null) ...[
        const SizedBox(height: 10),
        const Eyebrow('Last AI Room Scan'),
        const SizedBox(height: 12),
        SizedBox(height: 220, child: PhotoView(photo!, shot)),
        const SizedBox(height: 12),
        ShotCaption(shot!, game),
      ],
    ],
  );
}
