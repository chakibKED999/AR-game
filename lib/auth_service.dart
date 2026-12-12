import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'models.dart';

const cloudApi = String.fromEnvironment('LUMA_API');
const localHost = String.fromEnvironment(
  'LUMA_HOST',
  defaultValue: '127.0.0.1',
);
const isLocal = cloudApi == '';
const apiUrl = isLocal ? 'http://$localHost:18000' : cloudApi;
const demoProject = 'demo-luma-sem';

Future<FirebaseApp> _firebaseApp() async {
  if (!isLocal) return Firebase.initializeApp();
  try {
    // Sans google-services.json, Firestore a aussi besoin de Firebase.app()
    // au premier accès, même quand on utilise instanceFor(app: ...).
    return await Firebase.initializeApp(
      name: defaultFirebaseAppName,
      demoProjectId: demoProject,
    );
  } on FirebaseException catch (error) {
    if (error.code != 'duplicate-app') rethrow;
    // Android a déjà chargé une configuration cloud. Garder ses données
    // et sa session séparées des deux émulateurs de démonstration.
    return Firebase.initializeApp(demoProjectId: demoProject);
  }
}

class AuthService {
  AuthService(this._auth, this._db);
  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  static Future<AuthService> initialize() async {
    if ((isLocal && !kDebugMode) ||
        (!isLocal && Uri.tryParse(cloudApi)?.scheme != 'https')) {
      throw StateError('Configure une URL HTTPS pour le serveur.');
    }
    final app = await _firebaseApp();
    final auth = FirebaseAuth.instanceFor(app: app);
    final db = FirebaseFirestore.instanceFor(app: app);
    if (isLocal) {
      await auth.useAuthEmulator(localHost, 19099, automaticHostMapping: false);
      db.settings = const Settings(persistenceEnabled: false);
      db.useFirestoreEmulator(localHost, 18080, automaticHostMapping: false);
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
      ? 'Impossible de démarrer Firebase local ($code). Vérifie que tu utilises la dernière version Android de Luma.'
      : 'Impossible de démarrer Firebase ($code). Vérifie le fichier android/app/google-services.json du projet.';
}

String authMessage(Object error) {
  final code = error is FirebaseException ? error.code : '';
  return switch (code) {
    'email-already-in-use' => 'Cette adresse est déjà utilisée.',
    'invalid-email' => 'Vérifie ton adresse e-mail.',
    'weak-password' => 'Choisis un mot de passe plus solide.',
    'user-not-found' ||
    'wrong-password' ||
    'invalid-credential' => 'Adresse ou mot de passe incorrect.',
    'too-many-requests' => 'Trop de tentatives. Réessaie un peu plus tard.',
    'user-disabled' => 'Ce compte est désactivé.',
    'permission-denied' => 'Accès refusé. Vérifie les règles Firestore.',
    _ =>
      isLocal
          ? 'Connexion impossible. Vérifie les serveurs locaux et la liaison USB.'
          : 'Connexion impossible. Vérifie ta connexion et réessaie.',
  };
}
