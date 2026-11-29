import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import 'config/app_config.dart';
import 'controllers/dashboard_controller.dart';
import 'models/irrigation_models.dart';
import 'ui/widgets/irrigation_charts.dart';
import 'ui/widgets/settings_sheet.dart';

const Color _primaryColor = Color(0xFF2E7D32);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  bool firebaseAvailable = false;
  try {
    final options = AppConfig.firebaseOptionsFromEnv();
    if (options != null) {
      await Firebase.initializeApp(options: options);
      firebaseAvailable = true;
    } else {
      debugPrint(
        '[Firebase] Not configured via --dart-define. Starting in Demo/ESP LAN mode.',
      );
    }
  } catch (e) {
    debugPrint('[Firebase] Initialization skipped: $e');
  }

  final controller = DashboardController(firebaseAvailable: firebaseAvailable);
  await controller.initialize();

  runApp(IrrigationApp(controller: controller));
}

class IrrigationApp extends StatefulWidget {
  final DashboardController controller;
  final bool useGoogleFonts;

  const IrrigationApp({
    super.key,
    required this.controller,
    this.useGoogleFonts = true,
  });

  @override
  State<IrrigationApp> createState() => _IrrigationAppState();
}

class _IrrigationAppState extends State<IrrigationApp> {
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final lightBase = ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: _primaryColor,
            brightness: Brightness.light,
          ),
          scaffoldBackgroundColor: const Color(0xFFF6F8F6),
        );
        final darkBase = ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(
            seedColor: _primaryColor,
            brightness: Brightness.dark,
          ),
          scaffoldBackgroundColor: const Color(0xFF101411),
        );

        return MaterialApp(
          title: 'Smart Irrigation System',
          debugShowCheckedModeBanner: false,
          theme: widget.useGoogleFonts
              ? lightBase.copyWith(
                  textTheme: GoogleFonts.poppinsTextTheme(lightBase.textTheme),
                )
              : lightBase,
          darkTheme: widget.useGoogleFonts
              ? darkBase.copyWith(
                  textTheme: GoogleFonts.poppinsTextTheme(darkBase.textTheme),
                )
              : darkBase,
          themeMode:
              widget.controller.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          home: IrrigationDashboard(controller: widget.controller),
        );
      },
    );
  }
}

class IrrigationDashboard extends StatelessWidget {
  final DashboardController controller;

