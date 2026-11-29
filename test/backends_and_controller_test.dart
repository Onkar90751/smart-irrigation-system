import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:idp/controllers/dashboard_controller.dart';
import 'package:idp/models/irrigation_models.dart';
import 'package:idp/services/irrigation_backend.dart';
import 'package:idp/services/storage_service.dart';

void main() {
  group('EspDirectIrrigationBackend authentication, backoff & reconnection',
      () {
    test('sends Authorization Bearer and X-API-Key headers on /control',
        () async {
      String? seenAuth;
      String? seenApiKey;
      String? seenCmdId;

      final client = MockClient((request) async {
        if (request.url.path == '/status') {
          return http.Response(
            jsonEncode({
              'board': 'ESP32',
              'soil_raw': 2000,
              'soil_percent': 45,
              'soil_valid': true,
              'temp': 25.0,
              'hum': 50.0,
              'dht_valid': true,
              'pump': true,
            }),
            200,
          );
        }
        if (request.url.path == '/control') {
          seenAuth = request.headers['Authorization'];
          seenApiKey = request.headers['X-API-Key'];
          seenCmdId = request.url.queryParameters['cmd_id'];
          if (seenAuth != 'Bearer super-secret-token') {
            return http.Response(
              jsonEncode({'ok': false, 'error': 'unauthorized'}),
              401,
            );
          }
          return http.Response(
            jsonEncode({'ok': true, 'pump': true, 'ack_id': seenCmdId}),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final backend = EspDirectIrrigationBackend(
        baseUrl: 'http://192.168.1.50',
        apiToken: 'super-secret-token',
        client: client,
      );

      final ack = await backend.setPump(true, commandId: 'cmd_42');
      expect(ack.ok, isTrue);
      expect(ack.ackId, 'cmd_42');
      expect(seenAuth, 'Bearer super-secret-token');
      expect(seenApiKey, 'super-secret-token');
      backend.dispose();
    });

    test('rejects unauthorized pump commands with 401', () async {
      final client = MockClient((request) async {
        return http.Response(
          jsonEncode({'ok': false, 'error': 'unauthorized'}),
          401,
        );
      });

      final backend = EspDirectIrrigationBackend(
        baseUrl: 'http://192.168.1.50',
        apiToken: 'wrong-token',
        client: client,
      );

      final ack = await backend.setPump(true, commandId: 'cmd_unauth');
      expect(ack.ok, isFalse);
      expect(ack.message, 'unauthorized');
      backend.dispose();
    });

    test('computes bounded exponential backoff on repeated failures', () {
      final backend = EspDirectIrrigationBackend(
        baseUrl: 'http://192.168.1.50',
        basePollInterval: const Duration(seconds: 3),
        maxBackoffInterval: const Duration(seconds: 30),
        client: MockClient((_) async => http.Response('err', 500)),
      );

      expect(backend.computeBackoffDuration(0), const Duration(seconds: 3));
      expect(backend.computeBackoffDuration(1), const Duration(seconds: 3));
      expect(backend.computeBackoffDuration(2), const Duration(seconds: 6));
      expect(backend.computeBackoffDuration(3), const Duration(seconds: 12));
      expect(backend.computeBackoffDuration(4), const Duration(seconds: 24));
      expect(backend.computeBackoffDuration(5), const Duration(seconds: 30));
      expect(backend.computeBackoffDuration(9), const Duration(seconds: 30));
      backend.dispose();
    });

    test('transitions from offline back to online on reconnect', () async {
      var fail = true;
      final client = MockClient((request) async {
        if (fail) {
          throw Exception('Network unreachable');
        }
        return http.Response(
          jsonEncode({
            'board': 'ESP32',
            'soil_raw': 1800,
            'soil_percent': 60,
            'soil_valid': true,
            'temp': 24.0,
            'hum': 52.0,
            'dht_valid': true,
            'pump': false,
          }),
          200,
        );
      });

      final backend = EspDirectIrrigationBackend(
        baseUrl: 'http://192.168.1.50',
        client: client,
        basePollInterval: const Duration(minutes: 10),
      );
      final states = <DeviceConnectionState>[];
      final sub = backend.connectionStream.listen(states.add);

      await backend.start();
      fail = false;
      await backend.reconnect();
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(states, contains(DeviceConnectionState.offline));
      expect(states.last, DeviceConnectionState.online);
      await sub.cancel();
      backend.dispose();
    });
  });

  group('DemoIrrigationBackend isolation & safety behavior', () {
    test('marks all readings simulated and blocks pump on simulated faults',
        () async {
      final demo = DemoIrrigationBackend(
        tickInterval: const Duration(seconds: 30),
      );
      final readings = <SensorReading>[];
      final sub = demo.readingsStream.listen(readings.add);

      await demo.start();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(readings.last.isSimulated, isTrue);

      final okAck = await demo.setPump(true, commandId: 'd1');
      expect(okAck.ok, isTrue);
      expect(okAck.pumpOn, isTrue);

      final dupAck = await demo.setPump(true, commandId: 'd1');
      expect(dupAck.deduplicated, isTrue);

      demo.setSimulatedConditions(lowWater: true);
      final blockedAck = await demo.setPump(true, commandId: 'd2');
      expect(blockedAck.ok, isFalse);

      await demo.clearSafetyLockout();
      final clearedAck = await demo.setPump(true, commandId: 'd3');
      expect(clearedAck.ok, isTrue);

      await sub.cancel();
      demo.dispose();
    });

    test('StorageService isolates hardware cache from simulated readings',
        () async {
      final storage = StorageService(store: InMemoryKeyValueStore());
      final simulated = SensorReading(
        boardName: 'DEMO-SIMULATOR',
        soilPercent: 50,
        soilRaw: 2000,
        soilValid: true,
        dhtValid: true,
        pumpOn: false,
        timestamp: DateTime(2026, 1, 1),
        isSimulated: true,
      );
      await storage.saveCachedReading(simulated);
      expect(await storage.loadCachedReading(), isNull);

      final real = simulated.copyWith(
        boardName: 'ESP32',
        isSimulated: false,
      );
      await storage.saveCachedReading(real);
      final loaded = await storage.loadCachedReading();
      expect(loaded, isNotNull);
      expect(loaded!.isCached, isTrue);
      expect(loaded.boardName, 'ESP32');
    });
  });

  group('DashboardController state transitions & offline persistence', () {
    test('loads cached offline reading and executes schedule', () async {
      final store = InMemoryKeyValueStore();
      final storage = StorageService(store: store);
      await storage.saveCachedReading(
        SensorReading(
          boardName: 'ESP32',
          soilPercent: 35,
          soilRaw: 2400,
          soilValid: true,
          temperatureC: 23.0,
          humidityPercent: 55.0,
          dhtValid: true,
          pumpOn: false,
          timestamp: DateTime(2026, 1, 1, 9, 0),
        ),
      );

      final controller = DashboardController(
        storage: storage,
        firebaseAvailable: false,
        backendFactory: (
          mode, {
          required espBaseUrl,
          required espApiToken,
          required firebaseDatabaseUrl,
          required firebaseRootPath,
        }) {
          if (mode == DataSourceMode.espDirect) {
            return EspDirectIrrigationBackend(
              baseUrl: espBaseUrl,
              client: MockClient((_) async => throw Exception('offline')),
              basePollInterval: const Duration(minutes: 10),
            );
          }
          return DemoIrrigationBackend(
            tickInterval: const Duration(seconds: 30),
          );
        },
      );

      await controller.initialize(
          initialModeOverride: DataSourceMode.espDirect);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(controller.connectionState, DeviceConnectionState.offline);
      expect(controller.latestReading?.isCached, isTrue);
      expect(controller.latestReading?.soilPercent, 35);

      await controller.switchSourceMode(DataSourceMode.demo);
      expect(controller.isDemoMode, isTrue);
      expect(controller.connectionState, DeviceConnectionState.online);

      final now = DateTime(2026, 11, 30, 7, 15);
      await controller.addSchedule(
        const IrrigationSchedule(
          id: 'morning',
          label: 'Morning',
          hour: 7,
          minute: 15,
          durationSec: 20,
        ),
      );
      await controller.evaluateSchedulesAt(now);
      expect(controller.lastCommandAck?.ok, isTrue);
      expect(controller.lastCommandAck?.pumpOn, isTrue);

      controller.dispose();
    });
  });
}
