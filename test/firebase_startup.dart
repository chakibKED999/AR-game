import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth_platform_interface/firebase_auth_platform_interface.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:luma/auth_service.dart';
import 'package:luma/login_page.dart';
import 'package:luma/main.dart';

// Seuls les appels natifs sont simulés. Les vraies classes Dart de FlutterFire
// effectuent la recherche de l'application par défaut et règlent Firestore.
class _AndroidCore extends MockFirebaseApp {
  _AndroidCore(this.hasCloudConfig);
  final bool hasCloudConfig;

  @override
  Future<List<CoreInitializeResponse>> initializeCore() async =>
      hasCloudConfig ? super.initializeCore() : <CoreInitializeResponse>[];

  @override
  Future<CoreInitializeResponse> initializeApp(
    String appName,
    CoreFirebaseOptions options,
  ) async => CoreInitializeResponse(
    name: appName,
    options: options,
    pluginConstants: {},
  );
}

class _AndroidAuth extends FirebaseAuthPlatform {
  FirebaseApp? target;
  String? emulator;

  @override
  FirebaseAuthPlatform delegateFor({required FirebaseApp app}) {
    target = app;
    return this;
  }

  @override
  FirebaseAuthPlatform setInitialValues({
    InternalUserDetails? currentUser,
    String? languageCode,
  }) => this;

  @override
  Future<void> useAuthEmulator(String host, int port) async {
    emulator = '$host:$port';
  }

  @override
  Stream<UserPlatform?> authStateChanges() => Stream.value(null);
}

Future<void> checkStartup(WidgetTester tester, {required bool cloud}) async {
  TestFirebaseCoreHostApi.setUp(_AndroidCore(cloud));
  final auth = _AndroidAuth();
  FirebaseAuthPlatform.instance = auth;
  await tester.pumpWidget(const LumaApp());
  await tester.pumpAndSettle();
  expect(find.byType(LoginPage), findsOneWidget);
  expect(Firebase.app().name, defaultFirebaseAppName);
  expect(auth.target!.name, cloud ? demoProject : defaultFirebaseAppName);
  expect(auth.target!.options.projectId, demoProject);
  expect(auth.emulator, '127.0.0.1:19099');
  final db = FirebaseFirestore.instanceFor(app: auth.target!);
  expect(db.settings.host, '127.0.0.1:18080');
  expect(db.settings.sslEnabled, isFalse);
  expect(db.settings.persistenceEnabled, isFalse);
  if (cloud) {
    expect(Firebase.app().options.projectId, isNot(demoProject));
    expect(FirebaseFirestore.instance.settings.host, isNot(db.settings.host));
  }
  // Une relance de l'initialisation ne doit pas créer d'application en double.
  await AuthService.initialize();
  expect(Firebase.apps.length, cloud ? 2 : 1);
}
