import 'package:firebase_core/firebase_core.dart';

/// Runtime configuration read from `--dart-define` flags with safe defaults.
/// Avoid hardcoding sensitive keys or production credentials in source code.
class AppConfig {
  static const String appVersion = '2.0.0';

  /// Optional Firebase Realtime Database URL passed via:
  /// `--dart-define=FIREBASE_DATABASE_URL=https://...`
  static const String firebaseDatabaseUrl = String.fromEnvironment(
    'FIREBASE_DATABASE_URL',
    defaultValue: '',
  );

  /// Firebase Realtime Database path for telemetry & control.
  static const String firebaseRootPath = String.fromEnvironment(
    'FIREBASE_RTDB_ROOT',
    defaultValue: 'devices/default',
  );

  /// Optional default ESP32/ESP8266 base URL for LAN mode.
  static const String defaultEspUrl = String.fromEnvironment(
    'DEFAULT_ESP_URL',
    defaultValue: 'http://192.168.4.1',
  );

  static const String firebaseApiKey = String.fromEnvironment(
    'FIREBASE_API_KEY',
    defaultValue: '',
  );

  static const String firebaseAppId = String.fromEnvironment(
    'FIREBASE_APP_ID',
    defaultValue: '',
  );

  static const String firebaseMessagingSenderId = String.fromEnvironment(
    'FIREBASE_MESSAGING_SENDER_ID',
    defaultValue: '',
  );

  static const String firebaseProjectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: '',
  );

  static const String firebaseAuthDomain = String.fromEnvironment(
    'FIREBASE_AUTH_DOMAIN',
    defaultValue: '',
  );

  static bool isFirebaseConfigured([String? optionsApiKey]) {
    final key =
        firebaseApiKey.isNotEmpty ? firebaseApiKey : (optionsApiKey ?? '');
    return key.isNotEmpty &&
        key != 'YOUR_FIREBASE_API_KEY' &&
        !key.startsWith('YOUR_') &&
        firebaseAppId.isNotEmpty &&
        firebaseProjectId.isNotEmpty;
  }

  /// Builds [FirebaseOptions] from `--dart-define` values when supplied.
  /// Returns `null` when Firebase has not been configured.
  static FirebaseOptions? firebaseOptionsFromEnv() {
    if (!isFirebaseConfigured()) return null;
    return FirebaseOptions(
      apiKey: firebaseApiKey,
      appId: firebaseAppId,
      messagingSenderId: firebaseMessagingSenderId,
      projectId: firebaseProjectId,
      authDomain: firebaseAuthDomain.isNotEmpty ? firebaseAuthDomain : null,
      databaseURL: firebaseDatabaseUrl.isNotEmpty ? firebaseDatabaseUrl : null,
    );
  }
}
