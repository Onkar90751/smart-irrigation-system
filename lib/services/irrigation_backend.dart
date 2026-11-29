import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:http/http.dart' as http;
import '../models/irrigation_models.dart';

/// Unified interface implemented by Demo, Direct ESP HTTP, and Firebase backends.
abstract class IrrigationBackend {
  DataSourceMode get mode;
  Stream<SensorReading> get readingsStream;
  Stream<DeviceConnectionState> get connectionStream;

  Future<void> start();
  Future<void> reconnect();
  Future<PumpCommandAck> setPump(bool on, {String? commandId});
  Future<bool> setAutoMode(bool enabled);
  Future<bool> updateThresholds(IrrigationThresholds thresholds);
  Future<bool> clearSafetyLockout();
  void dispose();
}

/// Strictly isolated demonstration backend for testing and exploration without
/// physical ESP32 hardware, Firebase credentials, or irrigation pumps.
class DemoIrrigationBackend implements IrrigationBackend {
  final Duration tickInterval;
  final _readingsController = StreamController<SensorReading>.broadcast();
  final _connectionController =
      StreamController<DeviceConnectionState>.broadcast();

  Timer? _timer;
  int _tick = 0;
  double _soil = 38.0;
  double _temp = 26.4;
  double _humidity = 58.0;
  bool _pumpOn = false;
  bool _autoMode = true;
  bool _manualOverride = false;
  DateTime? _overrideUntil;
  DateTime? _pumpStartedAt;
  int _totalRuntimeSec = 0;
  bool _safetyLockout = false;
  String _lockoutReason = '';
  bool _simulateSoilFault = false;
  bool _simulateLowWater = false;
  bool _simulateOffline = false;
  IrrigationThresholds _thresholds = const IrrigationThresholds();
  String? _lastCommandId;

  DemoIrrigationBackend({
    this.tickInterval = const Duration(seconds: 2),
  });

  @override
  DataSourceMode get mode => DataSourceMode.demo;

  @override
  Stream<SensorReading> get readingsStream => _readingsController.stream;

  @override
  Stream<DeviceConnectionState> get connectionStream =>
      _connectionController.stream;

  bool get simulateSoilFault => _simulateSoilFault;
  bool get simulateLowWater => _simulateLowWater;
  bool get simulateOffline => _simulateOffline;

  void setSimulatedConditions({
    bool? soilFault,
    bool? lowWater,
    bool? offline,
    int? soilPercent,
  }) {
    if (soilFault != null) _simulateSoilFault = soilFault;
    if (lowWater != null) _simulateLowWater = lowWater;
    if (offline != null) _simulateOffline = offline;
    if (soilPercent != null) _soil = soilPercent.clamp(0, 100).toDouble();

    if (_simulateOffline) {
      _connectionController.add(DeviceConnectionState.offline);
    } else {
      _connectionController.add(DeviceConnectionState.online);
      _emitTick();
    }
  }

  @override
  Future<void> start() async {
    _connectionController.add(DeviceConnectionState.online);
    _emitTick();
    _timer?.cancel();
    _timer = Timer.periodic(tickInterval, (_) => _stepSimulation());
  }

  @override
  Future<void> reconnect() async {
    _simulateOffline = false;
    _connectionController.add(DeviceConnectionState.connecting);
    await Future<void>.delayed(const Duration(milliseconds: 250));
    _connectionController.add(DeviceConnectionState.online);
    _emitTick();
  }

