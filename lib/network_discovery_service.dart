import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:network_info_plus/network_info_plus.dart';

class NetworkDevice {
  final String ipAddress;
  final String? macAddress;
  final String? hostname;
  final String? boardName;

  NetworkDevice({
    required this.ipAddress,
    this.macAddress,
    this.hostname,
    this.boardName,
  });
}

class NetworkDiscoveryService {
  static final NetworkDiscoveryService _instance =
      NetworkDiscoveryService._internal();
  factory NetworkDiscoveryService() => _instance;
  NetworkDiscoveryService._internal();

  final NetworkInfo _networkInfo = NetworkInfo();
  final List<NetworkDevice> _discoveredDevices = [];
  final StreamController<List<NetworkDevice>> _devicesController =
      StreamController<List<NetworkDevice>>.broadcast();

  Stream<List<NetworkDevice>> get devicesStream => _devicesController.stream;
  List<NetworkDevice> get discoveredDevices =>
      List.unmodifiable(_discoveredDevices);

  Future<void> startDiscovery({http.Client? client}) async {
    if (kIsWeb) {
      _devicesController.addError(
        UnsupportedError(
          'Subnet scanning is unavailable in web browsers. Enter the ESP IP directly.',
        ),
      );
      return;
    }

    final httpClient = client ?? http.Client();
    final ownsClient = client == null;
    try {
      final wifiIP = await _networkInfo.getWifiIP();
      if (wifiIP == null || !wifiIP.contains('.')) {
        throw Exception('Could not determine local Wi-Fi IP address');
      }

      final networkPrefix = wifiIP.substring(0, wifiIP.lastIndexOf('.'));
      _discoveredDevices.clear();
      _devicesController.add(const []);

      // Probe subnet in parallel batches of 24 to avoid multi-minute blocking.
      const batchSize = 24;
      for (var start = 1; start <= 254; start += batchSize) {
        final end = (start + batchSize - 1).clamp(1, 254);
        final futures = <Future<void>>[];
        for (var i = start; i <= end; i++) {
          final ip = '$networkPrefix.$i';
          futures.add(_probeIp(ip, httpClient));
        }
        await Future.wait(futures);
      }
    } catch (e) {
      _devicesController.addError(e);
    } finally {
      if (ownsClient) {
        httpClient.close();
      }
    }
  }

  Future<void> _probeIp(String ip, http.Client client) async {
    try {
      final uri = Uri.parse('http://$ip/status');
      final response =
          await client.get(uri).timeout(const Duration(milliseconds: 600));
      if (response.statusCode == 200 &&
          response.body.contains('soil_percent')) {
        _discoveredDevices.add(
          NetworkDevice(
            ipAddress: ip,
            hostname: 'esp-irrigation',
            boardName: response.body.contains('ESP8266') ? 'ESP8266' : 'ESP32',
          ),
        );
        _devicesController.add(List.unmodifiable(_discoveredDevices));
      }
    } catch (_) {
      // Host unreachable or not an irrigation controller.
    }
  }

  void dispose() {
    _devicesController.close();
  }
}

class DeviceSelectionDialog extends StatelessWidget {
  final List<NetworkDevice> devices;
  final ValueChanged<NetworkDevice> onDeviceSelected;

  const DeviceSelectionDialog({
    super.key,
    required this.devices,
    required this.onDeviceSelected,
  });

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Select ESP Device'),
      content: SizedBox(
        width: double.maxFinite,
        child: devices.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Text('No irrigation controllers found on this subnet.'),
              )
            : ListView.builder(
                shrinkWrap: true,
                itemCount: devices.length,
                itemBuilder: (context, index) {
                  final device = devices[index];
                  return ListTile(
                    leading: const Icon(Icons.memory),
                    title: Text(
                      '${device.boardName ?? 'ESP'} (${device.ipAddress})',
                    ),
                    subtitle: Text(
                      'Hostname: ${device.hostname ?? 'Unknown'}',
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      onDeviceSelected(device);
                    },
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
