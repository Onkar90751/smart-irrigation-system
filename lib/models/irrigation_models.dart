/// Domain models, validation, hysteresis logic, and alert evaluation for the
/// Smart Irrigation Monitoring & Control System.
library;

enum DataSourceMode {
  demo,
  espDirect,
  firebase,
}

enum DeviceConnectionState {
  connecting,
  online,
  offline,
  error,
}

enum AlertSeverity {
  info,
  warning,
  critical,
}

class IrrigationAlert {
  final String code;
  final String title;
  final String message;
  final AlertSeverity severity;
  final DateTime timestamp;

  const IrrigationAlert({
    required this.code,
    required this.title,
    required this.message,
    required this.severity,
    required this.timestamp,
  });
}

class IrrigationThresholds {
  final int onThreshold;
  final int offThreshold;
  final int maxRuntimeSec;

  static const int minHysteresisGap = 5;
  static const int minThreshold = 5;
  static const int maxThreshold = 95;
  static const int minRuntimeBoundSec = 10;
  static const int maxRuntimeBoundSec = 3600;

  const IrrigationThresholds({
    this.onThreshold = 30,
    this.offThreshold = 50,
    this.maxRuntimeSec = 300,
  });

  /// Returns a validation error message if invalid, or `null` when valid.
  String? validate() {
    if (onThreshold < minThreshold || onThreshold > 85) {
      return 'Pump ON threshold must be between $minThreshold% and 85%.';
    }
    if (offThreshold < 10 || offThreshold > maxThreshold) {
      return 'Pump OFF threshold must be between 10% and $maxThreshold%.';
    }
    if ((offThreshold - onThreshold) < minHysteresisGap) {
      return 'OFF threshold must exceed ON threshold by at least $minHysteresisGap% (hysteresis).';
    }
    if (maxRuntimeSec < minRuntimeBoundSec ||
        maxRuntimeSec > maxRuntimeBoundSec) {
      return 'Max pump runtime must be between ${minRuntimeBoundSec}s and ${maxRuntimeBoundSec}s.';
    }
    return null;
  }

  IrrigationThresholds copyWith({
    int? onThreshold,
    int? offThreshold,
    int? maxRuntimeSec,
  }) {
    return IrrigationThresholds(
      onThreshold: onThreshold ?? this.onThreshold,
      offThreshold: offThreshold ?? this.offThreshold,
      maxRuntimeSec: maxRuntimeSec ?? this.maxRuntimeSec,
    );
  }

  Map<String, dynamic> toJson() => {
        'on_threshold': onThreshold,
        'off_threshold': offThreshold,
        'max_runtime_sec': maxRuntimeSec,
      };

  factory IrrigationThresholds.fromJson(Map<String, dynamic> json) {
    final onVal = _asInt(json['on_threshold']) ?? 30;
    final offVal = _asInt(json['off_threshold']) ?? 50;
    final maxRun = _asInt(json['max_runtime_sec']) ?? 300;
    final candidate = IrrigationThresholds(
      onThreshold: onVal,
      offThreshold: offVal,
      maxRuntimeSec: maxRun,
    );
    return candidate.validate() == null
        ? candidate
        : const IrrigationThresholds();
  }
}

class IrrigationSchedule {
  final String id;
  final String label;
  final int hour;
  final int minute;
  final int durationSec;
  final bool enabled;
  final List<int> daysOfWeek; // 1 = Monday .. 7 = Sunday

  const IrrigationSchedule({
    required this.id,
    required this.label,
    required this.hour,
    required this.minute,
    required this.durationSec,
    this.enabled = true,
    this.daysOfWeek = const [1, 2, 3, 4, 5, 6, 7],
  });

  bool matchesMinute(DateTime time) {
    if (!enabled) return false;
    return daysOfWeek.contains(time.weekday) &&
        time.hour == hour &&
        time.minute == minute;
  }

