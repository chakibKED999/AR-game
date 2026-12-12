import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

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
        if (id == null) throw const ApiError('Reconnecte-toi pour jouer.');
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
                : 'Le serveur n’a pas validé la demande.',
          );
        }
        return data;
      }
      throw const ApiError('Session expirée. Reconnecte-toi.');
    } on ApiError {
      rethrow;
    } on TimeoutException {
      throw const ApiError(
        'Réponse trop longue. Tu peux renvoyer le même cliché.',
      );
    } catch (_) {
      throw const ApiError(
        'Serveur de jeu inaccessible. Vérifie ta connexion.',
      );
    }
  }

  Future<Catalog> games() async => Catalog.fromJson(await _request('games'));

  Future<RoundState> start(String gameId, List<String> targets) async =>
      RoundState.fromJson(
        await _request('rounds', {'gameId': gameId, 'targets': targets}),
      );

  Future<Shot> send(String roundId, Uint8List photo) async {
    if (photo.length > 4 * 1024 * 1024) {
      throw const ApiError('Image trop grande. Reprends une photo.');
    }
    final encoded = await compute(base64Encode, photo);
    return Shot.fromJson(
      await _request('rounds/$roundId/shots', {'image': encoded}),
    );
  }

  Future<RoundState> finish(String roundId) async =>
      RoundState.fromJson(await _request('rounds/$roundId/finish', {}));
}
