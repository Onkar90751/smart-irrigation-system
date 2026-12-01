# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [2.0.0] - 2026-11-29

### Added
- **Independent Demonstration Mode**: Explore simulated soil moisture, temperature, humidity, virtual pump control, and fault injection (dry soil, low water, sensor fault, offline) without physical ESP32 hardware or Firebase credentials.
- **Modular Flutter Architecture**: Separated domain models (`lib/models/irrigation_models.dart`), storage caching (`lib/services/storage_service.dart`), backend clients (`lib/services/irrigation_backend.dart`), controller (`lib/controllers/dashboard_controller.dart`), charts (`lib/ui/widgets/irrigation_charts.dart`), and configuration dialog (`lib/ui/widgets/settings_sheet.dart`).
- **Temperature & Humidity UI + Charts**: Real-time DHT telemetry display and trend visualization alongside soil moisture thresholds and pump activity step charts.
- **Offline Caching & Reconnection**: Persists last valid hardware reading and history buffer via `shared_preferences`; bounded exponential backoff reconnection for ESP LAN polling.
- **Configurable Thresholds & Irrigation Schedules**: Editable ON/OFF moisture thresholds (enforcing >=5% hysteresis), max continuous pump runtime cutoff, and app-managed irrigation schedules.
- **ESP32 Primary + ESP8266 Compatible Firmware**: Upgraded `esp32_irrigation_system.ino` with safe boot relay state, non-blocking ADC circular averaging, cached DHT intervals, invalid sensor fault shutdown, bounded Wi-Fi backoff, Bearer/X-API-Key command authentication, command deduplication, rate limiting, and `secrets.example.h`.
- **Firebase Auth & Least-Privilege Rules**: Added `firebase_auth` integration and `database.rules.json` requiring `auth != null` with telemetry/control schema validation.
- **Automated Test Suite**: Added unit and widget tests under `test/` covering parsing, hysteresis, auto-control, manual override, invalid readings, reconnection, auth boundaries, offline cache, demo isolation, and UI interactions.
- **Open-Source Governance & CI/CD**: Added `SECURITY.md`, `CODE_OF_CONDUCT.md`, `ROADMAP.md`, `SUPPORT.md`, `.github/CODEOWNERS`, `lib/firebase_options.example.dart`, and `.github/workflows/ci.yml`.
- **Restored Android Build Configuration**: Added Gradle build configuration and permissions for `flutter build apk --debug`.

### Changed
- Replaced deprecated `withOpacity` and `Switch.adaptive` `activeColor` APIs with Flutter 3.x `withValues(alpha: ...)` and `activeThumbColor`.
- Upgraded `lib/network_discovery_service.dart` to be web-safe (`kIsWeb` guard) and probe `/status` in parallel batches.
- Removed hardcoded Firebase URLs from `lib/main.dart` in favor of `--dart-define` / `AppConfig` and `firebase_options.example.dart`.
- Updated `pubspec.yaml` dependencies and bumped version to `2.0.0+2`.

### Security
- Fixed critical firmware boot bug where `digitalWrite(RELAY_PIN, LOW)` could energize active-LOW relays at power-on.
- Removed tracked local machine paths (`android/local.properties`, `.idea/workspace.xml`) from Git index and expanded `.gitignore`.

## [1.0.0] - 2025-10-31

### Added
- Initial Flutter irrigation monitoring dashboard with Firebase Realtime Database integration, `fl_chart` visualizations, dark mode, network discovery utility, and ESP8266 firmware sketch.

[2.0.0]: https://github.com/laxmanbirajdar/smart-irrigation-system/compare/v1.0.0...v2.0.0
[1.0.0]: https://github.com/laxmanbirajdar/smart-irrigation-system/releases/tag/v1.0.0
