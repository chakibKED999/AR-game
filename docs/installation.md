# Installation & Running Elden Ring Mobile

[Back to README](../README.md) · [Verification](verification.md) · [Firebase Setup](firebase.md)

## Prerequisites

- Flutter 3.47+ & Dart 3.13+
- Android Studio / Android SDK (API 36/37, ADB in PATH or `ANDROID_HOME`)
- Python 3.12 or 3.13
- Node.js 22+ with npm & JDK 21+

## Launch on Android via USB

```powershell
flutter pub get
python tool/local.py --android
```

## Local Wi-Fi Co-op Mode (Multiple Phones)

1. Ensure the host PC and all players' Android phones are on the **same Wi-Fi network** (allow Python & Node/Java through Windows Firewall on private Wi-Fi if prompted).
2. Start the host backend + Firebase Emulators:
   ```powershell
   python tool/local.py --wifi
   ```
   The terminal displays `Wi-Fi Co-op Host IP: <YOUR_PC_IP> (port 18000)`.
3. On each friend's phone, open **Elden Ring Mobile**, tap **Configure Wi-Fi** on the Sign-In screen, and tap **Auto-Discover Host on Wi-Fi** (or type `<YOUR_PC_IP>`).
4. Sign in, open **Arena → Wi-Fi Co-op**, host or join the 6-character lobby code, and fight Veyr together!
