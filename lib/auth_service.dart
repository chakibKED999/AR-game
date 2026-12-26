import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

const cloudApi = String.fromEnvironment('LUMA_API');
const localHost = String.fromEnvironment(
  'LUMA_HOST',
  defaultValue: '127.0.0.1',
);
const isLocal = cloudApi == '';
const demoProject = 'demo-luma-sem';

class ServerConfig {
  static String _host = localHost;
  static String get host => _host;
  static String get apiUrl => isLocal ? 'http://$_host:18000' : cloudApi;
  static String wsUrl(String code, String token) {
    final base = isLocal
        ? 'ws://$_host:18000'
        : cloudApi.replaceFirst('https://', 'wss://').replaceFirst('http://', 'ws://');
    return '$base/v1/coop/ws/$code?token=${Uri.encodeQueryComponent(token)}';
  }

  static Future<void> loadSavedHost() async {
    if (!isLocal) return;
    try {
      final prefs = SharedPreferencesAsync();
      final saved = await prefs.getString('wifi_host').timeout(const Duration(milliseconds: 300));
      if (saved != null && saved.trim().isNotEmpty) {
        _host = saved.trim();
      }
    } catch (_) {}
  }

  static Future<void> saveHost(String newHost) async {
    final clean = newHost.trim().isEmpty ? localHost : newHost.trim();
    _host = clean;
    try {
      await SharedPreferencesAsync().setString('wifi_host', clean);
    } catch (_) {}
  }

  /// Broadcast UDP discovery ping on local Wi-Fi to automatically find the host PC.
  static Future<String?> discoverLanHost() async {
    RawDatagramSocket? sock;
    try {
      sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      sock.broadcastEnabled = true;
      final completer = Completer<String?>();
      final sub = sock.listen((event) {
        if (event != RawSocketEvent.read) return;
        final dg = sock!.receive();
        if (dg == null) return;
        try {
          final json = jsonDecode(utf8.decode(dg.data));
          if (json is Map && json['app'] == 'Elden Ring Mobile') {
            if (!completer.isCompleted) completer.complete(dg.address.address);
          }
        } catch (_) {}
      });
      sock.send(
        utf8.encode('ELDEN_RING_MOBILE_DISCOVER'),
        InternetAddress('255.255.255.255'),
        18001,
      );
      final found = await completer.future.timeout(
        const Duration(seconds: 2),
        onTimeout: () => null,
      );
      await sub.cancel();
      return found;
    } catch (_) {
      return null;
    } finally {
      sock?.close();
    }
  }
}

String get apiUrl => ServerConfig.apiUrl;

Future<FirebaseApp> _firebaseApp(String targetHost) async {
  if (!isLocal) return Firebase.initializeApp();
  if (targetHost != '127.0.0.1') {
    final wifiAppName = 'wifi-${targetHost.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}';
    try {
      return Firebase.app(wifiAppName);
    } on FirebaseException {
      return Firebase.initializeApp(name: wifiAppName, demoProjectId: demoProject);
    }
  }
  try {
    // Without google-services.json, Firestore also needs Firebase.app() ready at first access.
    return await Firebase.initializeApp(
      name: defaultFirebaseAppName,
      demoProjectId: demoProject,
    );
  } on FirebaseException catch (error) {
    if (error.code != 'duplicate-app') rethrow;
    return Firebase.initializeApp(demoProjectId: demoProject);
  }
}

class AuthService {
  AuthService(this._auth, this._db);
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  static Future<AuthService> initialize({String? hostOverride}) async {
    if ((isLocal && !kDebugMode) ||
        (!isLocal && Uri.tryParse(cloudApi)?.scheme != 'https')) {
      throw StateError('Configure an HTTPS URL for the backend server.');
    }
    if (hostOverride == null) {
      await ServerConfig.loadSavedHost();
    } else {
      await ServerConfig.saveHost(hostOverride);
    }
    final targetHost = ServerConfig.host;
    final app = await _firebaseApp(targetHost);
    final auth = FirebaseAuth.instanceFor(app: app);
    final db = FirebaseFirestore.instanceFor(app: app);
    if (isLocal) {
      await auth.useAuthEmulator(targetHost, 19099, automaticHostMapping: false);
      db.settings = const Settings(persistenceEnabled: false);
      db.useFirestoreEmulator(targetHost, 18080, automaticHostMapping: false);
    }
    return AuthService(auth, db);
  }

  Stream<User?> get session => _auth.authStateChanges();
  Future<String?> token(bool refresh) async =>
      _auth.currentUser?.getIdToken(refresh);
  Future<void> logout() => _auth.signOut();

  Future<void> login(String email, String password) async {
    await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signup(
    String first,
    String last,
    String email,
    String password,
  ) async {
    final result = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    await saveProfile(result.user!, first, last);
  }

  Future<void> saveProfile(User user, String first, String last) => _db
      .collection('users')
      .doc(user.uid)
      .set({
        'firstName': first.trim(),
        'lastName': last.trim(),
        'email': user.email,
      })
      .timeout(const Duration(seconds: 15));

  Future<void> reset(String email) =>
      _auth.sendPasswordResetEmail(email: email.trim());

  Stream<Player?> getProfile(User user) =>
      _db.collection('users').doc(user.uid).snapshots().map((doc) {
        final data = doc.data();
        return data == null
            ? null
            : Player(
                doc.id,
                data['firstName'],
                data['lastName'],
                data['email'],
                unlocked: List<String>.from(data['unlocked'] ?? const []),
                stats: PlayerStats.fromJson(data['stats'] as Json?),
              );
      });

  Stream<List<Standing>> leaderboard() => _db
      .collection('leaderboard')
      .orderBy('points', descending: true)
      .snapshots()
      .map(
        (rows) =>
            rows.docs.map((d) => Standing.fromJson(d.id, d.data())).toList(),
      );

  Stream<List<HistoryEntry>> history(String uid) => _db
      .collection('users')
      .doc(uid)
      .collection('history')
      .orderBy('endedAt', descending: true)
      .snapshots()
      .map(
        (rows) => rows.docs
            .map(
              (d) => HistoryEntry(
                RoundState.fromJson(d.data()),
                (d['endedAt'] as Timestamp).toDate().toLocal(),
              ),
            )
            .toList(),
      );
}

String initializationMessage(Object error) {
  final code = error is FirebaseException
      ? '${error.plugin}/${error.code}'
      : error.runtimeType.toString();
  if (error is StateError) return error.message;
  return isLocal
      ? 'Could not start local Firebase ($code). Check server host (${ServerConfig.host}) and local emulators.'
      : 'Could not start Firebase ($code). Verify android/app/google-services.json.';
}

String authMessage(Object error) {
  final code = error is FirebaseException ? error.code : '';
  return switch (code) {
    'email-already-in-use' => 'This email address is already in use.',
    'invalid-email' => 'Enter a valid email address.',
    'weak-password' => 'Choose a stronger password (at least 6 characters).',
    'user-not-found' ||
    'wrong-password' ||
    'invalid-credential' => 'Incorrect email or password.',
    'too-many-requests' => 'Too many attempts. Try again shortly.',
    'user-disabled' => 'This account is disabled.',
    'permission-denied' => 'Access denied. Verify Firestore security rules.',
    _ =>
      isLocal
          ? 'Connection failed (${ServerConfig.host}). Check local servers, Wi-Fi IP, or USB link.'
          : 'Connection failed. Check your internet connection and retry.',
  };
}
