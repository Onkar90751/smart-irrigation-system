import 'package:flutter_test/flutter_test.dart';
import 'package:idp/models/irrigation_models.dart';

void main() {
  group('SensorReading parsing and validation', () {
    test('parses valid ESP32 status JSON payload', () {
      final reading = SensorReading.fromMap({
        'board': 'ESP32',
        'soil_raw': 2100,
        'soil_percent': 62,
        'soil_valid': true,
        'temp': 24.5,
        'hum': 55.2,
        'dht_valid': true,
        'water_level_sensor_enabled': true,
        'water_low': false,
        'pump': true,
        'auto_mode': true,
        'override': false,
        'safety_lockout': false,
        'ip': '192.168.1.42',
      });

      expect(reading.boardName, 'ESP32');
      expect(reading.soilRaw, 2100);
      expect(reading.soilPercent, 62);
      expect(reading.soilValid, isTrue);
      expect(reading.temperatureC, 24.5);
      expect(reading.humidityPercent, 55.2);
      expect(reading.dhtValid, isTrue);
      expect(reading.pumpOn, isTrue);
      expect(reading.waterLow, isFalse);
    });

    test('flags invalid out-of-range soil and DHT readings', () {
      final reading = SensorReading.fromMap({
        'soil_raw': 9999,
        'soil_percent': 120,
        'temp': 180.0,
        'hum': -15.0,
        'pump': 'OFF',
      });

      expect(reading.soilValid, isFalse);
      expect(reading.soilPercent, 0);
      expect(reading.dhtValid, isFalse);
      expect(reading.temperatureC, isNull);
      expect(reading.humidityPercent, isNull);
      expect(reading.pumpOn, isFalse);
    });

    test('parses string and numeric pump status variants', () {
      expect(SensorReading.fromMap({'pump': 'ON', 'soil_raw': 1500}).pumpOn,
          isTrue);
      expect(SensorReading.fromMap({'pump': '1', 'soil_raw': 1500}).pumpOn,
          isTrue);
      expect(SensorReading.fromMap({'pump': 'OFF', 'soil_raw': 1500}).pumpOn,
          isFalse);
      expect(SensorReading.fromMap({'pump': false, 'soil_raw': 1500}).pumpOn,
          isFalse);
    });
  });

  group('IrrigationThresholds validation', () {
    test('accepts valid hysteresis thresholds', () {
      const valid = IrrigationThresholds(
        onThreshold: 25,
        offThreshold: 55,
        maxRuntimeSec: 180,
      );
      expect(valid.validate(), isNull);
    });

    test('rejects insufficient hysteresis gap (<5%)', () {
      const invalid = IrrigationThresholds(
        onThreshold: 40,
        offThreshold: 42,
        maxRuntimeSec: 180,
      );
      expect(invalid.validate(), isNotNull);
    });

    test('rejects out-of-range max runtime', () {
      const tooShort = IrrigationThresholds(
        onThreshold: 25,
        offThreshold: 55,
        maxRuntimeSec: 5,
      );
      expect(tooShort.validate(), isNotNull);
    });
  });

  group('IrrigationEvaluator auto-control and alerts', () {
    const thresholds = IrrigationThresholds(
      onThreshold: 30,
      offThreshold: 50,
      maxRuntimeSec: 300,
    );

    SensorReading baseReading({
      int soilPercent = 40,
      int soilRaw = 2000,
      bool soilValid = true,
      bool dhtValid = true,
      bool pumpOn = false,
      bool manualOverride = false,
      bool safetyLockout = false,
      bool waterLevelEnabled = false,
      bool waterLow = false,
    }) {
      return SensorReading(
        boardName: 'ESP32',
        soilPercent: soilPercent,
        soilRaw: soilRaw,
        soilValid: soilValid,
        temperatureC: dhtValid ? 25.0 : null,
        humidityPercent: dhtValid ? 60.0 : null,
        dhtValid: dhtValid,
        waterLevelSensorEnabled: waterLevelEnabled,
        waterLow: waterLow,
        pumpOn: pumpOn,
        manualOverride: manualOverride,
        safetyLockout: safetyLockout,
        timestamp: DateTime(2026, 1, 1, 10, 0),
      );
    }

    test('turns pump ON when soil <= ON threshold and auto enabled', () {
      final decision = IrrigationEvaluator.evaluateAutoIrrigation(
        reading: baseReading(soilPercent: 25, pumpOn: false),
        thresholds: thresholds,
        autoEnabled: true,
      );
      expect(decision.desiredPumpState, isTrue);
      expect(decision.reason, 'soil_below_on_threshold');
    });

    test('keeps pump unchanged inside hysteresis deadband', () {
      final decision = IrrigationEvaluator.evaluateAutoIrrigation(
        reading: baseReading(soilPercent: 40, pumpOn: true),
        thresholds: thresholds,
        autoEnabled: true,
      );
      expect(decision.desiredPumpState, isNull);
      expect(decision.reason, 'within_hysteresis_band');
    });

    test('turns pump OFF when soil >= OFF threshold', () {
      final decision = IrrigationEvaluator.evaluateAutoIrrigation(
        reading: baseReading(soilPercent: 52, pumpOn: true),
        thresholds: thresholds,
        autoEnabled: true,
      );
      expect(decision.desiredPumpState, isFalse);
      expect(decision.reason, 'soil_reached_off_threshold');
    });

    test('respects manual override', () {
      final decision = IrrigationEvaluator.evaluateAutoIrrigation(
        reading: baseReading(
          soilPercent: 15,
          pumpOn: false,
          manualOverride: true,
        ),
        thresholds: thresholds,
        autoEnabled: true,
      );
      expect(decision.desiredPumpState, isNull);
      expect(decision.reason, 'manual_override_active');
    });

    test('forces pump OFF on invalid soil sensor or low water', () {
      final faultDecision = IrrigationEvaluator.evaluateAutoIrrigation(
        reading: baseReading(soilValid: false, pumpOn: true),
        thresholds: thresholds,
        autoEnabled: true,
      );
      expect(faultDecision.desiredPumpState, isFalse);
      expect(faultDecision.reason, 'invalid_soil_sensor');

      final waterDecision = IrrigationEvaluator.evaluateAutoIrrigation(
        reading: baseReading(
          waterLevelEnabled: true,
          waterLow: true,
          pumpOn: true,
        ),
        thresholds: thresholds,
        autoEnabled: true,
      );
      expect(waterDecision.desiredPumpState, isFalse);
      expect(waterDecision.reason, 'low_water_reservoir');
    });

    test('generates alerts for offline, dry soil, low water, and faults', () {
      final alerts = IrrigationEvaluator.evaluateAlerts(
        reading: baseReading(
          soilPercent: 20,
          soilValid: false,
          dhtValid: false,
          waterLevelEnabled: true,
          waterLow: true,
          safetyLockout: true,
        ),
        thresholds: thresholds,
        connectionState: DeviceConnectionState.offline,
      );
      final codes = alerts.map((a) => a.code).toSet();
      expect(codes, contains('device_offline'));
      expect(codes, contains('safety_lockout'));
      expect(codes, contains('low_water'));
      expect(codes, contains('invalid_soil_sensor'));
      expect(codes, contains('invalid_dht_sensor'));
    });
  });

  group('IrrigationSchedule matching', () {
    test('matches enabled schedule at exact day and minute', () {
      const schedule = IrrigationSchedule(
        id: 's1',
        label: 'Morning',
        hour: 6,
        minute: 30,
        durationSec: 45,
        daysOfWeek: [1, 3, 5], // Mon, Wed, Fri
      );

      // 2026-11-30 is Monday (weekday == 1)
      expect(schedule.matchesMinute(DateTime(2026, 11, 30, 6, 30)), isTrue);
      expect(schedule.matchesMinute(DateTime(2026, 11, 30, 6, 31)), isFalse);
      // Tuesday (weekday == 2)
      expect(schedule.matchesMinute(DateTime(2026, 12, 1, 6, 30)), isFalse);
    });
  });
}
