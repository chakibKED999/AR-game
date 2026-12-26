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
  unlocked: ['Bellbreaker', 'Relic Seeker'],
  stats: PlayerStats(bossesSlain: 2, impsSlain: 7, scansVerified: 5, parries: 3),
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
    HistoryEntry(
      RoundState.fromJson({
        ...fixture['shot']['round'] as Json,
        'status': 'won',
        'impsSlain': 4,
        'parries': 2,
      }),
      DateTime(2026, 12, 12, 12, 30),
    ),
    HistoryEntry(
      RoundState.fromJson({
        ...fixture['shot']['round'] as Json,
        'status': 'finished',
        'phase': 2,
        'impsSlain': 2,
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
    if (sent == 1) throw const ApiError('Network unreachable');
    return shot;
  }

  @override
  Future<RoundState> finish(
    String roundId, {
    bool victory = false,
    int? bossHp,
    int impsSlain = 0,
    int parries = 0,
    int durationSec = 0,
    int coopPlayers = 1,
  }) async => RoundState.fromJson({
    ...fixture['shot']['round'] as Json,
    'status': 'won',
    'bossHp': 0,
    'points': 750,
    'bonus': 350,
    'impsSlain': impsSlain,
    'parries': parries,
    'badgesEarned': ['Bellbreaker', 'Relic Seeker'],
  });

  @override
  Future<Catalog> games() async => Catalog(catalog.games, null);

  @override
  Future<({List<LobbySummary> lobbies, List<String> hosts})> lobbies() async => (
    lobbies: [
      const LobbySummary(
        code: 'ELD42X',
        hostName: 'Yanis K.',
        status: 'waiting',
        playerCount: 1,
        timed: true,
        targets: ['cup', 'bottle', 'bowl'],
      ),
    ],
    hosts: const ['192.168.1.25'],
  );

  @override
  void close() {}
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget frame(Widget page) => RepaintBoundary(
  key: boundary,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: erTheme(),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('en'), Locale('fr')],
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

  test('Rank calculation handles ties and newcomers', () {
    expect(rankOf(rows, null), 0);
    expect(rankOf(rows, rows[3]), 3);
    expect(rankOf(rows, rows[4]), 5);
  });

  test('Token refreshed after 401 and photo JSON contract', () async {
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
    expect(response.aiDamage, 700);
    api.close();
  });

  testWidgets('Sign in, validation, account creation, and password reset', (
    tester,
  ) async {
    await phone(tester);
    await tester.pumpWidget(frame(LoginPage(DemoAuth())));
    await tester.pumpAndSettle();
    await preview(tester, 'connexion');
    await tester.tap(find.text('Enter the Lands Between'));
    await tester.pumpAndSettle();
    expect(find.textContaining('valid email address'), findsOneWidget);
    await tester.ensureVisible(find.text('Create Account'));
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();
    expect(find.text('First Name'), findsOneWidget);
    await preview(tester, 'inscription');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(find.text('Send Reset Link'), findsOneWidget);
  });

  for (final width in [320.0, 390.0, 600.0]) {
    testWidgets('Sanctum, Arena Setup, Leaderboard, and Chronicle at $width px', (
      tester,
    ) async {
      await phone(tester, width: width, height: width == 320 ? 620 : 844);
      await tester.pumpWidget(
        frame(
          HomePage(player: player, service: DemoAuth(), gameApi: DemoApi()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Welcome, Nour Amari'), findsOneWidget);
      expect(find.text('800'), findsOneWidget);
      expect(find.text('#2'), findsOneWidget);
      if (width == 390) await preview(tester, 'accueil');
      if (width == 390) {
        await tester.scrollUntilVisible(
          find.text('Trophies & Great Runes'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Trophies & Great Runes'));
        await tester.pumpAndSettle();
        expect(find.text('Bellbreaker'), findsOneWidget);
        expect(find.text('Oath of Co-op'), findsOneWidget);
        await preview(tester, 'collection');
        await tester.ensureVisible(find.text('Close'));
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
      }
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Arena'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Ancient Tome'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byType(ObjectTile), findsNWidgets(9));
      if (width == 390) await preview(tester, 'objets');
      await tester.ensureVisible(find.text('Sacred Chalice'));
      await tester.tap(find.text('Sacred Chalice'));
      await tester.pumpAndSettle();
      expect(find.text('2/3'), findsOneWidget);
      await tester.ensureVisible(find.text('Ancient Tome'));
      await tester.tap(find.text('Ancient Tome'));
      await tester.pumpAndSettle();
      expect(find.text('3/3'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Wi-Fi Co-op'),
        -250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Wi-Fi Co-op'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.textContaining('ELD42X'),
        250,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('ELD42X'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.emoji_events_outlined));
      await tester.pumpAndSettle();
      if (width == 390) await preview(tester, 'classement');
      expect(find.text('Nour A. • You'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.auto_stories_outlined));
      await tester.pumpAndSettle();
      if (width == 390) await preview(tester, 'journal');
      expect(find.text('DEMIGOD FELLED'), findsOneWidget);
    });
  }

  testWidgets('Resume active boss hunt without altering catalysts', (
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
            start: (
              targets, {
              required mode,
              required weapon,
              required timed,
              lobby,
            }) async {
              expect(targets, ['cup', 'bottle', 'bowl']);
              state = catalog.active;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ObjectTile), findsNothing);
    await tester.tap(find.text('Resume Hunt'));
    await tester.pumpAndSettle();
    expect(state, catalog.active);
  });

  testWidgets('AR Combat HUD, AI Room Scan, retry on network drop, and Victory', (
    tester,
  ) async {
    await phone(tester, width: 390, height: 844);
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
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('VEYR, THE HOLLOW BELL'), findsOneWidget);
    expect(find.text('Android Settings'), findsOneWidget);

    // Fire primary weapon & fire spell in AR arena
    await tester.tap(find.byIcon(Icons.gps_fixed_rounded));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.local_fire_department_rounded));
    await tester.pump();

    // Inject camera capture for AI Room Scan
    final photo = File('backend/tests/pause.png').readAsBytesSync();
    void capture() =>
        tester.widget<CameraPanel>(find.byType(CameraPanel)).onPhoto(photo);
    capture();
    await tester.pumpAndSettle();
    expect(api.sent, 0);
    await tester.tap(find.text('Retake Photo'));
    await tester.pumpAndSettle();
    capture();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Analyze Room Photo'));
    await tester.pumpAndSettle();
    expect(find.text('Network unreachable'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Analyze Room Photo'));
    await tester.pumpAndSettle();
    expect(api.sent, 2);
    expect(find.textContaining('+400 Runes'), findsOneWidget);
    await tester.tap(find.text('Return to AR Combat'));
    await tester.pump();
  });

  testWidgets('Victory ResultView displays Runes, Badges, and Chronicle button', (
    tester,
  ) async {
    await phone(tester);
    final bytes = File('backend/tests/pause.png').readAsBytesSync();
    final wonRound = RoundState.fromJson({
      ...fixture['shot']['round'] as Json,
      'status': 'won',
      'bossHp': 0,
      'points': 750,
      'bonus': 350,
      'impsSlain': 4,
      'parries': 2,
      'badgesEarned': ['Bellbreaker', 'Relic Seeker'],
    });
    var clicked = false;
    await tester.pumpWidget(
      frame(
        Scaffold(
          appBar: AppBar(title: const Text('Hunt Summary')),
          body: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: ResultView(
              round: wonRound,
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
    expect(find.text('+750 Runes'), findsOneWidget);
    expect(find.text('Bellbreaker'), findsOneWidget);
    await preview(tester, 'resultat');
    await tester.tap(find.text('View Chronicle'));
    expect(clicked, isTrue);
  });
}
