import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../models/irrigation_models.dart';

/// Abstraction over persistent storage so tests can run in-memory without
/// platform channels.
abstract class KeyValueStore {
  Future<String?> getString(String key);
  Future<bool> setString(String key, String value);
  Future<bool?> getBool(String key);
  Future<bool> setBool(String key, bool value);
  Future<double?> getDouble(String key);
  Future<bool> setDouble(String key, double value);
}

class SharedPrefsKeyValueStore implements KeyValueStore {
  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async =>
      _prefs ??= await SharedPreferences.getInstance();

  @override
  Future<String?> getString(String key) async =>
      (await _instance()).getString(key);

  @override
  Future<bool> setString(String key, String value) async =>
      (await _instance()).setString(key, value);

  @override
  Future<bool?> getBool(String key) async => (await _instance()).getBool(key);

  @override
  Future<bool> setBool(String key, bool value) async =>
      (await _instance()).setBool(key, value);

  @override
  Future<double?> getDouble(String key) async =>
      (await _instance()).getDouble(key);

  @override
  Future<bool> setDouble(String key, double value) async =>
      (await _instance()).setDouble(key, value);
}

class InMemoryKeyValueStore implements KeyValueStore {
  final Map<String, Object> _data = {};

  @override
  Future<String?> getString(String key) async => _data[key] as String?;

  @override
  Future<bool> setString(String key, String value) async {
    _data[key] = value;
    return true;
  }

  @override
  Future<bool?> getBool(String key) async => _data[key] as bool?;

  @override
  Future<bool> setBool(String key, bool value) async {
    _data[key] = value;
    return true;
  }

  @override
  Future<double?> getDouble(String key) async => _data[key] as double?;

  @override
  Future<bool> setDouble(String key, double value) async {
    _data[key] = value;
    return true;
  }
}

class StorageService {
  static const _kDarkMode = 'irrigation_dark_mode';
  static const _kSourceMode = 'irrigation_source_mode';
  static const _kEspBaseUrl = 'irrigation_esp_url';
  static const _kThresholds = 'irrigation_thresholds';
  static const _kSchedules = 'irrigation_schedules';
  static const _kCachedReading = 'irrigation_cached_reading';
  static const _kHistoryBuffer = 'irrigation_history_buffer';
  static const _kPumpWattage = 'irrigation_pump_wattage';
  static const _kElectricityRate = 'irrigation_electricity_rate';
  static const _kAutoEnabled = 'irrigation_auto_enabled';
  static const _kMaxHistoryItems = 120;

  final KeyValueStore _store;

  StorageService({KeyValueStore? store})
      : _store = store ?? SharedPrefsKeyValueStore();

  Future<bool> loadDarkMode() async =>
      (await _store.getBool(_kDarkMode)) ?? false;
  Future<void> saveDarkMode(bool value) => _store.setBool(_kDarkMode, value);

  Future<bool> loadAutoEnabled() async =>
      (await _store.getBool(_kAutoEnabled)) ?? true;
  Future<void> saveAutoEnabled(bool value) =>
      _store.setBool(_kAutoEnabled, value);

  Future<DataSourceMode> loadSourceMode(
      {required bool firebaseAvailable}) async {
    final raw = await _store.getString(_kSourceMode);
    if (raw != null) {
      for (final mode in DataSourceMode.values) {
        if (mode.name == raw) {
          if (mode == DataSourceMode.firebase && !firebaseAvailable) {
            return DataSourceMode.demo;
          }
          return mode;
        }
      }
    }
    return firebaseAvailable ? DataSourceMode.firebase : DataSourceMode.demo;
  }

  Future<void> saveSourceMode(DataSourceMode mode) =>
      _store.setString(_kSourceMode, mode.name);

  Future<String> loadEspBaseUrl() async =>
      (await _store.getString(_kEspBaseUrl)) ?? AppConfig.defaultEspUrl;

  Future<void> saveEspBaseUrl(String url) =>
      _store.setString(_kEspBaseUrl, url);

  Future<double> loadPumpWattage() async =>
      (await _store.getDouble(_kPumpWattage)) ?? 750.0;
  Future<void> savePumpWattage(double watts) =>
      _store.setDouble(_kPumpWattage, watts);

  Future<double> loadElectricityRate() async =>
      (await _store.getDouble(_kElectricityRate)) ?? 7.5;
  Future<void> saveElectricityRate(double rate) =>
      _store.setDouble(_kElectricityRate, rate);

  Future<IrrigationThresholds> loadThresholds() async {
    final raw = await _store.getString(_kThresholds);
    if (raw == null || raw.isEmpty) return const IrrigationThresholds();
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return IrrigationThresholds.fromJson(decoded);
    } catch (_) {
      return const IrrigationThresholds();
    }
  }

  Future<void> saveThresholds(IrrigationThresholds thresholds) =>
      _store.setString(_kThresholds, jsonEncode(thresholds.toJson()));

  Future<List<IrrigationSchedule>> loadSchedules() async {
    final raw = await _store.getString(_kSchedules);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map>()
          .map((e) => IrrigationSchedule.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveSchedules(List<IrrigationSchedule> schedules) =>
      _store.setString(
        _kSchedules,
        jsonEncode(schedules.map((s) => s.toJson()).toList()),
      );

  Future<SensorReading?> loadCachedReading() async {
    final raw = await _store.getString(_kCachedReading);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return SensorReading.fromMap(map, isCached: true);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCachedReading(SensorReading reading) async {
    if (reading.isSimulated) {
      return; // Never pollute hardware cache with demo data
    }
    await _store.setString(_kCachedReading, jsonEncode(reading.toJson()));
  }

  Future<List<SensorReading>> loadHistoryBuffer() async {
    final raw = await _store.getString(_kHistoryBuffer);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map>()
          .map((e) => SensorReading.fromMap(
                Map<String, dynamic>.from(e),
                isCached: true,
              ))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveHistoryBuffer(List<SensorReading> readings) async {
    final realReadings = readings.where((r) => !r.isSimulated).toList();
    final trimmed = realReadings.length > _kMaxHistoryItems
        ? realReadings.sublist(realReadings.length - _kMaxHistoryItems)
        : realReadings;
    await _store.setString(
      _kHistoryBuffer,
      jsonEncode(trimmed.map((r) => r.toJson()).toList()),
    );
  }
}
