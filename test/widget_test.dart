import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:luma/auth_service.dart';
import 'package:luma/camera_panel.dart';
import 'package:luma/effects.dart';
import 'package:luma/game_api.dart';
import 'package:luma/games_page.dart';
import 'package:luma/home_page.dart';
import 'package:luma/login_page.dart';
import 'package:luma/models.dart';
import 'package:luma/play_page.dart';
import 'package:luma/ui.dart';
import 'package:permission_handler/permission_handler.dart';

final fixture =
    jsonDecode(File('test/fixture.json').readAsStringSync()) as Json;
final catalog = Catalog.fromJson(fixture);
final shot = Shot.fromJson(fixture['shot']);
const player = Player(
  'me',
  'Nour',
  'Amari',
  'nour@example.com',
  unlocked: ['Le Sommet', 'Le Croissant'],
);
const rows = [
  Standing('x', 'Yanis K.', 1350, 5, 3),
  Standing('me', 'Nour A.', 800, 2, 2),
  Standing('y', 'Lina B.', 650, 2, 2),
  Standing('z', 'Anis M.', 650, 3, 1),
  Standing('q', 'Sofia H.', 350, 1, 1),
];
const capture = bool.fromEnvironment('LUMA_PREVIEWS');
const boundary = ValueKey('preview');

class DemoAuth implements AuthService {
  @override
  Stream<List<Standing>> leaderboard() => Stream.value(rows);
  @override
  Stream<List<HistoryEntry>> history(String uid) => Stream.value([
    HistoryEntry(shot.state, DateTime(2026, 12, 12, 12, 30)),
    HistoryEntry(
      RoundState.fromJson({
        ...fixture['shot']['round'] as Json,
        'constellation': 'Le Croissant',
        'stars': [
          {'x': .1, 'y': .32},
          {'x': .52, 'y': .78},
          {'x': .82, 'y': .26},
        ],
      }),
      DateTime(2026, 12, 11, 17, 19),
    ),
  ]);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class DemoApi implements GameApi {
  int sent = 0;
  @override
  Future<Shot> send(String roundId, Uint8List photo) async {
    sent++;
    if (sent == 1) throw const ApiError('Réseau indisponible');
    return shot;
  }

  @override
  Future<Catalog> games() async => Catalog(catalog.games, null);
  @override
  void close() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget frame(Widget page) => RepaintBoundary(
  key: boundary,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: lumaTheme(),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('fr')],
    home: page,
  ),
);

