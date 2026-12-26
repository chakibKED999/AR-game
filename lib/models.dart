typedef Json = Map<String, dynamic>;

class PlayerStats {
  const PlayerStats({
    this.bossesSlain = 0,
    this.impsSlain = 0,
    this.scansVerified = 0,
    this.parries = 0,
  });
  final int bossesSlain, impsSlain, scansVerified, parries;

  factory PlayerStats.fromJson(Json? data) {
    if (data == null) return const PlayerStats();
    return PlayerStats(
      bossesSlain: (data['bossesSlain'] as num?)?.toInt() ?? 0,
      impsSlain: (data['impsSlain'] as num?)?.toInt() ?? 0,
      scansVerified: (data['scansVerified'] as num?)?.toInt() ?? 0,
      parries: (data['parries'] as num?)?.toInt() ?? 0,
    );
  }
}

class Player {
  const Player(
    this.uid,
    this.first,
    this.last,
    this.email, {
    this.unlocked = const [],
    this.stats = const PlayerStats(),
  });
  final String uid, first, last, email;
  final List<String> unlocked;
  final PlayerStats stats;
  String get name => '$first $last';
}

class Standing {
  const Standing(this.uid, this.nickname, this.points, this.played, this.won);
  final String uid, nickname;
  final int points, played, won;

  factory Standing.fromJson(String uid, Json data) => Standing(
    uid,
    data['nickname'] ?? 'Tarnished',
    (data['points'] as num?)?.toInt() ?? 0,
    (data['played'] as num?)?.toInt() ?? 0,
    (data['won'] as num?)?.toInt() ?? 0,
  );
}

/// Tied players share the same rank. Firestore orders by descending points.
int rankOf(List<Standing> rows, Standing? player) {
  if (player == null) return 0;
  return 1 + rows.takeWhile((e) => e.points > player.points).length;
}

class Target {
  const Target(this.id, this.name, this.hint, this.power, this.sprite);
  final String id, name, hint, power;
  final int sprite;
  factory Target.fromJson(Json data) => Target(
    data['id'],
    data['name'],
    data['hint'],
    data['power'] ?? 'Arcane Surge',
    (data['sprite'] as num?)?.toInt() ?? 0,
  );
}

class Game {
  const Game(
    this.id,
    this.name,
    this.maxShots,
    this.base,
    this.bonus,
    this.targetCount,
    this.bossMaxHp,
    this.timedLimitSec,
    this.targets,
  );
  final String id, name;
  final int maxShots, base, bonus, targetCount, bossMaxHp, timedLimitSec;
  final List<Target> targets;
  Target object(String id) => targets.firstWhere(
    (t) => t.id == id,
    orElse: () => Target(id, id, '', '', 0),
  );

  factory Game.fromJson(Json data) => Game(
    data['id'],
    data['name'],
    data['maxShots'],
    data['base'],
    data['bonus'],
    data['targetCount'],
    (data['bossMaxHp'] as num?)?.toInt() ?? 1000,
    (data['timedLimitSec'] as num?)?.toInt() ?? 180,
    (data['targets'] as List).cast<Json>().map(Target.fromJson).toList(),
  );
}

class StarPosition {
  const StarPosition(this.x, this.y);
  final double x, y;
  factory StarPosition.fromJson(Json value) => StarPosition(
    (value['x'] as num).toDouble(),
    (value['y'] as num).toDouble(),
  );
}

class CoverBox {
  const CoverBox(this.id, this.box, this.confidence);
  final String id;
  final List<double> box;
  final double confidence;

  factory CoverBox.fromJson(Json data) => CoverBox(
    data['id'] ?? 'cover',
    (data['box'] as List).cast<num>().map((e) => e.toDouble()).toList(),
    (data['confidence'] as num?)?.toDouble() ?? 0.5,
  );
}

class RoomGeometry {
  const RoomGeometry({
    this.doorwayBox = const [0.34, 0.08, 0.72, 0.90],
    this.wallCover = const [0.0, 0.05, 0.34, 0.95],
    this.peekSide = 'left',
    this.coverBoxes = const [],
  });
  final List<double> doorwayBox;
  final List<double> wallCover;
  final String peekSide;
  final List<CoverBox> coverBoxes;

  Json toJson() => {
    'doorway': {'box': doorwayBox, 'confidence': 0.7},
    'wallCover': wallCover,
    'peekSide': peekSide,
    'coverBoxes': [
      for (final c in coverBoxes)
        {'id': c.id, 'box': c.box, 'confidence': c.confidence},
    ],
  };

