import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:network_info_plus/network_info_plus.dart';

class NetworkDevice {
  final String ipAddress;
  final String? macAddress;
  final String? hostname;

  NetworkDevice({
    required this.ipAddress,
    this.macAddress,
    this.hostname,
  });
}

class NetworkDiscoveryService {
  static final NetworkDiscoveryService _instance = NetworkDiscoveryService._internal();
  factory NetworkDiscoveryService() => _instance;
  NetworkDiscoveryService._internal();

  final NetworkInfo _networkInfo = NetworkInfo();
  final List<NetworkDevice> _discoveredDevices = [];
  final StreamController<List<NetworkDevice>> _devicesController = 
      StreamController<List<NetworkDevice>>.broadcast();

  Stream<List<NetworkDevice>> get devicesStream => _devicesController.stream;
  List<NetworkDevice> get discoveredDevices => List.unmodifiable(_discoveredDevices);

  Future<void> startDiscovery() async {
    try {
      final wifiIP = await _networkInfo.getWifiIP();
      if (wifiIP == null) {
        throw Exception('Could not get WiFi IP address');
      }

      // Simple network scanning by checking common local IP ranges
      final networkPrefix = wifiIP.substring(0, wifiIP.lastIndexOf('.'));
      _discoveredDevices.clear();
      
      // Scan the local network (last octet from 1 to 254)
      for (var i = 1; i <= 254; i++) {
        final ip = '$networkPrefix.$i';
        if (await _isESPDevice(ip)) {
          _discoveredDevices.add(NetworkDevice(ipAddress: ip));
          _devicesController.add(_discoveredDevices);
        }
      }
    } catch (e) {
      _devicesController.addError(e);
    }
  }

  Future<bool> _isESPDevice(String ip) async {
    try {
      // Try to connect to common ESP web server ports
      final socket = await Socket.connect(ip, 80, timeout: const Duration(seconds: 1));
      socket.destroy();
      return true;
    } catch (_) {
      try {
        final socket = await Socket.connect(ip, 8080, timeout: const Duration(seconds: 1));
        socket.destroy();
        return true;
      } catch (_) {
        return false;
      }
    }
  }

  void dispose() {
    _devicesController.close();
  }
}

class DeviceSelectionDialog extends StatelessWidget {
  final List<NetworkDevice> devices;
  final Function(NetworkDevice) onDeviceSelected;

  const DeviceSelectionDialog({
    Key? key,
    required this.devices,
    required this.onDeviceSelected,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Select ESP Device'),
      content: SizedBox(
        width: double.maxFinite,
        child: devices.isEmpty
            ? const Center(child: Text('No devices found'))
            : ListView.builder(
                shrinkWrap: true,
                itemCount: devices.length,
                itemBuilder: (context, index) {
                  final device = devices[index];
                  return ListTile(
                    title: Text('ESP Device: ${device.ipAddress}'),
                    subtitle: Text('Hostname: ${device.hostname ?? 'Unknown'}'),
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
