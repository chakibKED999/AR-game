import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import 'models.dart';

class ApiError implements Exception {
  const ApiError(this.message);
  final String message;
  @override
  String toString() => message;
}

class GameApi {
  GameApi(this.baseUrl, this.token, {http.Client? client})
    : _client = client ?? http.Client();
  final String baseUrl;
  final Future<String?> Function(bool) token;
  final http.Client _client;
  void close() => _client.close();

  Future<Json> _request(String path, [Json? body]) async {
    final uri = Uri.parse('$baseUrl/v1/$path');
    try {
      for (final forceRefresh in [false, true]) {
        final id = await token(
          forceRefresh,
        ).timeout(const Duration(seconds: 12));
        if (id == null) throw const ApiError('Sign in again to play.');
        final headers = {
          'Authorization': 'Bearer $id',
          'Content-Type': 'application/json',
        };
        final response =
            await (body == null
                    ? _client.get(uri, headers: headers)
                    : _client.post(
                        uri,
                        headers: headers,
                        body: jsonEncode(body),
                      ))
                .timeout(const Duration(seconds: 25));
        if (response.statusCode == 401 && !forceRefresh) continue;
        final data = jsonDecode(utf8.decode(response.bodyBytes)) as Json;
        if (response.statusCode != 200) {
          throw ApiError(
            data['detail'] is String
                ? data['detail']
                : 'The server rejected this request.',
          );
        }
        return data;
      }
      throw const ApiError('Session expired. Sign in again.');
    } on ApiError {
      rethrow;
    } on TimeoutException {
      throw const ApiError(
        'Server timed out. You can resend the same room scan.',
      );
    } catch (_) {
      throw const ApiError(
        'Game server unreachable. Check Wi-Fi IP or USB connection.',
      );
    }
  }

  Future<Catalog> games() async => Catalog.fromJson(await _request('games'));

  Future<RoundState> start(
    String gameId,
    List<String> targets, {
    String mode = 'solo',
    String weapon = 'bow',
    bool timed = false,
    String coopCode = '',
    int partySize = 1,
  }) async => RoundState.fromJson(
    await _request('rounds', {
      'gameId': gameId,
      'targets': targets,
      'mode': mode,
      'weapon': weapon,
      'timed': timed,
      'coopCode': coopCode,
      'partySize': partySize,
    }),
  );

  Future<Shot> send(String roundId, Uint8List photo) async {
    if (photo.length > 4 * 1024 * 1024) {
      throw const ApiError('Image too large. Capture a fresh shot.');
    }
    final encoded = await compute(base64Encode, photo);
    return Shot.fromJson(
      await _request('rounds/$roundId/shots', {'image': encoded}),
    );
  }

  Future<RoundState> finish(
    String roundId, {
    bool victory = false,
    int? bossHp,
    int impsSlain = 0,
    int parries = 0,
    int durationSec = 0,
    int coopPlayers = 1,
  }) async => RoundState.fromJson(
    await _request('rounds/$roundId/finish', {
      'victory': victory,
      'bossHp': bossHp,
      'impsSlain': impsSlain,
      'parries': parries,
      'durationSec': durationSec,
      'coopPlayers': coopPlayers,
    }),
  );

  Future<({List<LobbySummary> lobbies, List<String> hosts})> lobbies() async {
    final data = await _request('lobbies');
    return (
      lobbies: (data['lobbies'] as List).cast<Json>().map(LobbySummary.fromJson).toList(),
      hosts: List<String>.from(data['hosts'] ?? const []),
    );
  }

  Future<CoopLobby> createLobby(
    List<String> targets, {
    String weapon = 'bow',
    bool timed = false,
  }) async => CoopLobby.fromJson(
    await _request('lobbies', {
      'targets': targets,
      'weapon': weapon,
      'timed': timed,
    }),
  );

  Future<CoopLobby> joinLobby(String code, {String weapon = 'bow'}) async =>
      CoopLobby.fromJson(
        await _request('lobbies/${code.trim().toUpperCase()}/join', {
          'weapon': weapon,
        }),
      );

  Future<WebSocketChannel> connectCoop(String code) async {
    final id = await token(false);
    if (id == null) throw const ApiError('Sign in required for co-op.');
    final wsUri = Uri.parse(
      baseUrl.startsWith('https://')
          ? '${baseUrl.replaceFirst('https://', 'wss://')}/v1/coop/ws/$code?token=${Uri.encodeQueryComponent(id)}'
          : '${baseUrl.replaceFirst('http://', 'ws://')}/v1/coop/ws/$code?token=${Uri.encodeQueryComponent(id)}',
    );
    return WebSocketChannel.connect(wsUri);
  }

  Future<List<String>> serverHosts() async {
    final data = await _request('server-info');
    return List<String>.from(data['hosts'] ?? const []);
  }
}
