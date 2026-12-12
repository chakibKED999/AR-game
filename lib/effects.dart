import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:just_audio/just_audio.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Les effets sont facultatifs. Leur indisponibilité ne doit jamais bloquer la partie.
class Effects extends ChangeNotifier {
  late final _prefs = SharedPreferencesAsync();
  final _notifications = FlutterLocalNotificationsPlugin();
  AudioPlayer? _player;
  bool _disposed = false;
  bool audio = true;
  bool notices = false;

  Future<void> load() async {
    try {
      audio = await _prefs.getBool('audio') ?? true;
      await _notifications.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_star'),
        ),
      );
      notices =
          await _prefs.getBool('notices') == true &&
          await Permission.notification.isGranted;
    } catch (_) {
      notices = false;
    }
    if (!_disposed) notifyListeners();
  }

  Future<void> soundSetting(bool value) async {
    audio = value;
    if (!_disposed) notifyListeners();
    if (!audio) await _player?.stop();
    await _prefs.setBool('audio', value);
  }

  Future<bool> notificationSetting(bool value) async {
    if (value && !(await Permission.notification.request()).isGranted) {
      return false;
    }
    notices = value;
    if (!_disposed) notifyListeners();
    await _prefs.setBool('notices', value);
    return true;
  }

  Future<void> play(Shot shot) async {
    if (!audio) return;
    try {
      final player = _player ??= AudioPlayer();
      final file = shot.state.won
          ? 'win'
          : shot.hits.isEmpty
          ? 'miss'
          : 'hit';
      await player.setAsset('sounds/$file.wav');
      await player.play();
    } catch (_) {
      debugPrint('Lecture du son indisponible.');
    }
  }

  Future<void> report(RoundState state) async {
    if (!notices || state.attempts == 0) return;
    try {
      await _notifications.show(
        id: 1,
        title: state.won ? 'Constellation complète !' : 'Partie terminée',
        body:
            '${state.points} points • ${state.found.length} étoiles sur ${state.targets.length}. Retrouve ta partie dans le journal.',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'scores',
            'Résultats de partie',
            channelDescription: 'Un résumé à la fin de chaque chasse.',
            playSound: false,
          ),
        ),
      );
    } catch (_) {
      debugPrint('Notifications indisponibles.');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_player?.dispose());
    super.dispose();
  }
}
