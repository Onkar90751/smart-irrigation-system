# Security Policy

## Supported Versions

| Version | Supported          |
| ------- | ------------------ |
| 2.0.x   | :white_check_mark: |
| < 2.0   | :x:                |

## Reporting a Vulnerability

Please **do not** report security vulnerabilities through public GitHub issues.

Instead, report security issues privately using one of the following methods:
1. **GitHub Private Vulnerability Reporting** (Security tab -> *Report a vulnerability* on `laxmanbirajdar/smart-irrigation-system`).
2. Direct private contact with the repository maintainers (`@laxmanbirajdar` / `@Onkar90751`).

Please include:
- A clear description of the vulnerability and affected component (Flutter app, ESP32/ESP8266 firmware, or Firebase rules).
- Steps to reproduce or proof-of-concept request/payload.
- Potential impact (e.g., unauthorized pump actuation, credential leakage).

We aim to acknowledge reports within **72 hours** and provide a remediation timeline after triage.

## Security Architecture & Deployment Guidelines

1. **Never commit secrets**:
   - Keep `lib/firebase_options.dart`, `google-services.json`, `GoogleService-Info.plist`, and `secrets.h` out of Git (`.gitignore` excludes them).
   - Use `secrets.example.h` and `lib/firebase_options.example.dart` as templates, or pass Firebase configuration via `--dart-define`.
2. **Firmware command authentication**:
   - Configure a strong random `DEVICE_API_TOKEN` in `secrets.h`.
   - `/control` and `/config` require `Authorization: Bearer <token>` or `X-API-Key: <token>` when `secrets.h` is present.
   - Set `CORS_ALLOWED_ORIGIN` in `secrets.h` to your specific client origin rather than `*`.
3. **Firebase least privilege**:
   - Deploy `database.rules.json` to Firebase Realtime Database so all reads/writes require `auth != null` and strictly validate telemetry ranges and pump state values.
4. **Physical hardware safety**:
   - Always test relay polarity (`RELAY_ACTIVE_LOW`) without mains/high-current pump loads attached first.
   - Keep `max_runtime_sec` configured to prevent flooding or dry-running if connectivity drops.
