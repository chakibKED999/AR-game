# Elden Ring Mobile Architecture

## Three Mandatory Components (USTHB M2 SEM)

| Component | Responsibility | Main Files |
| --- | --- | --- |
| Flutter / Dart | Firebase Auth, dark Elden Ring UI, CameraX feed, Three.js `.glb` AR WebView, Combat HUD, Audio FX, Notifications, WebSocket Co-op | `lib/main.dart`, `auth_service.dart`, `home_page.dart`, `games_page.dart`, `play_page.dart`, `ar_arena.dart`, `camera_panel.dart`, `assets/ar/arena.html` |
| Python / FastAPI | Token verification, boss & catalyst rules, timed/badge scoring, WebSocket co-op room state & authoritative boss AI | `backend/main.py`, `backend/game.py`, `backend/coop.py`, `backend/store.py` |
| Pre-trained AI Model | Server-side YOLOX-S ONNX multi-object detection + doorway/wall cover geometry analyzer | `backend/vision.py`, `backend/models/yolox_s.onnx` |

## HTTP & WebSocket Endpoints

| Endpoint | Payload / Auth | Purpose |
| --- | --- | --- |
| `GET /health` | None | Verifies YOLOX-S model & active game module |
| `GET /v1/server-info` | None | Returns host LAN IPv4 addresses & port for Wi-Fi co-op |
| `GET /v1/games` | Bearer Token | Returns `eclipse_boss` catalog, stages, catalysts & active hunt |
| `POST /v1/rounds` | `gameId`, `targets`, `mode`, `weapon`, `timed` | Starts or resumes a hunt in Firestore |
| `POST /v1/rounds/{id}/shots` | `{"image":"<base64>"}` | Runs YOLOX-S + room geometry scan, updates cover & boss HP |
| `POST /v1/rounds/{id}/finish` | `victory`, `bossHp`, `impsSlain`, `parries`, `durationSec`, `coopPlayers` | Computes bonus Runes & badges, saves History & Leaderboard atomically |
| `GET /v1/lobbies` | Bearer Token | Lists open local Wi-Fi co-op lobbies |
| `POST /v1/lobbies` | `targets`, `weapon`, `timed` | Creates a 6-character co-op room |
| `POST /v1/lobbies/{code}/join` | `weapon` | Joins a lobby & scales boss HP fairly |
| `WS /v1/coop/ws/{code}` | `?token=<idToken>` | Synchronizes boss HP/actions, imps, room cover & ally tether beams |

## 3D Assets (`tool/build_models.py`)

Articulated binary glTF 2.0 (`.glb`) meshes are generated cleanly into `assets/ar/models/`:
- `veyr_boss.glb`: Cracked bronze cathedral bell helm, glowing ember eyes, chained gauntlets, tattered dark shroud, gothic cross greaves, and Solar Eclipse chest weakpoint.
- `imp_demon.glb`: Crouched horned Ash Imp minion with ember eyes.
- `eclipse_bow.glb`: First-person recurve bow and radiant arrow viewmodel.
