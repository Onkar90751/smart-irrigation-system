# WARP.md

This file provides development guidance for working in this repository.

## Project Overview

Smart Irrigation System (V2.0) is an open-source Flutter + ESP32/ESP8266 IoT irrigation monitoring and control project supporting Web, Android, and desktop targets, with an isolated Demonstration Mode.

## Common Commands

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
flutter build web
flutter build apk --debug
```

## Architecture

- `lib/config/app_config.dart` — Compile-time `--dart-define` configuration (no hardcoded secrets).
- `lib/models/irrigation_models.dart` — Immutable models (`SensorReading`, `IrrigationThresholds`, `IrrigationSchedule`, `IrrigationAlert`, `PumpCommandAck`) and pure `IrrigationEvaluator`.
- `lib/services/storage_service.dart` — `SharedPreferences`-backed cache & settings persistence via `KeyValueStore`.
- `lib/services/irrigation_backend.dart` — `DemoIrrigationBackend`, `EspDirectIrrigationBackend` (authenticated HTTP with bounded backoff), and `FirebaseIrrigationBackend` (Firebase Auth + RTDB).
- `lib/controllers/dashboard_controller.dart` — `ChangeNotifier` managing state, historical charts, offline fallback, alerts, and schedules.
- `lib/ui/widgets/` — Responsive charts (`irrigation_charts.dart`) and configuration dialog (`settings_sheet.dart`).
- `lib/network_discovery_service.dart` — Web-safe parallel LAN `/status` discovery helper.
- `esp32_irrigation_system.ino` — ESP32 primary / ESP8266 compatible firmware with `secrets.example.h`.
- `database.rules.json` — Least-privilege Firebase RTDB security rules.
