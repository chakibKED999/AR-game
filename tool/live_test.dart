// À exécuter uniquement sur une instance locale de test déjà démarrée.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:luma/game_api.dart';

const auth =
    'http://127.0.0.1:19099/identitytoolkit.googleapis.com/v1/accounts:';
const db =
    'http://127.0.0.1:18080/v1/projects/demo-luma-sem/databases/(default)/documents';

void main() {
  test('Client Dart → Auth → FastAPI → YOLOX → Firestore', () async {
    final id = DateTime.now().microsecondsSinceEpoch;
    final email = 'test-luma-$id@example.com';
    final login = jsonEncode({
      'email': email,
      'password': 'test-$id-${Random.secure().nextInt(1 << 30)}',
      'returnSecureToken': true,
    });
    final headers = {'Content-Type': 'application/json'};
    final register = await http.post(
      Uri.parse('${auth}signUp?key=local'),
      headers: headers,
      body: login,
    );
    expect(register.statusCode, 200);
    final session = await http.post(
      Uri.parse('${auth}signInWithPassword?key=local'),
      headers: headers,
      body: login,
    );
    final account = jsonDecode(session.body);
    final token = account['idToken'] as String;
    final uid = account['localId'] as String;
    final secured = {...headers, 'Authorization': 'Bearer $token'};
    final profile = Uri.parse('$db/users/$uid');
    final created = await http.patch(
      profile,
      headers: secured,
      body: jsonEncode({
        'fields': {
          'firstName': {'stringValue': 'Démo'},
          'lastName': {'stringValue': 'Luma'},
          'email': {'stringValue': email},
        },
      }),
    );
    expect(created.statusCode, 200);
    final api = GameApi('http://127.0.0.1:18000', (_) async => token);
    addTearDown(api.close);
    final games = await api.games();
    expect(games.games, hasLength(1));
    expect(games.games.single.targets, hasLength(9));
    final round = await api.start(games.games.single.id, [
      'cup',
      'bottle',
      'bowl',
    ]);
    expect((await api.games()).active?.id, round.id);
    final photo = await File('backend/tests/pause.png').readAsBytes();
    final shot = await api.send(round.id, photo);
    expect(shot.state.won, isTrue);
    expect(shot.state.constellation, 'Le Sommet');
    expect(shot.awarded, 400);
    expect(shot.state.stars, hasLength(3));
    expect((await api.games()).active, isNull);
    final score = await http.get(
      Uri.parse('$db/leaderboard/$uid'),
      headers: secured,
    );
    expect(jsonDecode(score.body)['fields']['points']['integerValue'], '400');
    final history = await http.get(
      Uri.parse('$profile/history/${round.id}'),
      headers: secured,
    );
    expect(jsonDecode(history.body)['fields']['attempts']['integerValue'], '1');
    final reset = await http.post(
      Uri.parse('${auth}sendOobCode?key=local'),
      headers: headers,
      body: jsonEncode({'requestType': 'PASSWORD_RESET', 'email': email}),
    );
    expect(reset.statusCode, 200);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
