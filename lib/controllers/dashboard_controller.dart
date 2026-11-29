import 'dart:async';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import '../config/app_config.dart';
import '../models/irrigation_models.dart';
import '../services/irrigation_backend.dart';
import '../services/storage_service.dart';

typedef BackendFactory = IrrigationBackend Function(
  DataSourceMode mode, {
  required String espBaseUrl,
  required String espApiToken,
  required String firebaseDatabaseUrl,
  required String firebaseRootPath,
});

class DashboardController extends ChangeNotifier {
  static const int maxChartPoints = 120;

  final StorageService _storage;
  final bool firebaseAvailable;
  final BackendFactory? _backendFactory;

  IrrigationBackend? _backend;
  StreamSubscription<SensorReading>? _readingSub;
  StreamSubscription<DeviceConnectionState>? _connectionSub;
  Timer? _staleCheckTimer;
  Timer? _scheduleTimer;

  bool _initialized = false;
  bool _isLoading = true;
  bool _isDarkMode = false;
  bool _autoEnabled = true;
  DataSourceMode _sourceMode = DataSourceMode.demo;
  DeviceConnectionState _connectionState = DeviceConnectionState.connecting;

  String _espBaseUrl = AppConfig.defaultEspUrl;
  String _espApiToken = ''; // Held in memory only for security
  final String _firebaseDatabaseUrl = AppConfig.firebaseDatabaseUrl;
  final String _firebaseRootPath = AppConfig.firebaseRootPath;

  IrrigationThresholds _thresholds = const IrrigationThresholds();
  List<IrrigationSchedule> _schedules = [];
  double _pumpWattage = 750.0;
  double _electricityRatePerKWh = 7.5;

  SensorReading? _latestReading;
  PumpCommandAck? _lastCommandAck;
  DateTime? _sessionStartTime;
  DateTime? _lastReadingReceivedAt;
  String? _lastScheduledMinuteKey;

  final List<SensorReading> _history = [];
  final List<String> _debugLogs = [];

  DashboardController({
    StorageService? storage,
    required this.firebaseAvailable,
    BackendFactory? backendFactory,
  })  : _storage = storage ?? StorageService(),
        _backendFactory = backendFactory;

  // Getters
  bool get initialized => _initialized;
  bool get isLoading => _isLoading;
  bool get isDarkMode => _isDarkMode;
  bool get autoEnabled => _autoEnabled;
  DataSourceMode get sourceMode => _sourceMode;
  DeviceConnectionState get connectionState => _connectionState;
  String get espBaseUrl => _espBaseUrl;
  String get espApiToken => _espApiToken;
  IrrigationThresholds get thresholds => _thresholds;
  List<IrrigationSchedule> get schedules => List.unmodifiable(_schedules);
  double get pumpWattage => _pumpWattage;
  double get electricityRatePerKWh => _electricityRatePerKWh;
  SensorReading? get latestReading => _latestReading;
  PumpCommandAck? get lastCommandAck => _lastCommandAck;
  List<SensorReading> get history => List.unmodifiable(_history);
  List<String> get debugLogs => List.unmodifiable(_debugLogs);

  bool get isDemoMode => _sourceMode == DataSourceMode.demo;

  DemoIrrigationBackend? get demoBackend => _backend is DemoIrrigationBackend
      ? _backend as DemoIrrigationBackend
      : null;

  List<IrrigationAlert> get activeAlerts => IrrigationEvaluator.evaluateAlerts(
        reading: _latestReading,
        thresholds: _thresholds,
        connectionState: _connectionState,
      );

  double get totalRuntimeSeconds =>
      (_latestReading?.totalRuntimeSec ?? 0).toDouble();

  double get energyConsumedKWh =>
      (totalRuntimeSeconds / 3600.0) * (_pumpWattage / 1000.0);

  double get totalElectricityCost => energyConsumedKWh * _electricityRatePerKWh;

  List<FlSpot> get soilMoistureSpots =>
      _toSpots((r) => r.soilPercent.toDouble());

  List<FlSpot> get temperatureSpots => _toSpots((r) => r.temperatureC);

  List<FlSpot> get humiditySpots => _toSpots((r) => r.humidityPercent);

  List<FlSpot> get pumpStatusSpots => _toSpots((r) => r.pumpOn ? 1.0 : 0.0);

  List<FlSpot> get energySpots =>
      _toSpots((r) => (r.totalRuntimeSec / 3600.0) * (_pumpWattage / 1000.0));

  List<FlSpot> get costSpots => _toSpots((r) =>
      (r.totalRuntimeSec / 3600.0) *
      (_pumpWattage / 1000.0) *
      _electricityRatePerKWh);

