import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'auth_service.dart';
import 'home_page.dart';
import 'login_page.dart';
import 'models.dart';
import 'signup_page.dart';
import 'ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const LumaApp());
}

class LumaApp extends StatefulWidget {
  const LumaApp({super.key});
  @override
  State<LumaApp> createState() => _LumaAppState();
}

class _LumaAppState extends State<LumaApp> {
  late Future<AuthService> init = AuthService.initialize();

  void switchHost(String host) {
    setState(() {
      init = AuthService.initialize(hostOverride: host);
    });
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Elden Ring Mobile',
    theme: erTheme(),
    debugShowCheckedModeBanner: false,
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('en'), Locale('fr')],
    home: FutureBuilder<AuthService>(
      future: init,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Scaffold(
            body: Problem(
              initializationMessage(snapshot.error!),
              () => setState(() => init = AuthService.initialize()),
            ),
          );
        }
        if (!snapshot.hasData) return const Scaffold(body: Waiting());
        final service = snapshot.requireData;
        return StreamBuilder<User?>(
          stream: service.session,
          builder: (context, session) {
            if (session.connectionState == ConnectionState.waiting) {
              return const Scaffold(body: Waiting());
            }
            final user = session.data;
            if (user == null) {
              return LoginPage(service, onHostChanged: switchHost);
            }
            return ProfileGate(
              key: ValueKey('${ServerConfig.host}_${user.uid}'),
              user: user,
              service: service,
              onHostChanged: switchHost,
            );
          },
        );
      },
    ),
  );
}

/// Keeps profile recovery seamless if sign-up stopped between Auth and Firestore.
class ProfileGate extends StatefulWidget {
  const ProfileGate({
    super.key,
    required this.user,
    required this.service,
    this.onHostChanged,
  });
  final User user;
  final AuthService service;
  final ValueChanged<String>? onHostChanged;
  @override
  State<ProfileGate> createState() => _ProfileGateState();
}

class _ProfileGateState extends State<ProfileGate> {
  late Stream<Player?> stream = widget.service.getProfile(widget.user);
  @override
  Widget build(BuildContext context) => StreamBuilder<Player?>(
    stream: stream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Scaffold(
          body: Problem(
            authMessage(snapshot.error!),
            widget.service.logout,
            action: 'Back to Sign In',
          ),
        );
      }
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const Scaffold(body: Waiting());
      }
      if (snapshot.data == null) {
        return SignupPage(widget.service, existing: widget.user);
      }
      return HomePage(
        service: widget.service,
        player: snapshot.data!,
        onHostChanged: widget.onHostChanged,
      );
    },
  );
}