Future<void> phone(
  WidgetTester tester, {
  double width = 390,
  double height = 844,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> preview(WidgetTester tester, String name) async {
  if (!capture) return;
  await tester.runAsync(() async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
  });
  await tester.pumpAndSettle();
  final target = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(boundary),
  );
  await tester.runAsync(() async {
    final image = await target.toImage(pixelRatio: 1.5);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await Directory('docs/apercus').create(recursive: true);
    await File(
      'docs/apercus/$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final family = FontLoader('Manrope')
      ..addFont(rootBundle.load('fonts/Manrope.ttf'));
    await family.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  test('Le rang gère les ex æquo et les nouveaux joueurs', () {
    expect(rankOf(rows, null), 0);
    expect(rankOf(rows, rows[3]), 3);
    expect(rankOf(rows, rows[4]), 5);
  });

  test('Jeton actualisé après 401 et contrat JSON des photos', () async {
    final calls = <bool>[];
    final api = GameApi(
      'https://example.com',
      (force) async {
        calls.add(force);
        return force ? 'refreshed' : 'old';
      },
      client: MockClient((request) async {
        if (request.headers['Authorization'] == 'Bearer old') {
          return http.Response('', 401);
        }
        expect(request.headers['Authorization'], 'Bearer refreshed');
        expect(request.url.path, '/v1/rounds/${catalog.active!.id}/shots');
        expect(jsonDecode(request.body), {'image': 'AQID'});
        return http.Response.bytes(
          utf8.encode(jsonEncode(fixture['shot'])),
          200,
        );
      }),
    );
    final response = await api.send(
      catalog.active!.id,
      Uint8List.fromList([1, 2, 3]),
    );
    expect(calls, [false, true]);
    expect(response.state.points, 400);
    expect(response.extra, 100);
    expect(response.state.won, isTrue);
    api.close();
  });

  testWidgets('Connexion, validation, inscription et réinitialisation', (
    tester,
  ) async {
    await phone(tester);
    await tester.pumpWidget(frame(LoginPage(DemoAuth())));
    await tester.pumpAndSettle();
    await preview(tester, 'connexion');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();
    expect(find.textContaining('adresse e-mail valide'), findsOneWidget);
    await tester.ensureVisible(find.text('Créer un compte'));
    await tester.tap(find.text('Créer un compte'));
    await tester.pumpAndSettle();
    expect(find.text('Prénom'), findsOneWidget);
    await preview(tester, 'inscription');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mot de passe oublié ?'));
    await tester.pumpAndSettle();
    expect(find.text('Envoyer le lien'), findsOneWidget);
  });

  for (final width in [320.0, 390.0, 600.0]) {
    testWidgets('Accueil, choix, classement et journal à $width px', (
      tester,
    ) async {
      await phone(tester, width: width, height: width == 320 ? 620 : 844);
      await tester.pumpWidget(
        frame(
          HomePage(player: player, service: DemoAuth(), gameApi: DemoApi()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bonjour, Nour Amari'), findsOneWidget);
      expect(find.text('800'), findsOneWidget);
      expect(find.text('#2'), findsOneWidget);
      if (width == 390) await preview(tester, 'accueil');
      if (width == 390) {
        await tester.tap(find.text('Mon ciel'));
        await tester.pumpAndSettle();
        expect(find.text('Le Croissant'), findsOneWidget);
        expect(find.text('Le Phare'), findsOneWidget);
        await preview(tester, 'collection');
        await tester.tap(find.text('Fermer'));
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byIcon(Icons.center_focus_strong_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(ObjectTile), findsNWidgets(9));
      if (width == 390) await preview(tester, 'objets');
      await tester.tap(find.text('Tasse'));
      await tester.pumpAndSettle();
      expect(find.text('2/3'), findsOneWidget);
      await tester.tap(find.text('Livre'));
      await tester.pumpAndSettle();
      expect(find.text('3/3'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.emoji_events_outlined));
      await tester.pumpAndSettle();
      if (width == 390) await preview(tester, 'classement');
      expect(find.text('Nour A. · Moi'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.history_rounded));
      await tester.pumpAndSettle();
      if (width == 390) await preview(tester, 'journal');
      expect(find.text('Bonus +100'), findsNWidgets(2));
    });
  }

  testWidgets('Reprendre la constellation sans modifier les cibles', (
    tester,
  ) async {
    await phone(tester);
    RoundState? state;
    await tester.pumpWidget(
      frame(
        Scaffold(
          body: SetupPage(
            game: catalog.games.first,
            active: catalog.active,
            start: (targets) async {
              expect(targets, ['cup', 'bottle', 'bowl']);
              state = catalog.active;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ObjectTile), findsNothing);
    await tester.tap(find.text('Reprendre la partie'));
    await tester.pumpAndSettle();
    expect(state, catalog.active);
  });

  testWidgets('Photo à valider, reprise et nouvel envoi après panne réseau', (
    tester,
  ) async {
    await phone(tester, width: 320, height: 620);
    const channel = MethodChannel('flutter.baseflow.com/permissions/methods');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'checkPermissionStatus');
      return PermissionStatus.permanentlyDenied.index;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final api = DemoApi();
    final effects = Effects()..audio = false;
    addTearDown(effects.dispose);
    await tester.pumpWidget(
      frame(
        PlayPage(
          initial: catalog.active!,
          game: catalog.games.first,
          api: api,
          effects: effects,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Paramètres Android'), findsOneWidget);
    // Une réponse du module caméra est injectée ici pour la suite du parcours.
    final photo = File('backend/tests/pause.png').readAsBytesSync();
    void capture() =>
        tester.widget<CameraPanel>(find.byType(CameraPanel)).onPhoto(photo);
    capture();
    await tester.pumpAndSettle();
    expect(api.sent, 0);
    await tester.tap(find.text('Reprendre la photo'));
    await tester.pumpAndSettle();
    capture();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Analyser la photo'));
    await tester.pumpAndSettle();
    expect(find.text('Réseau indisponible'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Analyser la photo'));
    await tester.pumpAndSettle();
    expect(api.sent, 2);
    expect(find.text('LE SOMMET'), findsOneWidget);
    expect(find.text('+400 pts'), findsOneWidget);
  });

  testWidgets('Résultat du modèle, points, analyse et retour au journal', (
    tester,
  ) async {
    await phone(tester);
    final bytes = File('backend/tests/pause.png').readAsBytesSync();
    var clicked = false;
    await tester.pumpWidget(
      frame(
        Scaffold(
          appBar: AppBar(title: const Text('Résultat')),
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: ResultView(
              round: shot.state,
              game: catalog.games.first,
              photo: bytes,
              shot: shot,
              replay: () {},
              journal: () {
                clicked = true;
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('+400 pts'), findsOneWidget);
    expect(find.text('Dont 100 points de combo'), findsOneWidget);
    await preview(tester, 'resultat');
    await tester.tap(find.text('Voir mon journal'));
    expect(clicked, isTrue);
  });
}