  List<FlSpot> _toSpots(double? Function(SensorReading) selector) {
    if (_history.isEmpty || _sessionStartTime == null) return const [];
    final spots = <FlSpot>[];
    for (final reading in _history) {
      final y = selector(reading);
      if (y == null) continue;
      final x = reading.timestamp
          .difference(_sessionStartTime!)
          .inSeconds
          .toDouble()
          .clamp(0.0, double.infinity);
      spots.add(FlSpot(x, y));
    }
    return spots;
  }

  Future<void> initialize({DataSourceMode? initialModeOverride}) async {
    if (_initialized) return;
    _sessionStartTime = DateTime.now();

    _isDarkMode = await _storage.loadDarkMode();
    _autoEnabled = await _storage.loadAutoEnabled();
    _espBaseUrl = await _storage.loadEspBaseUrl();
    _thresholds = await _storage.loadThresholds();
    _schedules = await _storage.loadSchedules();
    _pumpWattage = await _storage.loadPumpWattage();
    _electricityRatePerKWh = await _storage.loadElectricityRate();

    _sourceMode = initialModeOverride ??
        await _storage.loadSourceMode(firebaseAvailable: firebaseAvailable);

    // Load cached offline reading/history for non-demo modes
    if (_sourceMode != DataSourceMode.demo) {
      final cached = await _storage.loadCachedReading();
      final cachedHist = await _storage.loadHistoryBuffer();
      if (cached != null) {
        _latestReading = cached;
      }
      if (cachedHist.isNotEmpty) {
        _history.addAll(cachedHist);
        _sessionStartTime = cachedHist.first.timestamp;
      }
    }

    _initialized = true;
    _log('Initialized controller in ${_sourceMode.name} mode.');
    await _startBackend(_sourceMode);
    _startTimers();
    _isLoading = false;
    notifyListeners();
  }