  void _stepSimulation() {
    if (_simulateOffline) {
      _connectionController.add(DeviceConnectionState.offline);
      return;
    }

    _tick++;
    final now = DateTime.now();

    if (_manualOverride &&
        _overrideUntil != null &&
        !now.isBefore(_overrideUntil!)) {
      _manualOverride = false;
      _overrideUntil = null;
    }

    if (_simulateSoilFault || _simulateLowWater) {
      if (_pumpOn) {
        _stopPump(now);
        _safetyLockout = true;
        _lockoutReason =
            _simulateLowWater ? 'low_water_reservoir' : 'invalid_soil_sensor';
      }
    } else if (_pumpOn &&
        _pumpStartedAt != null &&
        now.difference(_pumpStartedAt!).inSeconds >=
            _thresholds.maxRuntimeSec) {
      _stopPump(now);
      _safetyLockout = true;
      _lockoutReason = 'max_runtime_exceeded';
    }

    // Simulate soil drying or wetting physics
    if (_pumpOn) {
      _soil = (_soil + 3.2).clamp(0, 100);
    } else {
      _soil = (_soil - 0.9).clamp(12, 100);
    }

    // Gentle environmental oscillation
    _temp = 26.0 + 1.8 * math.sin(_tick * 0.25);
    _humidity = (56.0 + 4.5 * math.cos(_tick * 0.2)).clamp(20, 95);

    // Evaluate simulated auto-irrigation
    final currentReading = _buildReading(now);
    final decision = IrrigationEvaluator.evaluateAutoIrrigation(
      reading: currentReading,
      thresholds: _thresholds,
      autoEnabled: _autoMode,
    );
    if (decision.desiredPumpState == true && !_pumpOn) {
      _startPump(now);
    } else if (decision.desiredPumpState == false && _pumpOn) {
      _stopPump(now);
    }

    _emitTick();
  }

  void _startPump(DateTime now) {
    _pumpOn = true;
    _pumpStartedAt = now;
  }

  void _stopPump(DateTime now) {
    if (_pumpOn && _pumpStartedAt != null) {
      _totalRuntimeSec += now.difference(_pumpStartedAt!).inSeconds;
    }
    _pumpOn = false;
    _pumpStartedAt = null;
  }

  SensorReading _buildReading(DateTime now) {
    final soilPct = _soil.round().clamp(0, 100);
    final rawAdc = _simulateSoilFault
        ? -1
        : (3500 - ((soilPct / 100.0) * (3500 - 1200))).round();
    final runSec = (_pumpOn && _pumpStartedAt != null)
        ? now.difference(_pumpStartedAt!).inSeconds
        : 0;
    final overrideRemaining = (_manualOverride && _overrideUntil != null)
        ? math.max(0, _overrideUntil!.difference(now).inSeconds)
        : 0;

    return SensorReading(
      boardName: 'DEMO-SIMULATOR',
      soilPercent: _simulateSoilFault ? 0 : soilPct,
      soilRaw: rawAdc,
      soilValid: !_simulateSoilFault,
      temperatureC: double.parse(_temp.toStringAsFixed(1)),
      humidityPercent: double.parse(_humidity.toStringAsFixed(1)),
      dhtValid: true,
      waterLevelSensorEnabled: true,
      waterLow: _simulateLowWater,
      pumpOn: _pumpOn,
      autoMode: _autoMode,
      manualOverride: _manualOverride,
      overrideRemainingSec: overrideRemaining,
      safetyLockout: _safetyLockout,
      lockoutReason: _lockoutReason,
      currentRunSec: runSec,
      totalRuntimeSec: _totalRuntimeSec + runSec,
      ipAddress: '127.0.0.1 (Demo)',
      rssi: -42,
      timestamp: now,
      isSimulated: true,
    );
  }

  void _emitTick() {
    if (!_readingsController.isClosed) {
      _readingsController.add(_buildReading(DateTime.now()));
    }
  }

