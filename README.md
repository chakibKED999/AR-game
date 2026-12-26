# Elden Ring Mobile · AR Boss Hunt & Wi-Fi Co-op

**Elden Ring Mobile** transforms your real-world room into an augmented-reality Souls-like boss arena. Face **Veyr, the Hollow Bell** and his summoned **Ash Imps** alone or with up to 4 friends over the same local Wi-Fi network, backed by server-side **YOLOX-S AI room vision** and **Firebase**.

**Elden Ring Mobile 2.0.0 for Android** · Flutter & Dart · FastAPI & WebSockets · Three.js `.glb` AR · YOLOX-S · Firebase  
[Installation](docs/installation.md) · [Architecture & API](docs/architecture.md) · [Tests & Verification](docs/verification.md)

## Gameplay & AR Features

- **Real-Time 3D AR Boss Over Live Camera**: Articulated `.glb` models (`veyr_boss.glb`, `imp_demon.glb`, `eclipse_bow.glb`) rendered with PBR bronze/obsidian lighting over the Android camera feed with gyroscope & touch tracking.
- **Room-Adaptive Environmental Cover**: Camera snapshots sent via HTTP JSON to FastAPI + **YOLOX-S ONNX** detect physical room furniture (`chair`, `couch`, `dining table`, `bed`, `tv`, etc.), catalysts, and vertical **doorway/wall apertures**. Depth-buffer AR occluders let Veyr peek from behind your doorway wall and emerge into your room.
- **3 Escalating Boss Stages**:
  1. **Stage I · Threshold Stalker** (100%–66% HP): Doorway peeks, slow bell slams, Ash Imp summons.
  2. **Stage II · Bell of Cinders** (66%–33% HP): Faster stalks, Solar Eclipse chest weakpoint exposed, dual Imps.
  3. **Stage III · Eclipse Unchained** (<33% HP): Enraged crimson aura, rapid chain-slams, cover ambushes, and imp swarms.
- **Souls-Like Combat HUD**: Fire **Eclipse Bow** arrows at the glowing chest weakpoint, cast **Cinder Flame** AoE spells, **Iron Parry** telegraphed slams with the **Shield**, **Dodge Roll**, and trigger **AI Room Scans** for catalyst combos & healing.
- **Solo & Local Wi-Fi Co-op Lobbies**: Create or join a 6-character Wi-Fi co-op room (auto-discovered via UDP port `18001` or LAN IP). Teammates share Boss HP/Phase in real time via WebSockets and cast visible arcane tether beams onto Veyr.
- **Firebase Auth, Chronicle, Trophies & Global Leaderboard**: Full account creation, session persistence, password reset, per-round history, unlocked badges (`Bellbreaker`, `Relic Seeker`, `Solar Speedrunner`, `Oath of Co-op`, `Imp Slayer`, `Iron Parry`), personal stats, sound FX, and Android notifications.

## Running on Android (USB & Local Wi-Fi Co-op)

1. Connect an Android device (or launch an Android emulator) with USB debugging enabled.
2. Run [Lancer-Android.cmd](Lancer-Android.cmd) or execute:

```powershell
flutter pub get
python tool/local.py --android
```

3. For **Wi-Fi Co-op** with friends on the same network:
   - Keep `python tool/local.py --usb` (or `--wifi`) running on the host PC — it binds `0.0.0.0:18000` (API/WebSocket), `0.0.0.0:19099` (Auth), `0.0.0.0:18080` (Firestore), and prints your PC's Wi-Fi IP.
   - On friends' phones, tap **Configure Wi-Fi** on the Sign-In screen and choose **Auto-Discover Host on Wi-Fi** (or enter the host PC IP).
   - Host a lobby in **Arena → Wi-Fi Co-op**, share the 6-letter Lobby Code, and begin the hunt together.

## Verification

```powershell
flutter analyze
flutter test
python tool/local.py --test
```

---

**USTHB · M2 IV · Systèmes Mobiles (SEM) · 2026–2027**
"# AR-game" 