  void _startTimers() {
    _staleCheckTimer?.cancel();
    _staleCheckTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_lastReadingReceivedAt == null) return;
      final elapsed = DateTime.now().difference(_lastReadingReceivedAt!);
      if (elapsed.inSeconds > 15 &&
          _connectionState == DeviceConnectionState.online) {
        _connectionState = DeviceConnectionState.offline;
        if (_latestReading != null) {
          _latestReading = _latestReading!.copyWith(isCached: true);
        }
        _log('Device telemetry stale (>15s). Marked offline.');
        notifyListeners();
      }
    });

    _scheduleTimer?.cancel();
    _scheduleTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      evaluateSchedulesAt(DateTime.now());
    });
  }

  /// Evaluates enabled schedules at [now], triggering pump if matched.
  Future<void> evaluateSchedulesAt(DateTime now) async {
    final minuteKey =
        '${now.year}-${now.month}-${now.day}-${now.hour}-${now.minute}';
    if (minuteKey == _lastScheduledMinuteKey) return;

    for (final schedule in _schedules) {
      if (schedule.matchesMinute(now)) {
        _lastScheduledMinuteKey = minuteKey;
        _log(
            'Executing schedule "${schedule.label}" (${schedule.durationSec}s).');
        await setPump(true, commandId: 'sched_${schedule.id}_$minuteKey');
        break;
      }
    }
  }

  IrrigationBackend _createBackend(DataSourceMode mode) {
    if (_backendFactory != null) {
      return _backendFactory(
        mode,
        espBaseUrl: _espBaseUrl,
        espApiToken: _espApiToken,
        firebaseDatabaseUrl: _firebaseDatabaseUrl,
        firebaseRootPath: _firebaseRootPath,
      );
    }

    switch (mode) {
      case DataSourceMode.demo:
        return DemoIrrigationBackend();
      case DataSourceMode.espDirect:
        return EspDirectIrrigationBackend(
          baseUrl: _espBaseUrl,
          apiToken: _espApiToken,
        );
      case DataSourceMode.firebase:
        return FirebaseIrrigationBackend(
          databaseUrl: _firebaseDatabaseUrl,
          rootPath: _firebaseRootPath,
        );
    }
  }

  Future<void> _startBackend(DataSourceMode mode) async {
    await _readingSub?.cancel();
    await _connectionSub?.cancel();
    _backend?.dispose();

    _connectionState = DeviceConnectionState.connecting;
    _backend = _createBackend(mode);

    _connectionSub = _backend!.connectionStream.listen((state) {
      if (_connectionState != state) {
        _connectionState = state;
        if (state == DeviceConnectionState.offline && _latestReading != null) {
          _latestReading = _latestReading!.copyWith(isCached: true);
        }
        _log('Connection state -> ${state.name}');
        notifyListeners();
      }
    });

    _readingSub = _backend!.readingsStream.listen((reading) {
      _handleIncomingReading(reading);
    });

    await _backend!.start();
    await _backend!.updateThresholds(_thresholds);
  }

  void _handleIncomingReading(SensorReading reading) {
    _lastReadingReceivedAt = DateTime.now();
    _latestReading = reading;
    _connectionState = DeviceConnectionState.online;

    _history.add(reading);
    if (_history.length > maxChartPoints) {
      _history.removeAt(0);
    }

    if (!reading.isSimulated) {
      unawaited(_storage.saveCachedReading(reading));
      unawaited(_storage.saveHistoryBuffer(_history));
    }

    notifyListeners();
  }

  Future<void> switchSourceMode(DataSourceMode nextMode) async {
    if (nextMode == DataSourceMode.firebase && !firebaseAvailable) {
      _log('Cannot switch to Firebase: Firebase is not configured.');
      return;
    }
    _sourceMode = nextMode;
    await _storage.saveSourceMode(nextMode);
    _history.clear();
    _sessionStartTime = DateTime.now();
    _latestReading = nextMode == DataSourceMode.demo
        ? null
        : await _storage.loadCachedReading();
    _log('Switched source mode to ${nextMode.name}.');
    await _startBackend(nextMode);
    notifyListeners();
  }

  Future<void> updateEspConnection({
    required String baseUrl,
    String? apiToken,
  }) async {
    _espBaseUrl = baseUrl.trim();
    if (apiToken != null) {
      _espApiToken = apiToken.trim();
    }
    await _storage.saveEspBaseUrl(_espBaseUrl);
    if (_sourceMode == DataSourceMode.espDirect) {
      await _startBackend(DataSourceMode.espDirect);
    }
    notifyListeners();
  }

  Future<void> reconnect() async {
    _log('Manual reconnect requested.');
    await _backend?.reconnect();
  }

  Future<void> toggleTheme() async {
    _isDarkMode = !_isDarkMode;
    await _storage.saveDarkMode(_isDarkMode);
    notifyListeners();
  }

  Future<PumpCommandAck> setPump(bool on, {String? commandId}) async {
    if (_backend == null) {
      return PumpCommandAck(
        ok: false,
        pumpOn: !on,
        ackId: 'no_backend',
        message: 'Backend unavailable.',
        timestamp: DateTime.now(),
      );
    }
    final ack = await _backend!.setPump(on, commandId: commandId);
    _lastCommandAck = ack;
    _log(
      'Pump command (${on ? "ON" : "OFF"}) -> ok=${ack.ok} ack=${ack.ackId} (${ack.message})',
    );
    notifyListeners();
    return ack;
  }

  Future<bool> setAutoMode(bool enabled) async {
    _autoEnabled = enabled;
    await _storage.saveAutoEnabled(enabled);
    final ok = await _backend?.setAutoMode(enabled) ?? false;
    _log(
        'Auto irrigation mode ${enabled ? "ENABLED" : "DISABLED"} (synced=$ok).');
    notifyListeners();
    return ok;
  }

  Future<String?> updateThresholds(IrrigationThresholds next) async {
    final err = next.validate();
    if (err != null) return err;
    _thresholds = next;
    await _storage.saveThresholds(next);
    final synced = await _backend?.updateThresholds(next) ?? false;
    _log(
      'Updated thresholds: ON<=${next.onThreshold}%, OFF>=${next.offThreshold}%, max=${next.maxRuntimeSec}s (synced=$synced).',
    );
    notifyListeners();
    return null;
  }

  Future<void> clearSafetyLockout() async {
    final ok = await _backend?.clearSafetyLockout() ?? false;
    _log('Clear safety lockout -> $ok');
    notifyListeners();
  }

  Future<void> addSchedule(IrrigationSchedule schedule) async {
    _schedules = [..._schedules, schedule];
    await _storage.saveSchedules(_schedules);
    _log('Added schedule "${schedule.label}" at ${schedule.formattedTime()}.');
    notifyListeners();
  }

  Future<void> toggleSchedule(String id, bool enabled) async {
    _schedules = _schedules
        .map((s) => s.id == id ? s.copyWith(enabled: enabled) : s)
        .toList();
    await _storage.saveSchedules(_schedules);
    notifyListeners();
  }

  Future<void> removeSchedule(String id) async {
    _schedules = _schedules.where((s) => s.id != id).toList();
    await _storage.saveSchedules(_schedules);
    notifyListeners();
  }

  Future<void> updateEnergySettings({
    required double wattage,
    required double ratePerKWh,
  }) async {
    if (wattage > 0) {
      _pumpWattage = wattage;
      await _storage.savePumpWattage(wattage);
    }
    if (ratePerKWh >= 0) {
      _electricityRatePerKWh = ratePerKWh;
      await _storage.saveElectricityRate(ratePerKWh);
    }
    notifyListeners();
  }

  void _log(String message) {
    final entry = '[${DateTime.now().toIso8601String()}] $message';
    debugPrint(entry);
    _debugLogs.insert(0, entry);
    if (_debugLogs.length > 100) {
      _debugLogs.removeLast();
    }
  }

  @override
  void dispose() {
    _staleCheckTimer?.cancel();
    _scheduleTimer?.cancel();
    _readingSub?.cancel();
    _connectionSub?.cancel();
    _backend?.dispose();
    super.dispose();
  }
}