  @override
  Future<PumpCommandAck> setPump(bool on, {String? commandId}) async {
    final now = DateTime.now();
    final ackId = commandId ?? 'demo_${now.millisecondsSinceEpoch}';
    if (commandId != null && commandId == _lastCommandId) {
      return PumpCommandAck(
        ok: true,
        pumpOn: _pumpOn,
        ackId: ackId,
        deduplicated: true,
        message: 'Duplicate simulated command ignored.',
        timestamp: now,
      );
    }
    _lastCommandId = ackId;

    if (on && (_safetyLockout || _simulateSoilFault || _simulateLowWater)) {
      return PumpCommandAck(
        ok: false,
        pumpOn: false,
        ackId: ackId,
        message: _simulateLowWater
            ? 'Blocked: simulated low water reservoir.'
            : _simulateSoilFault
                ? 'Blocked: simulated invalid soil sensor.'
                : 'Blocked: safety lockout active.',
        timestamp: now,
      );
    }

    _manualOverride = true;
    _overrideUntil = now.add(const Duration(seconds: 30));
    if (on) {
      _startPump(now);
    } else {
      _stopPump(now);
    }
    _emitTick();

    return PumpCommandAck(
      ok: true,
      pumpOn: _pumpOn,
      ackId: ackId,
      message: 'Demo pump turned ${_pumpOn ? "ON" : "OFF"} (30s override).',
      timestamp: now,
    );
  }

  @override
  Future<bool> setAutoMode(bool enabled) async {
    _autoMode = enabled;
    if (!enabled && _pumpOn) {
      _stopPump(DateTime.now());
    }
    _manualOverride = false;
    _emitTick();
    return true;
  }

  @override
  Future<bool> updateThresholds(IrrigationThresholds thresholds) async {
    if (thresholds.validate() != null) return false;
    _thresholds = thresholds;
    _emitTick();
    return true;
  }

  @override
  Future<bool> clearSafetyLockout() async {
    _safetyLockout = false;
    _lockoutReason = '';
    _simulateSoilFault = false;
    _simulateLowWater = false;
    _emitTick();
    return true;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _readingsController.close();
    _connectionController.close();
  }
}

/// Direct LAN HTTP client communicating with ESP32/ESP8266 `/status`,
/// `/control`, and `/config` endpoints with bounded exponential backoff.
class EspDirectIrrigationBackend implements IrrigationBackend {
  final String baseUrl;
  final String apiToken;
  final http.Client _client;
  final Duration basePollInterval;
  final Duration maxBackoffInterval;
  final Duration requestTimeout;

  final _readingsController = StreamController<SensorReading>.broadcast();
  final _connectionController =
      StreamController<DeviceConnectionState>.broadcast();

  Timer? _pollTimer;
  bool _disposed = false;
  int _consecutiveFailures = 0;

  EspDirectIrrigationBackend({
    required this.baseUrl,
    this.apiToken = '',
    http.Client? client,
    this.basePollInterval = const Duration(seconds: 3),
    this.maxBackoffInterval = const Duration(seconds: 30),
    this.requestTimeout = const Duration(seconds: 4),
  }) : _client = client ?? http.Client();

  @override
  DataSourceMode get mode => DataSourceMode.espDirect;

  @override
  Stream<SensorReading> get readingsStream => _readingsController.stream;

  @override
  Stream<DeviceConnectionState> get connectionStream =>
      _connectionController.stream;

  Uri _endpoint(String path, [Map<String, String>? query]) {
    final normalized = baseUrl.endsWith('/')
        ? baseUrl.substring(0, baseUrl.length - 1)
        : baseUrl;
    final uri = Uri.parse('$normalized$path');
    return query == null ? uri : uri.replace(queryParameters: query);
  }

  Map<String, String> _authHeaders() {
    final headers = <String, String>{'Accept': 'application/json'};
    if (apiToken.trim().isNotEmpty) {
      headers['Authorization'] = 'Bearer ${apiToken.trim()}';
      headers['X-API-Key'] = apiToken.trim();
    }
    return headers;
  }

  @override
  Future<void> start() async {
    _disposed = false;
    _consecutiveFailures = 0;
    _connectionController.add(DeviceConnectionState.connecting);
    await _pollOnce();
    _scheduleNextPoll();
  }

  @override
  Future<void> reconnect() async {
    _pollTimer?.cancel();
    _consecutiveFailures = 0;
    _connectionController.add(DeviceConnectionState.connecting);
    await _pollOnce();
    _scheduleNextPoll();
  }

