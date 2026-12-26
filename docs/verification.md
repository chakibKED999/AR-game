# Verification & Test Suite

## Automated Checks

1. **Static Analysis**: `flutter analyze`
2. **Flutter Unit & Widget Tests**: `flutter test`
   - Covers Firebase local/cloud isolation startup, rank ties, token refresh & JSON API contract, auth validation/signup/reset, Sanctum dashboard, Trophy & Boss Stages sheet, Solo/Wi-Fi Co-op setup, AR Combat HUD + AI Room Scan + retry on network error, and Victory ResultView.
3. **Python Backend, YOLOX-S & Emulator Integration Tests**: `python tool/local.py --test`
   - Covers invalid targets, duplicate scan protection, 3 boss phase transitions, timed/badge/co-op bonuses, real `yolox_s.onnx` inference + doorway/wall cover geometry, Firestore security rules, concurrent shots, and live multi-client WebSocket Co-op battle synchronization.
4. **Android APK Build**: `flutter build apk --debug`
