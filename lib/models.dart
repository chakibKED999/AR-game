typedef Json = Map<String, dynamic>;

class Player {
  const Player(
    this.uid,
    this.first,
    this.last,
    this.email, {
    this.unlocked = const [],
  });
  final String uid, first, last, email;
  final List<String> unlocked;
  String get name => '$first $last';
}

class Standing {
  const Standing(this.uid, this.nickname, this.points, this.played, this.won);
  final String uid, nickname;
  final int points, played, won;

  factory Standing.fromJson(String uid, Json data) => Standing(
    uid,
    data['nickname'],
    data['points'],
    data['played'],
    data['won'],
  );
}

/// Les ex æquo partagent un rang. La requête Firestore trie par points décroissants.
int rankOf(List<Standing> rows, Standing? player) {
  if (player == null) return 0;
  return 1 + rows.takeWhile((e) => e.points > player.points).length;
}

class Target {
  const Target(this.id, this.name, this.hint, this.sprite);
  final String id, name, hint;
  final int sprite;
  factory Target.fromJson(Json data) =>
      Target(data['id'], data['name'], data['hint'], data['sprite']);
}

class Game {
  const Game(
    this.id,
    this.name,
    this.maxShots,
    this.base,
    this.bonus,
    this.targetCount,
    this.targets,
  );
  final String id, name;
  final int maxShots, base, bonus, targetCount;
  final List<Target> targets;
  Target object(String id) => targets.firstWhere((t) => t.id == id);

  factory Game.fromJson(Json data) => Game(
    data['id'],
    data['name'],
    data['maxShots'],
    data['base'],
    data['bonus'],
    data['targetCount'],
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
    this.constellation,
  );
  final String id, gameId, name, status;
  final List<StarPosition> stars;
  final String constellation;
  final List<String> targets, found;
  final int attempts, points, bonus;
  bool get won => status == 'won';
  bool get ended => status != 'playing';
  factory RoundState.fromJson(Json data) => RoundState(
    data['id'],
    data['gameId'],
    data['name'],
    List<String>.from(data['targets']),
    List<String>.from(data['found']),
    data['attempts'],
    data['points'],
    data['bonus'],
    data['status'],
    (data['stars'] as List).cast<Json>().map(StarPosition.fromJson).toList(),
    data['constellation'],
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
  const Detection(this.id, this.confidence, this.box);
  final String id;
  final double confidence;
  final List<double> box;
  factory Detection.fromJson(Json data) => Detection(
    data['id'],
    (data['confidence'] as num).toDouble(),
    (data['box'] as List).cast<num>().map((v) => v.toDouble()).toList(),
  );
}

class Shot {
  const Shot(this.state, this.hits, this.detections, this.awarded, this.extra);
  final RoundState state;
  final List<String> hits;
  final List<Detection> detections;
  final int awarded, extra;
  factory Shot.fromJson(Json data) => Shot(
    RoundState.fromJson(data['round']),
    List<String>.from(data['hits']),
    (data['detections'] as List).cast<Json>().map(Detection.fromJson).toList(),
    data['awarded'],
    data['extra'],
  );
}