  const IrrigationDashboard({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final reading = controller.latestReading;
        final alerts = controller.activeAlerts;

        return Scaffold(
          appBar: AppBar(
            title: const Text('Smart Irrigation'),
            centerTitle: false,
            actions: [
              _SourceModeBadge(
                mode: controller.sourceMode,
                connectionState: controller.connectionState,
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: 'Reconnect / Refresh',
                onPressed: controller.reconnect,
              ),
              IconButton(
                icon: const Icon(Icons.tune),
                tooltip: 'System Configuration',
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => SettingsDialog(controller: controller),
                ),
              ),
              IconButton(
                icon: Icon(
                  controller.isDarkMode ? Icons.light_mode : Icons.dark_mode,
                ),
                tooltip: controller.isDarkMode
                    ? 'Switch to Light Mode'
                    : 'Switch to Dark Mode',
                onPressed: controller.toggleTheme,
              ),
            ],
          ),
          body: controller.isLoading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: controller.reconnect,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1200),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (controller.isDemoMode)
                              _DemoModeBanner(controller: controller),
                            if (controller.isDemoMode)
                              const SizedBox(height: 12),
                            _ConnectionHealthBar(controller: controller),
                            if (alerts.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              _AlertsPanel(
                                alerts: alerts,
                                onClearLockout:
                                    (reading?.safetyLockout ?? false)
                                        ? controller.clearSafetyLockout
                                        : null,
                              ),
                            ],
                            const SizedBox(height: 16),
                            if (reading == null)
                              _EmptyStateCard(controller: controller)
                            else ...[
                              _ResponsiveSensorGrid(
                                controller: controller,
                                reading: reading,
                              ),
                              const SizedBox(height: 16),
                              _AutoIrrigationCard(controller: controller),
                              const SizedBox(height: 16),
                              _SchedulesCard(controller: controller),
                              const SizedBox(height: 16),
                              _ResponsiveChartsSection(controller: controller),
                              const SizedBox(height: 16),
                              _ElectricityCard(controller: controller),
                            ],
                            const SizedBox(height: 16),
                            _DebugLogsCard(logs: controller.debugLogs),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _SourceModeBadge extends StatelessWidget {
  final DataSourceMode mode;
  final DeviceConnectionState connectionState;

  const _SourceModeBadge({
    required this.mode,
    required this.connectionState,
  });

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (mode) {
      DataSourceMode.demo => ('DEMO', Colors.deepPurple),
      DataSourceMode.espDirect => ('ESP LAN', Colors.teal),
      DataSourceMode.firebase => ('FIREBASE', Colors.amber.shade800),
    };
    final dotColor = switch (connectionState) {
      DeviceConnectionState.online => Colors.green,
      DeviceConnectionState.connecting => Colors.orange,
      DeviceConnectionState.offline => Colors.grey,
      DeviceConnectionState.error => Colors.red,
    };

    return Semantics(
      label: 'Data source $label, connection ${connectionState.name}',
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DemoModeBanner extends StatelessWidget {
  final DashboardController controller;

  const _DemoModeBanner({required this.controller});

  @override
  Widget build(BuildContext context) {
    final demo = controller.demoBackend;
    return Card(
      color: Colors.deepPurple.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.deepPurple.withValues(alpha: 0.4)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.science, color: Colors.deepPurple),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'DEMONSTRATION MODE — Simulated Sensors & Virtual Pump',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.deepPurple,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            const Text(
              'Values shown below are simulated locally and completely isolated from physical ESP32 hardware and Firebase.',
              style: TextStyle(fontSize: 12),
            ),
            if (demo != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.water_drop_outlined, size: 16),
                    label: const Text('Simulate Dry Soil (18%)'),
                    onPressed: () =>
                        demo.setSimulatedConditions(soilPercent: 18),
                  ),
                  FilterChip(
                    label: const Text('Low Water Fault'),
                    selected: demo.simulateLowWater,
                    onSelected: (v) => demo.setSimulatedConditions(lowWater: v),
                  ),
                  FilterChip(
                    label: const Text('Soil Sensor Fault'),
                    selected: demo.simulateSoilFault,
                    onSelected: (v) =>
                        demo.setSimulatedConditions(soilFault: v),
                  ),
                  FilterChip(
                    label: const Text('Simulate Offline'),
                    selected: demo.simulateOffline,
                    onSelected: (v) => demo.setSimulatedConditions(offline: v),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConnectionHealthBar extends StatelessWidget {
  final DashboardController controller;

  const _ConnectionHealthBar({required this.controller});

  @override
  Widget build(BuildContext context) {
    final reading = controller.latestReading;
    final state = controller.connectionState;
    final formattedTime = reading != null
        ? DateFormat('HH:mm:ss').format(reading.timestamp)
        : 'Never';

    final (statusText, statusColor, statusIcon) = switch (state) {
      DeviceConnectionState.online => (
          reading?.isCached == true ? 'Cached (Stale)' : 'Online',
          Colors.green,
          Icons.check_circle_outline,
        ),
      DeviceConnectionState.connecting => (
          'Connecting...',
          Colors.orange,
          Icons.sync,
        ),
      DeviceConnectionState.offline => (
          'Offline (Showing Cached Data)',
          Colors.grey,
          Icons.cloud_off,
        ),
      DeviceConnectionState.error => (
          'Connection Error',
          Colors.red,
          Icons.error_outline,
        ),
    };

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Wrap(
          spacing: 16,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(statusIcon, color: statusColor, size: 20),
                const SizedBox(width: 8),
                Text(
                  statusText,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ],
            ),
            if (reading != null)
              Text(
                'Board: ${reading.boardName}  •  IP: ${reading.ipAddress ?? 'N/A'}  •  Last update: $formattedTime',
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
      ),
    );
  }
}

class _AlertsPanel extends StatelessWidget {
  final List<IrrigationAlert> alerts;
  final VoidCallback? onClearLockout;

  const _AlertsPanel({required this.alerts, this.onClearLockout});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: alerts.map((alert) {
        final color = switch (alert.severity) {
          AlertSeverity.critical => Colors.red,
          AlertSeverity.warning => Colors.orange.shade800,
          AlertSeverity.info => Colors.blue,
        };
        final icon = switch (alert.severity) {
          AlertSeverity.critical => Icons.gpp_maybe,
          AlertSeverity.warning => Icons.warning_amber_rounded,
          AlertSeverity.info => Icons.info_outline,
        };
        return Card(
          color: color.withValues(alpha: 0.1),
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: color.withValues(alpha: 0.45)),
          ),
          child: ListTile(
            leading: Icon(icon, color: color),
            title: Text(
              alert.title,
              style: TextStyle(fontWeight: FontWeight.bold, color: color),
            ),
            subtitle: Text(alert.message),
            trailing: alert.code == 'safety_lockout' && onClearLockout != null
                ? FilledButton.tonal(
                    onPressed: onClearLockout,
                    child: const Text('Clear Lockout'),
                  )
                : null,
          ),
        );
      }).toList(),
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  final DashboardController controller;

  const _EmptyStateCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            const Icon(Icons.sensors_off, size: 56, color: Colors.grey),
            const SizedBox(height: 12),
            const Text(
              'No Sensor Readings Yet',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Connect your ESP32/ESP8266 device or switch to Demonstration Mode in Settings to explore the dashboard.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              children: [
                FilledButton.icon(
                  onPressed: () =>
                      controller.switchSourceMode(DataSourceMode.demo),
                  icon: const Icon(Icons.science),
                  label: const Text('Launch Demo Mode'),
                ),
                OutlinedButton.icon(
                  onPressed: controller.reconnect,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Retry Connection'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ResponsiveSensorGrid extends StatelessWidget {
  final DashboardController controller;
  final SensorReading reading;

  const _ResponsiveSensorGrid({
    required this.controller,
    required this.reading,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cols = width >= 960 ? 4 : (width >= 600 ? 2 : 1);
        final ratio = width >= 960 ? 1.35 : (width >= 600 ? 1.65 : 2.1);

        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: cols,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: ratio,
          children: [
            _MetricCard(
              title: 'Soil Moisture',
              value: reading.soilValid ? '${reading.soilPercent}%' : 'FAULT',
              subtitle:
                  'Raw ADC: ${reading.soilRaw} • ${reading.isSimulated ? "Simulated" : (reading.isCached ? "Cached" : "Live")}',
              icon: Icons.water_drop,
              color: reading.soilValid ? Colors.blue : Colors.red,
              progress: reading.soilValid ? reading.soilPercent / 100.0 : 0.0,
            ),
            _MetricCard(
              title: 'Temperature',
              value: reading.dhtValid && reading.temperatureC != null
                  ? '${reading.temperatureC!.toStringAsFixed(1)} °C'
                  : 'N/A',
              subtitle: reading.dhtValid
                  ? 'DHT ambient temperature'
                  : 'DHT sensor unavailable',
              icon: Icons.thermostat,
              color: Colors.deepOrange,
            ),
            _MetricCard(
              title: 'Air Humidity',
              value: reading.dhtValid && reading.humidityPercent != null
                  ? '${reading.humidityPercent!.toStringAsFixed(1)}%'
                  : 'N/A',
              subtitle: reading.waterLevelSensorEnabled
                  ? (reading.waterLow ? 'Tank: LOW WATER' : 'Tank: OK')
                  : 'Water level switch not installed',
              icon: Icons.air,
              color: Colors.teal,
              progress: reading.dhtValid && reading.humidityPercent != null
                  ? reading.humidityPercent! / 100.0
                  : null,
            ),
            _PumpControlCard(
              controller: controller,
              reading: reading,
            ),
          ],
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final IconData icon;
  final Color color;
  final double? progress;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.icon,
    required this.color,
    this.progress,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$title $value, $subtitle',
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Flexible(
                    child: Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Icon(icon, color: color),
                ],
              ),
              Text(
                value,
                style:
                    const TextStyle(fontSize: 26, fontWeight: FontWeight.bold),
              ),
              if (progress != null)
                LinearProgressIndicator(
                  value: progress!.clamp(0.0, 1.0),
                  backgroundColor: Colors.grey.withValues(alpha: 0.2),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              Text(
                subtitle,
                style: Theme.of(context).textTheme.bodySmall,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PumpControlCard extends StatelessWidget {
  final DashboardController controller;
  final SensorReading reading;

  const _PumpControlCard({
    required this.controller,
    required this.reading,
  });

  @override
  Widget build(BuildContext context) {
    final ack = controller.lastCommandAck;
    final disabled = reading.safetyLockout ||
        !reading.soilValid ||
        (reading.waterLevelSensorEnabled && reading.waterLow);

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Water Pump',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    reading.pumpOn ? 'ON' : 'OFF',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  backgroundColor: (reading.pumpOn ? Colors.green : Colors.grey)
                      .withValues(alpha: 0.16),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('OFF',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                Semantics(
                  label: 'Toggle water pump',
                  toggled: reading.pumpOn,
                  child: Switch.adaptive(
                    value: reading.pumpOn,
                    activeThumbColor: _primaryColor,
                    onChanged: disabled
                        ? null
                        : (val) async {
                            final res = await controller.setPump(val);
                            if (context.mounted && !res.ok) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(res.message)),
                              );
                            }
                          },
                  ),
                ),
                const SizedBox(width: 8),
                const Text('ON', style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
            Text(
              reading.manualOverride
                  ? 'Manual override (${reading.overrideRemainingSec}s left)'
                  : (ack != null ? 'Ack: ${ack.ackId}' : 'Safe state enforced'),
              style: Theme.of(context).textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _AutoIrrigationCard extends StatelessWidget {
  final DashboardController controller;

  const _AutoIrrigationCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    final t = controller.thresholds;
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: SwitchListTile.adaptive(
        value: controller.autoEnabled,
        activeThumbColor: _primaryColor,
        secondary: Icon(
          controller.autoEnabled ? Icons.autorenew : Icons.pan_tool_outlined,
          color: controller.autoEnabled ? Colors.green : Colors.orange,
        ),
        title: Text(
          controller.autoEnabled
              ? 'Automatic Irrigation Mode'
              : 'Manual Override Mode',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          controller.autoEnabled
              ? 'Turns ON ≤ ${t.onThreshold}% moisture, OFF ≥ ${t.offThreshold}% (max ${t.maxRuntimeSec}s run)'
              : 'Auto-watering paused. Use the Water Pump switch for 30s manual control.',
        ),
        onChanged: controller.setAutoMode,
      ),
    );
  }
}

class _SchedulesCard extends StatelessWidget {
  final DashboardController controller;

  const _SchedulesCard({required this.controller});

  Future<void> _addScheduleDialog(BuildContext context) async {
    final labelController = TextEditingController(text: 'Morning Watering');
    TimeOfDay selectedTime = const TimeOfDay(hour: 6, minute: 30);
    int durationSec = 30;

    final created = await showDialog<IrrigationSchedule>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Add Irrigation Schedule'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelController,
                decoration: const InputDecoration(
                  labelText: 'Label',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Start Time'),
                trailing: TextButton(
                  onPressed: () async {
                    final picked = await showTimePicker(
                      context: ctx,
                      initialTime: selectedTime,
                    );
                    if (picked != null) {
                      setState(() => selectedTime = picked);
                    }
                  },
                  child: Text(selectedTime.format(ctx)),
                ),
              ),
              Text('Run Duration: ${durationSec}s'),
              Slider(
                value: durationSec.toDouble(),
                min: 10,
                max: 300,
                divisions: 29,
                onChanged: (v) => setState(() => durationSec = v.round()),
              ),
              const Text(
                'Note: App-managed schedules trigger while the dashboard is running; standalone offline hardware scheduling requires an RTC/NTP module.',
                style: TextStyle(fontSize: 11, color: Colors.grey),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop(
                  IrrigationSchedule(
                    id: 'sched_${DateTime.now().millisecondsSinceEpoch}',
                    label: labelController.text.trim().isEmpty
                        ? 'Scheduled Irrigation'
                        : labelController.text.trim(),
                    hour: selectedTime.hour,
                    minute: selectedTime.minute,
                    durationSec: durationSec,
                  ),
                );
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
    labelController.dispose();

    if (created != null) {
      await controller.addSchedule(created);
    }
  }

  @override
  Widget build(BuildContext context) {
    final schedules = controller.schedules;
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Irrigation Schedules',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _addScheduleDialog(context),
                  icon: const Icon(Icons.add_alarm, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (schedules.isEmpty)
              const Text(
                'No schedules configured. Tap Add to schedule automated runs while connected.',
                style: TextStyle(color: Colors.grey),
              )
            else
              ...schedules.map(
                (s) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.schedule),
                  title: Text('${s.label} (${s.formattedTime()})'),
                  subtitle: Text('Duration: ${s.durationSec}s'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch.adaptive(
                        value: s.enabled,
                        onChanged: (v) => controller.toggleSchedule(s.id, v),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_outline),
                        tooltip: 'Delete schedule',
                        onPressed: () => controller.removeSchedule(s.id),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ResponsiveChartsSection extends StatelessWidget {
  final DashboardController controller;

  const _ResponsiveChartsSection({required this.controller});

  @override
  Widget build(BuildContext context) {
    final reading = controller.latestReading;
    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 900;
        final soilCard = SoilMoistureChartCard(
          spots: controller.soilMoistureSpots,
          currentMoisture: reading?.soilPercent,
          thresholds: controller.thresholds,
        );
        final envCard = EnvironmentChartCard(
          tempSpots: controller.temperatureSpots,
          humiditySpots: controller.humiditySpots,
        );
        final pumpCard = PumpStatusChartCard(
          spots: controller.pumpStatusSpots,
          isPumpOn: reading?.pumpOn ?? false,
        );

        if (isWide) {
          return Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: soilCard),
                  const SizedBox(width: 12),
                  Expanded(child: envCard),
                ],
              ),
              const SizedBox(height: 12),
              pumpCard,
            ],
          );
        }

        return Column(
          children: [
            soilCard,
            const SizedBox(height: 12),
            envCard,
            const SizedBox(height: 12),
            pumpCard,
          ],
        );
      },
    );
  }
}

class _ElectricityCard extends StatelessWidget {
  final DashboardController controller;

  const _ElectricityCard({required this.controller});

  @override
  Widget build(BuildContext context) {
    final runtimeMin =
        (controller.totalRuntimeSeconds / 60.0).toStringAsFixed(1);
    final kwh = controller.energyConsumedKWh.toStringAsFixed(3);
    final cost = controller.totalElectricityCost.toStringAsFixed(2);

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Estimated Energy & Cost',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _StatPill(
                  label: 'Total Runtime',
                  value: '$runtimeMin min',
                  color: Colors.blue,
                ),
                _StatPill(
                  label: 'Energy Used',
                  value: '$kwh kWh',
                  color: Colors.orange,
                ),
                _StatPill(
                  label: 'Estimated Cost',
                  value: '₹$cost',
                  color: Colors.green,
                ),
                _StatPill(
                  label: 'Pump Rating',
                  value:
                      '${controller.pumpWattage.toInt()}W @ ₹${controller.electricityRatePerKWh}/kWh',
                  color: Colors.purple,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 11)),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _DebugLogsCard extends StatelessWidget {
  final List<String> logs;

  const _DebugLogsCard({required this.logs});

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ExpansionTile(
        title: Text('System Logs (${logs.length})'),
        children: [
          Container(
            height: 160,
            padding: const EdgeInsets.all(8),
            child: logs.isEmpty
                ? const Center(child: Text('No log entries yet.'))
                : ListView.builder(
                    itemCount: logs.length,
                    itemBuilder: (_, idx) => Text(
                      logs[idx],
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