  factory RoomGeometry.fromJson(Json? data) {
    if (data == null) return const RoomGeometry();
    final door = data['doorway'] as Json?;
    return RoomGeometry(
      doorwayBox: (door?['box'] as List?)
              ?.cast<num>()
              .map((e) => e.toDouble())
              .toList() ??
          const [0.34, 0.08, 0.72, 0.90],
      wallCover: (data['wallCover'] as List?)
              ?.cast<num>()
              .map((e) => e.toDouble())
              .toList() ??
          const [0.0, 0.05, 0.34, 0.95],
      peekSide: (data['peekSide'] as String?) ?? 'left',
      coverBoxes: (data['coverBoxes'] as List?)
              ?.cast<Json>()
              .map(CoverBox.fromJson)
              .toList() ??
          const [],
    );
  }
}

class RoundState {
  const RoundState(
    this.id,
    this.gameId,
    this.name,
    this.targets,
    this.found,
    this.attempts,
    this.points,
    this.bonus,
    this.status,
    this.stars,
    this.constellation, {
    this.mode = 'solo',
    this.weapon = 'bow',
    this.timed = false,
    this.coopCode = '',
    this.coopPlayers = 1,
    this.bossHp = 1000,
    this.bossMaxHp = 1000,
    this.phase = 1,
    this.impsSlain = 0,
    this.parries = 0,
    this.durationSec = 0,
    this.badgesEarned = const [],
    this.room = const RoomGeometry(),
  });
  final String id, gameId, name, status, mode, weapon, coopCode, constellation;
  final bool timed;
  final List<StarPosition> stars;
  final List<String> targets, found, badgesEarned;
  final int attempts,
      points,
      bonus,
      coopPlayers,
      bossHp,
      bossMaxHp,
      phase,
      impsSlain,
      parries,
      durationSec;
  final RoomGeometry room;

  bool get won => status == 'won';
  bool get ended => status != 'playing';

  factory RoundState.fromJson(Json data) => RoundState(
    data['id'],
    data['gameId'],
    data['name'],
    List<String>.from(data['targets'] ?? const []),
    List<String>.from(data['found'] ?? const []),
    (data['attempts'] as num?)?.toInt() ?? 0,
    (data['points'] as num?)?.toInt() ?? 0,
    (data['bonus'] as num?)?.toInt() ?? 0,
    data['status'] ?? 'playing',
    (data['stars'] as List? ?? const [])
        .cast<Json>()
        .map(StarPosition.fromJson)
        .toList(),
    data['constellation'] ?? '',
    mode: data['mode'] ?? 'solo',
    weapon: data['weapon'] ?? 'bow',
    timed: data['timed'] == true,
    coopCode: data['coopCode'] ?? '',
    coopPlayers: (data['coopPlayers'] as num?)?.toInt() ?? 1,
    bossHp: (data['bossHp'] as num?)?.toInt() ?? 1000,
    bossMaxHp: (data['bossMaxHp'] as num?)?.toInt() ?? 1000,
    phase: (data['phase'] as num?)?.toInt() ?? 1,
    impsSlain: (data['impsSlain'] as num?)?.toInt() ?? 0,
    parries: (data['parries'] as num?)?.toInt() ?? 0,
    durationSec: (data['durationSec'] as num?)?.toInt() ?? 0,
    badgesEarned: List<String>.from(data['badgesEarned'] ?? const []),
    room: RoomGeometry.fromJson(data['room'] as Json?),
  );
}

class HistoryEntry {
  const HistoryEntry(this.round, this.date);
  final RoundState round;
  final DateTime date;
}

class Catalog {
  const Catalog(this.games, this.active);
  final List<Game> games;
  final RoundState? active;
  factory Catalog.fromJson(Json data) => Catalog(
    (data['games'] as List).cast<Json>().map(Game.fromJson).toList(),
    data['active'] == null ? null : RoundState.fromJson(data['active']),
  );
}

class Detection {
  const Detection(this.id, this.confidence, this.box, {this.category = 'catalyst'});
  final String id, category;
  final double confidence;
  final List<double> box;
  factory Detection.fromJson(Json data) => Detection(
    data['id'],
    (data['confidence'] as num).toDouble(),
    (data['box'] as List).cast<num>().map((v) => v.toDouble()).toList(),
    category: data['category'] ?? 'catalyst',
  );
}

class Shot {
  const Shot(
    this.state,
    this.hits,
    this.detections,
    this.awarded,
    this.extra, {
    this.aiDamage = 0,
    this.room = const RoomGeometry(),
  });
  final RoundState state;
  final List<String> hits;
  final List<Detection> detections;
  final int awarded, extra, aiDamage;
  final RoomGeometry room;

