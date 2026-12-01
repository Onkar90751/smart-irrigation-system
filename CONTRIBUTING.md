# Contributing to Smart Irrigation System

Thank you for considering contributing to this open-source project!

## Code of Conduct

All contributors and maintainers agree to follow our [Code of Conduct](CODE_OF_CONDUCT.md).

## How to Contribute

### Reporting Bugs
Open an issue using the **Bug Report** template and include:
- Clear problem description and reproduction steps
- Platform (`Web`, `Android`, `Windows`, `Linux`, `macOS`, or `ESP32`/`ESP8266`)
- Source mode (`Demo`, `ESP LAN`, or `Firebase`)
- Output from `flutter analyze` or Serial Monitor logs (redact any Wi-Fi passwords or API tokens!)

### Suggesting Features
Use the **Feature Request** template and clearly describe the agricultural, educational, or engineering use case. Please note whether the feature requires additional hardware sensors.

### Pull Request Process

1. **Fork and clone the repository**
   ```bash
   git clone https://github.com/laxmanbirajdar/smart-irrigation-system.git
   cd smart-irrigation-system
   ```

2. **Create a descriptive branch**
   ```bash
   git checkout -b feat/your-feature-name
   ```

3. **Develop safely**
   - Never commit `secrets.h`, `lib/firebase_options.dart`, `google-services.json`, `GoogleService-Info.plist`, or API keys.
   - Follow [Effective Dart](https://dart.dev/guides/language/effective-dart) and keep logic modular and unit-tested.
   - Preserve existing GPIO assignments unless a verified compatibility issue requires a documented change.

4. **Run all local checks**
   ```bash
   flutter pub get
   dart format --output=none --set-exit-if-changed .
   flutter analyze
   flutter test
   flutter build web
   ```

5. **Commit with conventional messages**
   - `feat:` New feature
   - `fix:` Bug fix
   - `docs:` Documentation update
   - `refactor:` Code refactoring
   - `test:` Test additions/updates
   - `chore:` Maintenance / CI updates

6. **Push and open a Pull Request** against `main`.

## Security Disclosures

Please report vulnerabilities privately as described in [SECURITY.md](SECURITY.md) rather than opening a public issue.