  void _scheduleNextPoll() {
    if (_disposed) return;
    _pollTimer?.cancel();
    final delay = computeBackoffDuration(_consecutiveFailures);
    _pollTimer = Timer(delay, () async {
      await _pollOnce();
      _scheduleNextPoll();
    });
  }

  Duration computeBackoffDuration(int failures) {
    if (failures <= 0) return basePollInterval;
    final multiplier = math.pow(2, math.min(failures - 1, 4)).toInt();
    final ms = basePollInterval.inMilliseconds * multiplier;
    return Duration(
      milliseconds: math.min(ms, maxBackoffInterval.inMilliseconds),
    );
  }

  Future<void> _pollOnce() async {
    if (_disposed) return;
    try {
      final response = await _client
          .get(_endpoint('/status'), headers: _authHeaders())
          .timeout(requestTimeout);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        final reading = SensorReading.fromMap(decoded);
        _consecutiveFailures = 0;
        if (!_connectionController.isClosed) {
          _connectionController.add(DeviceConnectionState.online);
        }
        if (!_readingsController.isClosed) {
          _readingsController.add(reading);
        }
      } else {
        _consecutiveFailures++;
        if (!_connectionController.isClosed) {
          _connectionController.add(DeviceConnectionState.offline);
        }
      }
    } catch (_) {
      _consecutiveFailures++;
      if (!_connectionController.isClosed) {
        _connectionController.add(DeviceConnectionState.offline);
      }
    }
  }

  @override
  Future<PumpCommandAck> setPump(bool on, {String? commandId}) async {
    final cmdId = commandId ?? 'cmd_${DateTime.now().millisecondsSinceEpoch}';
    try {
      final response = await _client
          .post(
            _endpoint('/control', {
              'pump': on ? '1' : '0',
              'cmd_id': cmdId,
            }),
            headers: _authHeaders(),
          )
          .timeout(requestTimeout);
      final body = response.body.isNotEmpty
          ? jsonDecode(response.body) as Map<String, dynamic>
          : <String, dynamic>{};

      if (response.statusCode == 200 && body['ok'] == true) {
        await _pollOnce();
        return PumpCommandAck(
          ok: true,
          pumpOn: body['pump'] == true,
          ackId: body['ack_id']?.toString() ?? cmdId,
          deduplicated: body['deduplicated'] == true,
          message: 'Device acknowledged pump ${on ? "ON" : "OFF"}.',
          timestamp: DateTime.now(),
        );
      }

      return PumpCommandAck(
        ok: false,
        pumpOn: !on,
        ackId: cmdId,
        message: body['error']?.toString() ??
            'HTTP ${response.statusCode} rejected command.',
        timestamp: DateTime.now(),
      );
    } catch (e) {
      return PumpCommandAck(
        ok: false,
        pumpOn: !on,
        ackId: cmdId,
        message: 'Failed to reach ESP device: $e',
        timestamp: DateTime.now(),
      );
    }
  }

  @override
  Future<bool> setAutoMode(bool enabled) async {
    try {
      final response = await _client
          .post(
            _endpoint('/control', {'auto': enabled ? '1' : '0'}),
            headers: _authHeaders(),
          )
          .timeout(requestTimeout);
      if (response.statusCode == 200) {
        await _pollOnce();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> updateThresholds(IrrigationThresholds thresholds) async {
    if (thresholds.validate() != null) return false;
    try {
      final response = await _client
          .post(
            _endpoint('/config', {
              'on_threshold': thresholds.onThreshold.toString(),
              'off_threshold': thresholds.offThreshold.toString(),
              'max_runtime_sec': thresholds.maxRuntimeSec.toString(),
            }),
            headers: _authHeaders(),
          )
          .timeout(requestTimeout);
      if (response.statusCode == 200) {
        await _pollOnce();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> clearSafetyLockout() async {
    try {
      final response = await _client
          .post(
            _endpoint('/control', {'clear_lockout': '1'}),
            headers: _authHeaders(),
          )
          .timeout(requestTimeout);
      if (response.statusCode == 200) {
        await _pollOnce();
        return true;
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    _client.close();
    _readingsController.close();
    _connectionController.close();
  }
}

/// Authenticated Firebase Realtime Database backend.
/// Requires `Firebase.initializeApp(...)` to have succeeded and signs in via
/// Firebase Auth (anonymous or existing session) before accessing RTDB.
class FirebaseIrrigationBackend implements IrrigationBackend {
  final String databaseUrl;
  final String rootPath;

  final _readingsController = StreamController<SensorReading>.broadcast();
  final _connectionController =
      StreamController<DeviceConnectionState>.broadcast();

  StreamSubscription<DatabaseEvent>? _sub;
  DatabaseReference? _ref;
  String? _uid;

  FirebaseIrrigationBackend({
    required this.databaseUrl,
    required this.rootPath,
  });

  @override
  DataSourceMode get mode => DataSourceMode.firebase;

  @override
  Stream<SensorReading> get readingsStream => _readingsController.stream;

  @override
  Stream<DeviceConnectionState> get connectionStream =>
      _connectionController.stream;

  @override
  Future<void> start() async {
    _connectionController.add(DeviceConnectionState.connecting);
    try {
      if (Firebase.apps.isEmpty) {
        _connectionController.add(DeviceConnectionState.error);
        return;
      }

      final auth = FirebaseAuth.instance;
      if (auth.currentUser == null) {
        await auth.signInAnonymously();
      }
      _uid = auth.currentUser?.uid;

      final db = databaseUrl.isNotEmpty
          ? FirebaseDatabase.instanceFor(
              app: Firebase.app(),
              databaseURL: databaseUrl,
            )
          : FirebaseDatabase.instance;

      _ref = db.ref(rootPath);
      await _sub?.cancel();
      _sub = _ref!.onValue.listen(
        (event) {
          final raw = event.snapshot.value;
          if (raw is Map) {
            final map = Map<String, dynamic>.from(raw);
            final reading = SensorReading.fromMap(map);
            _connectionController.add(DeviceConnectionState.online);
            _readingsController.add(reading);
          } else {
            _connectionController.add(DeviceConnectionState.offline);
          }
        },
        onError: (_) {
          _connectionController.add(DeviceConnectionState.error);
        },
      );
    } catch (_) {
      _connectionController.add(DeviceConnectionState.error);
    }
  }

  @override
  Future<void> reconnect() async {
    await _sub?.cancel();
    await start();
  }

  @override
  Future<PumpCommandAck> setPump(bool on, {String? commandId}) async {
    final cmdId = commandId ?? 'fb_${DateTime.now().millisecondsSinceEpoch}';
    if (_ref == null) {
      return PumpCommandAck(
        ok: false,
        pumpOn: !on,
        ackId: cmdId,
        message: 'Firebase not connected.',
        timestamp: DateTime.now(),
      );
    }

    try {
      await _ref!.update({
        'pump': on ? 'ON' : 'OFF',
        if (_uid != null) 'requested_by': _uid,
        'cmd_id': cmdId,
      });
      return PumpCommandAck(
        ok: true,
        pumpOn: on,
        ackId: cmdId,
        message: 'Firebase command queued.',
        timestamp: DateTime.now(),
      );
    } catch (e) {
      return PumpCommandAck(
        ok: false,
        pumpOn: !on,
        ackId: cmdId,
        message: 'Firebase write failed: $e',
        timestamp: DateTime.now(),
      );
    }
  }

  @override
  Future<bool> setAutoMode(bool enabled) async {
    if (_ref == null) return false;
    try {
      await _ref!.update({
        'auto_mode': enabled,
        if (!enabled) 'pump': 'OFF',
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> updateThresholds(IrrigationThresholds thresholds) async {
    if (_ref == null || thresholds.validate() != null) return false;
    try {
      await _ref!.update(thresholds.toJson());
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> clearSafetyLockout() async {
    if (_ref == null) return false;
    try {
      await _ref!.update({'safety_lockout': false, 'lockout_reason': ''});
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _readingsController.close();
    _connectionController.close();
  }
}
