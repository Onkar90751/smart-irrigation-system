import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../../controllers/dashboard_controller.dart';
import '../../models/irrigation_models.dart';
import '../../network_discovery_service.dart';

class SettingsDialog extends StatefulWidget {
  final DashboardController controller;

  const SettingsDialog({super.key, required this.controller});

  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}

class _SettingsDialogState extends State<SettingsDialog> {
  late TextEditingController _espUrlController;
  late TextEditingController _apiTokenController;
  late TextEditingController _wattageController;
  late TextEditingController _rateController;
  late int _onThreshold;
  late int _offThreshold;
  late int _maxRuntimeSec;
  String? _validationError;
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    final c = widget.controller;
    _espUrlController = TextEditingController(text: c.espBaseUrl);
    _apiTokenController = TextEditingController(text: c.espApiToken);
    _wattageController =
        TextEditingController(text: c.pumpWattage.toStringAsFixed(0));
    _rateController =
        TextEditingController(text: c.electricityRatePerKWh.toStringAsFixed(2));
    _onThreshold = c.thresholds.onThreshold;
    _offThreshold = c.thresholds.offThreshold;
    _maxRuntimeSec = c.thresholds.maxRuntimeSec;
  }

  @override
  void dispose() {
    _espUrlController.dispose();
    _apiTokenController.dispose();
    _wattageController.dispose();
    _rateController.dispose();
    super.dispose();
  }

  Future<void> _scanSubnet() async {
    setState(() => _scanning = true);
    final service = NetworkDiscoveryService();
    final found = <NetworkDevice>[];
    final sub = service.devicesStream.listen((devices) {
      found
        ..clear()
        ..addAll(devices);
    });
    try {
      await service.startDiscovery();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => DeviceSelectionDialog(
          devices: found,
          onDeviceSelected: (device) {
            _espUrlController.text = 'http://${device.ipAddress}';
          },
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Discovery unavailable: $e')),
      );
    } finally {
      await sub.cancel();
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _save() async {
    final nextThresholds = IrrigationThresholds(
      onThreshold: _onThreshold,
      offThreshold: _offThreshold,
      maxRuntimeSec: _maxRuntimeSec,
    );
    final error = nextThresholds.validate();
    if (error != null) {
      setState(() => _validationError = error);
      return;
    }

    await widget.controller.updateThresholds(nextThresholds);
    await widget.controller.updateEspConnection(
      baseUrl: _espUrlController.text,
      apiToken: _apiTokenController.text,
    );

    final watts = double.tryParse(_wattageController.text) ?? 750.0;
    final rate = double.tryParse(_rateController.text) ?? 7.5;
    await widget.controller.updateEnergySettings(
      wattage: watts,
      ratePerKWh: rate,
    );

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return AlertDialog(
      title: const Text('System Configuration'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Data Source',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              SegmentedButton<DataSourceMode>(
                segments: [
                  const ButtonSegment(
                    value: DataSourceMode.demo,
                    label: Text('Demo'),
                    icon: Icon(Icons.science_outlined),
                  ),
                  const ButtonSegment(
                    value: DataSourceMode.espDirect,
                    label: Text('ESP LAN'),
                    icon: Icon(Icons.router_outlined),
                  ),
                  ButtonSegment(
                    value: DataSourceMode.firebase,
                    label: const Text('Firebase'),
                    icon: const Icon(Icons.cloud_outlined),
                    enabled: c.firebaseAvailable,
                  ),
                ],
                selected: {c.sourceMode},
                onSelectionChanged: (selection) async {
                  await c.switchSourceMode(selection.first);
                  if (mounted) setState(() {});
                },
              ),
              if (!c.firebaseAvailable)
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Firebase is not configured in this build. Use Demo or ESP LAN mode, or configure lib/firebase_options.dart.',
                    style: TextStyle(fontSize: 11, color: Colors.orange),
                  ),
                ),
              const Divider(height: 24),
              const Text(
                'ESP32 / ESP8266 Direct LAN Settings',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _espUrlController,
                      decoration: const InputDecoration(
                        labelText: 'Controller Base URL',
                        hintText: 'http://192.168.1.50',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (!kIsWeb) ...[
                    const SizedBox(width: 8),
                    IconButton.outlined(
                      onPressed: _scanning ? null : _scanSubnet,
                      tooltip: 'Discover ESP devices on Wi-Fi',
                      icon: _scanning
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.search),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _apiTokenController,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Device API Token (Bearer / X-API-Key)',
                  hintText: 'Matches DEVICE_API_TOKEN in secrets.h',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const Divider(height: 24),
              const Text(
                'Soil Moisture Thresholds & Safety Cutoff',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text('Turn Pump ON when moisture ≤ $_onThreshold%'),
              Slider(
                value: _onThreshold.toDouble(),
                min: 5,
                max: 80,
                divisions: 75,
                label: '$_onThreshold%',
                onChanged: (v) {
                  setState(() {
                    _onThreshold = v.round();
                    if (_offThreshold < _onThreshold + 5) {
                      _offThreshold = (_onThreshold + 5).clamp(10, 95);
                    }
                    _validationError = null;
                  });
                },
              ),
              Text('Turn Pump OFF when moisture ≥ $_offThreshold%'),
              Slider(
                value: _offThreshold.toDouble(),
                min: 10,
                max: 95,
                divisions: 85,
                label: '$_offThreshold%',
                onChanged: (v) {
                  setState(() {
                    _offThreshold = v.round();
                    _validationError = null;
                  });
                },
              ),
              Text('Max continuous pump runtime: ${_maxRuntimeSec}s'),
              Slider(
                value: _maxRuntimeSec.toDouble(),
                min: 30,
                max: 900,
                divisions: 29,
                label: '${_maxRuntimeSec}s',
                onChanged: (v) {
                  setState(() {
                    _maxRuntimeSec = v.round();
                    _validationError = null;
                  });
                },
              ),
              if (_validationError != null)
                Text(
                  _validationError!,
                  style: const TextStyle(color: Colors.red, fontSize: 12),
                ),
              const Divider(height: 24),
              const Text(
                'Energy Estimator',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _wattageController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Pump Wattage (W)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _rateController,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Tariff (₹/kWh)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