  String formattedTime() {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  IrrigationSchedule copyWith({
    String? id,
    String? label,
    int? hour,
    int? minute,
    int? durationSec,
    bool? enabled,
    List<int>? daysOfWeek,
  }) {
    return IrrigationSchedule(
      id: id ?? this.id,
      label: label ?? this.label,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      durationSec: durationSec ?? this.durationSec,
      enabled: enabled ?? this.enabled,
      daysOfWeek: daysOfWeek ?? this.daysOfWeek,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'hour': hour,
        'minute': minute,
        'duration_sec': durationSec,
        'enabled': enabled,
        'days_of_week': daysOfWeek,
      };

  factory IrrigationSchedule.fromJson(Map<String, dynamic> json) {
    final daysRaw = json['days_of_week'];
    final days = daysRaw is List
        ? daysRaw
            .map((e) => _asInt(e) ?? 1)
            .where((d) => d >= 1 && d <= 7)
            .toList()
        : const [1, 2, 3, 4, 5, 6, 7];

    return IrrigationSchedule(
      id: json['id']?.toString() ?? 'schedule_1',
      label: json['label']?.toString() ?? 'Morning Watering',
      hour: (_asInt(json['hour']) ?? 6).clamp(0, 23),
      minute: (_asInt(json['minute']) ?? 0).clamp(0, 59),
      durationSec: (_asInt(json['duration_sec']) ?? 30).clamp(10, 600),
      enabled: json['enabled'] == true,
      daysOfWeek: days.isEmpty ? const [1, 2, 3, 4, 5, 6, 7] : days,
    );
  }
}

class PumpCommandAck {
  final bool ok;
  final bool pumpOn;
  final String ackId;
  final bool deduplicated;
  final String message;
  final DateTime timestamp;

  const PumpCommandAck({
    required this.ok,
    required this.pumpOn,
    required this.ackId,
    this.deduplicated = false,
    this.message = '',
    required this.timestamp,
  });
}

class SensorReading {
  final String boardName;
  final int soilPercent;
  final int soilRaw;
  final bool soilValid;
  final double? temperatureC;
  final double? humidityPercent;
  final bool dhtValid;
  final bool waterLevelSensorEnabled;
  final bool waterLow;
  final bool pumpOn;
  final bool autoMode;
  final bool manualOverride;
  final int overrideRemainingSec;
  final bool safetyLockout;
  final String lockoutReason;
  final int currentRunSec;
  final int totalRuntimeSec;
  final String? ipAddress;
  final int rssi;
  final DateTime timestamp;
  final bool isCached;
  final bool isSimulated;

  const SensorReading({
    required this.boardName,
    required this.soilPercent,
    required this.soilRaw,
    required this.soilValid,
    this.temperatureC,
    this.humidityPercent,
    required this.dhtValid,
    this.waterLevelSensorEnabled = false,
    this.waterLow = false,
    required this.pumpOn,
    this.autoMode = true,
    this.manualOverride = false,
    this.overrideRemainingSec = 0,
    this.safetyLockout = false,
    this.lockoutReason = '',
    this.currentRunSec = 0,
    this.totalRuntimeSec = 0,
    this.ipAddress,
    this.rssi = 0,
    required this.timestamp,
    this.isCached = false,
    this.isSimulated = false,
  });

  bool get hasValidReadings => soilValid || dhtValid;

  SensorReading copyWith({
    String? boardName,
    int? soilPercent,
    int? soilRaw,
    bool? soilValid,
    double? temperatureC,
    double? humidityPercent,
    bool? dhtValid,
    bool? waterLevelSensorEnabled,
    bool? waterLow,
    bool? pumpOn,
    bool? autoMode,
    bool? manualOverride,
    int? overrideRemainingSec,
    bool? safetyLockout,
    String? lockoutReason,
    int? currentRunSec,
    int? totalRuntimeSec,
    String? ipAddress,
    int? rssi,
    DateTime? timestamp,
    bool? isCached,
    bool? isSimulated,
  }) {
    return SensorReading(
      boardName: boardName ?? this.boardName,
      soilPercent: soilPercent ?? this.soilPercent,
      soilRaw: soilRaw ?? this.soilRaw,
      soilValid: soilValid ?? this.soilValid,
      temperatureC: temperatureC ?? this.temperatureC,
      humidityPercent: humidityPercent ?? this.humidityPercent,
      dhtValid: dhtValid ?? this.dhtValid,
      waterLevelSensorEnabled:
          waterLevelSensorEnabled ?? this.waterLevelSensorEnabled,
      waterLow: waterLow ?? this.waterLow,
      pumpOn: pumpOn ?? this.pumpOn,
      autoMode: autoMode ?? this.autoMode,
      manualOverride: manualOverride ?? this.manualOverride,
      overrideRemainingSec: overrideRemainingSec ?? this.overrideRemainingSec,
      safetyLockout: safetyLockout ?? this.safetyLockout,
      lockoutReason: lockoutReason ?? this.lockoutReason,
      currentRunSec: currentRunSec ?? this.currentRunSec,
      totalRuntimeSec: totalRuntimeSec ?? this.totalRuntimeSec,
      ipAddress: ipAddress ?? this.ipAddress,
      rssi: rssi ?? this.rssi,
      timestamp: timestamp ?? this.timestamp,
      isCached: isCached ?? this.isCached,
      isSimulated: isSimulated ?? this.isSimulated,
    );
  }

  /// Parses JSON returned by the ESP32/ESP8266 `/status` endpoint or cache.
  factory SensorReading.fromMap(
    Map<String, dynamic> map, {
    bool isCached = false,
    bool isSimulated = false,
    DateTime? fallbackTime,
  }) {
    final rawSoil = _asInt(map['soil_raw']);
    final rawPercent = _asInt(map['soil_percent']);
    final parsedSoilPercent = rawPercent != null ? rawPercent.clamp(0, 100) : 0;

    // Validate soil reading bounds (0..4095 supports both 10-bit and 12-bit ADC)
    final bool inferredSoilValid = rawSoil != null
        ? (rawSoil >= 0 && rawSoil <= 4095)
        : (rawPercent != null && rawPercent >= 0 && rawPercent <= 100);
    final bool soilValid = map.containsKey('soil_valid')
        ? (map['soil_valid'] == true && inferredSoilValid)
        : inferredSoilValid;

    final double? temp = _asDouble(map['temp']);
    final double? hum = _asDouble(map['hum']);
    final bool tempInRange = temp != null && temp >= -40 && temp <= 85;
    final bool humInRange = hum != null && hum >= 0 && hum <= 100;
    final bool dhtValid = map.containsKey('dht_valid')
        ? (map['dht_valid'] == true && tempInRange && humInRange)
        : (tempInRange && humInRange);

    final dynamic pumpRaw = map['pump'];
    final bool pumpOn = pumpRaw is bool
        ? pumpRaw
        : (pumpRaw?.toString().toUpperCase() == 'ON' ||
            pumpRaw?.toString() == '1' ||
            pumpRaw?.toString().toLowerCase() == 'true' ||
            map['pump_status']?.toString().toUpperCase() == 'ON');

    DateTime parsedTime = fallbackTime ?? DateTime.now();
    final tsRaw = map['timestamp'];
    if (tsRaw is String) {
      parsedTime = DateTime.tryParse(tsRaw) ?? parsedTime;
    } else if (tsRaw is int) {
      parsedTime = DateTime.fromMillisecondsSinceEpoch(tsRaw);
    }

    return SensorReading(
      boardName: map['board']?.toString() ?? 'ESP32',
      soilPercent: soilValid ? parsedSoilPercent : 0,
      soilRaw: rawSoil ?? 0,
      soilValid: soilValid,
      temperatureC: dhtValid ? temp : null,
      humidityPercent: dhtValid ? hum : null,
      dhtValid: dhtValid,
      waterLevelSensorEnabled: map['water_level_sensor_enabled'] == true,
      waterLow: map['water_low'] == true,
      pumpOn: pumpOn,
      autoMode: map.containsKey('auto_mode') ? map['auto_mode'] == true : true,
      manualOverride: map['override'] == true,
      overrideRemainingSec: _asInt(map['override_remaining_sec']) ?? 0,
      safetyLockout: map['safety_lockout'] == true,
      lockoutReason: map['lockout_reason']?.toString() ?? '',
      currentRunSec: _asInt(map['current_run_sec']) ?? 0,
      totalRuntimeSec: _asInt(map['total_runtime_sec']) ?? 0,
      ipAddress: map['ip']?.toString(),
      rssi: _asInt(map['rssi']) ?? 0,
      timestamp: parsedTime,
      isCached: isCached,
      isSimulated: isSimulated || map['is_simulated'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'board': boardName,
        'soil_percent': soilPercent,
        'soil_raw': soilRaw,
        'soil_valid': soilValid,
        'temp': temperatureC,
        'hum': humidityPercent,
        'dht_valid': dhtValid,
        'water_level_sensor_enabled': waterLevelSensorEnabled,
        'water_low': waterLow,
        'pump': pumpOn,
        'auto_mode': autoMode,
        'override': manualOverride,
        'override_remaining_sec': overrideRemainingSec,
        'safety_lockout': safetyLockout,
        'lockout_reason': lockoutReason,
        'current_run_sec': currentRunSec,
        'total_runtime_sec': totalRuntimeSec,
        'ip': ipAddress,
        'rssi': rssi,
        'timestamp': timestamp.toIso8601String(),
        'is_simulated': isSimulated,
      };
}

/// Pure, testable evaluation of automatic irrigation control decisions and
/// active system alerts.
class IrrigationDecision {
  final bool? desiredPumpState; // null = keep current state
  final String reason;

  const IrrigationDecision({
    required this.desiredPumpState,
    required this.reason,
  });
}

class IrrigationEvaluator {
  /// Evaluates whether auto-irrigation should change the pump state.
  static IrrigationDecision evaluateAutoIrrigation({
    required SensorReading reading,
    required IrrigationThresholds thresholds,
    required bool autoEnabled,
  }) {
    if (!autoEnabled) {
      return const IrrigationDecision(
        desiredPumpState: null,
        reason: 'auto_mode_disabled',
      );
    }
    if (reading.manualOverride) {
      return const IrrigationDecision(
        desiredPumpState: null,
        reason: 'manual_override_active',
      );
    }
    if (reading.safetyLockout) {
      return IrrigationDecision(
        desiredPumpState: reading.pumpOn ? false : null,
        reason: 'safety_lockout',
      );
    }
    if (!reading.soilValid) {
      return IrrigationDecision(
        desiredPumpState: reading.pumpOn ? false : null,
        reason: 'invalid_soil_sensor',
      );
    }
    if (reading.waterLevelSensorEnabled && reading.waterLow) {
      return IrrigationDecision(
        desiredPumpState: reading.pumpOn ? false : null,
        reason: 'low_water_reservoir',
      );
    }

    if (reading.soilPercent <= thresholds.onThreshold && !reading.pumpOn) {
      return const IrrigationDecision(
        desiredPumpState: true,
        reason: 'soil_below_on_threshold',
      );
    }
    if (reading.soilPercent >= thresholds.offThreshold && reading.pumpOn) {
      return const IrrigationDecision(
        desiredPumpState: false,
        reason: 'soil_reached_off_threshold',
      );
    }

    return const IrrigationDecision(
      desiredPumpState: null,
      reason: 'within_hysteresis_band',
    );
  }

  /// Generates active warnings/alerts from current telemetry & connection state.
  static List<IrrigationAlert> evaluateAlerts({
    required SensorReading? reading,
    required IrrigationThresholds thresholds,
    required DeviceConnectionState connectionState,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    final alerts = <IrrigationAlert>[];

    if (connectionState == DeviceConnectionState.offline) {
      alerts.add(
        IrrigationAlert(
          code: 'device_offline',
          title: 'Device Disconnected',
          message:
              'Controller is unreachable. Displaying last cached reading if available.',
          severity: AlertSeverity.warning,
          timestamp: ts,
        ),
      );
    } else if (connectionState == DeviceConnectionState.error) {
      alerts.add(
        IrrigationAlert(
          code: 'connection_error',
          title: 'Connection Error',
          message: 'Unable to communicate with the irrigation backend.',
          severity: AlertSeverity.critical,
          timestamp: ts,
        ),
      );
    }

    if (reading == null) {
      return alerts;
    }

    if (reading.safetyLockout) {
      alerts.add(
        IrrigationAlert(
          code: 'safety_lockout',
          title: 'Safety Lockout Active',
          message:
              'Pump locked OFF (${reading.lockoutReason.isEmpty ? "safety trigger" : reading.lockoutReason}). Verify hardware and clear lockout.',
          severity: AlertSeverity.critical,
          timestamp: ts,
        ),
      );
    }

    if (reading.waterLevelSensorEnabled && reading.waterLow) {
      alerts.add(
        IrrigationAlert(
          code: 'low_water',
          title: 'Low Water Reservoir',
          message:
              'Reservoir float switch triggered. Pump is blocked to prevent dry-running.',
          severity: AlertSeverity.critical,
          timestamp: ts,
        ),
      );
    }

    if (!reading.soilValid) {
      alerts.add(
        IrrigationAlert(
          code: 'invalid_soil_sensor',
          title: 'Invalid Soil Sensor Reading',
          message:
              'Soil sensor reading out of valid range (raw: ${reading.soilRaw}). Check wiring.',
          severity: AlertSeverity.critical,
          timestamp: ts,
        ),
      );
    } else if (reading.soilPercent <= thresholds.onThreshold) {
      alerts.add(
        IrrigationAlert(
          code: 'dry_soil',
          title: 'Dry Soil Alert',
          message:
              'Soil moisture is ${reading.soilPercent}% (≤ ${thresholds.onThreshold}% threshold).',
          severity: AlertSeverity.warning,
          timestamp: ts,
        ),
      );
    }

    if (!reading.dhtValid) {
      alerts.add(
        IrrigationAlert(
          code: 'invalid_dht_sensor',
          title: 'DHT Sensor Unavailable',
          message:
              'Temperature/humidity sensor returned invalid or missing readings.',
          severity: AlertSeverity.info,
          timestamp: ts,
        ),
      );
    }

    return alerts;
  }
}

int? _asInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.round();
  if (value is String) return int.tryParse(value.trim());
  return null;
}

double? _asDouble(dynamic value) {
  if (value is double) return value.isFinite ? value : null;
  if (value is num) return value.toDouble();
  if (value is String) {
    final parsed = double.tryParse(value.trim());
    return (parsed != null && parsed.isFinite) ? parsed : null;
  }
  return null;
}