  factory Shot.fromJson(Json data) => Shot(
    RoundState.fromJson(data['round']),
    List<String>.from(data['hits'] ?? const []),
    (data['detections'] as List).cast<Json>().map(Detection.fromJson).toList(),
    (data['awarded'] as num?)?.toInt() ?? 0,
    (data['extra'] as num?)?.toInt() ?? 0,
    aiDamage: (data['aiDamage'] as num?)?.toInt() ?? 0,
    room: RoomGeometry.fromJson(data['room'] as Json?),
  );
}

class LobbySummary {
  const LobbySummary({
    required this.code,
    required this.hostName,
    required this.status,
    required this.playerCount,
    required this.timed,
    required this.targets,
  });
  final String code, hostName, status;
  final int playerCount;
  final bool timed;
  final List<String> targets;

  factory LobbySummary.fromJson(Json data) => LobbySummary(
    code: data['code'],
    hostName: data['hostName'] ?? 'Host',
    status: data['status'] ?? 'waiting',
    playerCount: (data['playerCount'] as num?)?.toInt() ?? 1,
    timed: data['timed'] == true,
    targets: List<String>.from(data['targets'] ?? const []),
  );
}

class LobbyPlayer {
  const LobbyPlayer({
    required this.uid,
    required this.nickname,
    required this.weapon,
    required this.damageDealt,
    required this.impsSlain,
    required this.parries,
  });
  final String uid, nickname, weapon;
  final int damageDealt, impsSlain, parries;

  factory LobbyPlayer.fromJson(Json data) => LobbyPlayer(
    uid: data['uid'],
    nickname: data['nickname'] ?? 'Tarnished',
    weapon: data['weapon'] ?? 'bow',
    damageDealt: (data['damageDealt'] as num?)?.toInt() ?? 0,
    impsSlain: (data['impsSlain'] as num?)?.toInt() ?? 0,
    parries: (data['parries'] as num?)?.toInt() ?? 0,
  );
}

class ImpEntity {
  const ImpEntity({
    required this.id,
    required this.x,
    required this.z,
    required this.hp,
    required this.maxHp,
    required this.coverId,
  });
  final String id, coverId;
  final double x, z;
  final int hp, maxHp;

  Json toJson() => {
    'id': id,
    'x': x,
    'z': z,
    'hp': hp,
    'maxHp': maxHp,
    'coverId': coverId,
  };

  factory ImpEntity.fromJson(Json data) => ImpEntity(
    id: data['id'],
    x: (data['x'] as num).toDouble(),
    z: (data['z'] as num).toDouble(),
    hp: (data['hp'] as num).toInt(),
    maxHp: (data['maxHp'] as num).toInt(),
    coverId: data['coverId'] ?? 'couch',
  );
}

class CoopLobby {
  const CoopLobby({
    required this.code,
    required this.hostUid,
    required this.hostName,
    required this.targets,
    required this.timed,
    required this.status,
    required this.bossHp,
    required this.bossMaxHp,
    required this.phase,
    required this.stageName,
    required this.bossAction,
    required this.bossX,
    required this.bossZ,
    required this.weakpointOpen,
    required this.imps,
    required this.room,
    required this.players,
  });
  final String code, hostUid, hostName, status, stageName, bossAction;
  final List<String> targets;
  final bool timed, weakpointOpen;
  final int bossHp, bossMaxHp, phase;
  final double bossX, bossZ;
  final List<ImpEntity> imps;
  final RoomGeometry room;
  final List<LobbyPlayer> players;

  factory CoopLobby.fromJson(Json data) => CoopLobby(
    code: data['code'],
    hostUid: data['hostUid'],
    hostName: data['hostName'] ?? 'Host',
    targets: List<String>.from(data['targets'] ?? const []),
    timed: data['timed'] == true,
    status: data['status'] ?? 'waiting',
    bossHp: (data['bossHp'] as num?)?.toInt() ?? 1000,
    bossMaxHp: (data['bossMaxHp'] as num?)?.toInt() ?? 1000,
    phase: (data['phase'] as num?)?.toInt() ?? 1,
    stageName: data['stageName'] ?? 'Stage I · Threshold Stalker',
    bossAction: data['bossAction'] ?? 'peeking',
    bossX: (data['bossX'] as num?)?.toDouble() ?? 0.0,
    bossZ: (data['bossZ'] as num?)?.toDouble() ?? -4.4,
    weakpointOpen: data['weakpointOpen'] == true,
    imps: (data['imps'] as List? ?? const [])
        .cast<Json>()
        .map(ImpEntity.fromJson)
        .toList(),
    room: RoomGeometry.fromJson(data['room'] as Json?),
    players: (data['players'] as List? ?? const [])
        .cast<Json>()
        .map(LobbyPlayer.fromJson)
        .toList(),
  );
}
