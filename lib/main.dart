import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'dart:async';
import 'package:google_fonts/google_fonts.dart';
import 'package:fl_chart/fl_chart.dart';

import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  runApp(const IrrigationApp());
}

// Color Scheme
const Color _primaryColor = Color(0xFF4CAF50); // Green
const Color _textSecondary = Color(0xFF757575); // Gray for secondary text

class IrrigationApp extends StatefulWidget {
  const IrrigationApp({super.key});

  @override
  State<IrrigationApp> createState() => _IrrigationAppState();
}

class _IrrigationAppState extends State<IrrigationApp> {
  bool _isDarkMode = false;

  void _toggleTheme() {
    setState(() {
      _isDarkMode = !_isDarkMode;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Irrigation Dashboard',
      theme: ThemeData(
        brightness: Brightness.light,
        primarySwatch: Colors.green,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        textTheme: GoogleFonts.poppinsTextTheme(),
        scaffoldBackgroundColor: Colors.white,
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        primarySwatch: Colors.green,
        visualDensity: VisualDensity.adaptivePlatformDensity,
        textTheme: GoogleFonts.poppinsTextTheme(ThemeData.dark().textTheme),
        scaffoldBackgroundColor: const Color(0xFF121212),
        cardColor: const Color(0xFF1E1E1E),
      ),
      themeMode: _isDarkMode ? ThemeMode.dark : ThemeMode.light,
      home: IrrigationDashboard(
          onToggleTheme: _toggleTheme, isDarkMode: _isDarkMode),
      debugShowCheckedModeBanner: false,
    );
  }
}

class IrrigationDashboard extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDarkMode;

  const IrrigationDashboard({
    super.key,
    required this.onToggleTheme,
    required this.isDarkMode,
  });

  @override
  State<IrrigationDashboard> createState() => _IrrigationDashboardState();
}

class _IrrigationDashboardState extends State<IrrigationDashboard> {
  final DatabaseReference _databaseRef = FirebaseDatabase.instanceFor(
          app: Firebase.app(),
          databaseURL: 'https://idp-b21-default-rtdb.firebaseio.com/')
      .ref('idp-b21');
  Timer? _pumpTimer;
  Timer? _runtimeUpdateTimer;
  final ValueNotifier<List<String>> _debugLogs = ValueNotifier([]);
  final ValueNotifier<List<FlSpot>> _soilMoistureData = ValueNotifier([]);
  final ValueNotifier<List<FlSpot>> _pumpStatusData = ValueNotifier([]);
  final ValueNotifier<List<FlSpot>> _energyConsumptionData = ValueNotifier([]);
  final ValueNotifier<List<FlSpot>> _costData = ValueNotifier([]);
  DateTime? _startTime;
  int? _lastSoilPercent;




  
  int? _lastSoilRaw;
  String? _lastPumpStatus;
  final ValueNotifier<int> _currentMoisture = ValueNotifier(0);
  final ValueNotifier<bool> _isPumpOn = ValueNotifier(false);
  final ValueNotifier<double> _totalPumpOnTimeSeconds = ValueNotifier(0);
  DateTime? _pumpOnStartTime;
  final ValueNotifier<bool> _isDeviceLive = ValueNotifier(false);
  DateTime? _lastDataReceivedTime;
  Map<String, dynamic>? _lastReceivedData;

  // Configurable values
  final double _pumpWattage = 750.0; // Watts (0.75 kW)
  final double _electricityRatePerKWh = 7.5; // Rupees per kWh

  // Auto-irrigation settings
  final ValueNotifier<bool> _autoIrrigationEnabled = ValueNotifier(true);
  final int _soilMoistureThreshold = 30; // Turn pump ON if moisture below 30%
  final int _soilMoistureSafeLevel = 60; // Turn pump OFF if moisture above 60%

  @override
  void initState() {
    super.initState();
    _startTime = DateTime.now();
    _log('--- IrrigationDashboard State Initialized ---');
    _log('Database Reference Path: ${_databaseRef.path}');

    // Listen to auto-irrigation toggle changes
    _autoIrrigationEnabled.addListener(() {
      if (!_autoIrrigationEnabled.value) {
        // When auto mode is disabled, force pump OFF
        _log('Auto-Irrigation: Manual override - forcing pump OFF');
        _databaseRef.update({'pump': 'OFF'});
      } else {
        // When auto mode is re-enabled, log it
        _log('Auto-Irrigation: Auto mode re-enabled');
      }
    });

    // Start a timer to check device connectivity (runs every 15 seconds to reduce overhead)
    Timer.periodic(const Duration(seconds: 15), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }

      // If no data received in last 10 seconds, mark device as offline
      if (_lastDataReceivedTime != null) {
        final timeSinceLastData =
            DateTime.now().difference(_lastDataReceivedTime!);
        if (timeSinceLastData.inSeconds > 10 && _isDeviceLive.value) {
          _isDeviceLive.value = false;
        }
      }
    });
  }

  Future<void> _setPumpStatus(bool isOn) async {
    // Cancel any existing timer
    _pumpTimer?.cancel();

    final newStatus = isOn ? 'ON' : 'OFF';
    _log('Setting pump status to: $newStatus');

    try {
      await _databaseRef.child('pump').set(newStatus);
      _log('Pump status updated successfully in Firebase.');

      // If turning the pump ON, start a timer to turn it off automatically
      if (isOn) {
        _log('Starting auto-off timer for 10 seconds.');
        _pumpTimer = Timer(const Duration(seconds: 10), () {
          _log('Auto-off timer fired. Turning pump OFF.');
          // Check if the widget is still in the tree before calling setState
          if (mounted) {
            _setPumpStatus(false);
          }
        });
      }
    } catch (e) {
      _log('Error setting pump status: $e');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error controlling pump: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leadingWidth: 100,
        leading: ValueListenableBuilder<bool>(
          valueListenable: _isDeviceLive,
          builder: (context, isLive, child) {
            return isLive
                ? Padding(
                    padding: const EdgeInsets.only(left: 8.0),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.green.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.green, width: 1),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Colors.green,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            const Text(
                              'ESP8266',
                              style: TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.green),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                : const SizedBox.shrink();
          },
        ),
        title: const Text('Soil Monitoring'),
        centerTitle: true,
        backgroundColor: Colors.transparent,
        elevation: 0,
        titleTextStyle: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white
                  : Colors.black,
              fontWeight: FontWeight.bold,
            ),
        actions: [
          IconButton(
            icon: Icon(
              widget.isDarkMode ? Icons.light_mode : Icons.dark_mode,
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white
                  : Colors.black,
            ),
            onPressed: widget.onToggleTheme,
            tooltip: widget.isDarkMode
                ? 'Switch to Light Mode'
                : 'Switch to Dark Mode',
          ),
        ],
      ),
      body: StreamBuilder<DatabaseEvent>(
        // Reduce rebuild frequency
        key: const ValueKey('firebase_stream'),
        // Continuously listens to Firebase - never stops
        // This stream is always active, monitoring for ESP8266 data
        stream: _databaseRef.onValue,
        builder: (context, snapshot) {
          // Handle loading state
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          // Handle errors
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}'));
          }

          // Check if we have data
          if (!snapshot.hasData || snapshot.data!.snapshot.value == null) {
            return const Center(child: Text('No data available from device.'));
          }

          // Try to parse the data
          try {
            final data = snapshot.data!.snapshot.value;

            if (data == null) {
              return const Center(
                  child: Text('No data available from device.'));
            }

            final dataMap = Map<String, dynamic>.from(data as Map);

            // Check if we have valid sensor data (not just empty/default values)
            final int soilPercent = dataMap['soil_percent'] as int? ?? 0;
            final int soilRaw = dataMap['soil_raw'] as int? ?? 0;
            final String pumpStatus = dataMap['pump'] as String? ?? 'OFF';
            final String? ipAddress = dataMap['ip'] as String?;

            // Check if this is new data (not cached)
            bool isNewData = false;

            if (_lastReceivedData != null) {
              // Compare with last received data to see if anything changed
              final lastSoil = _lastReceivedData!['soil_raw'] as int? ?? -1;
              final lastPercent =
                  _lastReceivedData!['soil_percent'] as int? ?? -1;
              final lastPump = _lastReceivedData!['pump'] as String? ?? '';

              // Data is new if ANY value changed
              isNewData = (soilRaw != lastSoil) ||
                  (soilPercent != lastPercent) ||
                  (pumpStatus != lastPump);
            } else {
              // First time receiving data - always consider it new
              isNewData = true;
            }

            // Store current data for next comparison
            _lastReceivedData = Map<String, dynamic>.from(dataMap);

            // Device is live if we have ANY data (even if all zeros on first connect)
            // OR if data is actively changing
            final bool hasValidData = isNewData ||
                (soilRaw > 0) ||
                (ipAddress != null && ipAddress.isNotEmpty);

            // Update device status only if it changed
            if (hasValidData && !_isDeviceLive.value) {
              _lastDataReceivedTime = DateTime.now();
              _isDeviceLive.value = true;
              debugPrint('[ESP8266] Device connected');
            } else if (!hasValidData && _isDeviceLive.value) {
              _isDeviceLive.value = false;
              debugPrint('[ESP8266] Device disconnected');
            }

            if (hasValidData) {
              // Update last data received time
              if (isNewData) {
                _lastDataReceivedTime = DateTime.now();
              }

              // Calculate pump status early for auto-irrigation
              final bool isPumpOn = pumpStatus == 'on' || pumpStatus == 'ON';

              // Only handle data if it changed
              if (isNewData) {
                _handleData(dataMap);

                // Auto-irrigation logic
                if (_autoIrrigationEnabled.value && _isDeviceLive.value) {
                  _checkAndControlPump(soilPercent, isPumpOn);
                }
              }
            } else {
              // No valid data, show offline screen
              return const Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.cloud_off, size: 64, color: Colors.grey),
                    SizedBox(height: 16),
                    Text(
                      'ESP8266 Not Connected',
                      style:
                          TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Waiting for device to come online...',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ],
                ),
              );
            }

            final bool isPumpOn = pumpStatus == 'on' || pumpStatus == 'ON';

            return SingleChildScrollView(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                children: [
                  _buildInfoAndControlsGrid(soilPercent, soilRaw, isPumpOn),
                  const SizedBox(height: 16),
                  _buildAutoIrrigationToggle(),
                  const SizedBox(height: 16),
                  _buildChartCard(),
                  const SizedBox(height: 16),
                  _buildPumpStatusChart(),
                  const SizedBox(height: 16),
                  _buildElectricityConsumptionCard(),
                  const SizedBox(height: 16),
                  _buildEnergyConsumptionGraph(),
                  const SizedBox(height: 16),
                  _buildDebugLogCard(),
                ],
              ),
            );
          } catch (e) {
            return Center(child: Text('Error parsing data: $e'));
          }
        },
      ),
    );
  }

  @override
  void dispose() {
    _pumpTimer?.cancel();
    _runtimeUpdateTimer?.cancel();
    _debugLogs.dispose();
    _currentMoisture.dispose();
    _isPumpOn.dispose();
    _isDeviceLive.dispose();
    _autoIrrigationEnabled.dispose();
    _soilMoistureData.dispose();
    _pumpStatusData.dispose();
    _energyConsumptionData.dispose();
    _costData.dispose();
    _totalPumpOnTimeSeconds.dispose();
    super.dispose();
  }

  Widget _buildAutoIrrigationToggle() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ValueListenableBuilder<bool>(
          valueListenable: _autoIrrigationEnabled,
          builder: (context, isAutoEnabled, child) {
            return Row(
              children: [
                Icon(
                  isAutoEnabled ? Icons.autorenew : Icons.pan_tool,
                  color: isAutoEnabled ? Colors.green : Colors.orange,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isAutoEnabled
                            ? 'Auto-Irrigation Mode'
                            : 'Manual Override',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        isAutoEnabled
                            ? 'System automatically controls pump based on soil moisture'
                            : 'Pump is forced OFF. Toggle ON to resume auto mode',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Switch.adaptive(
                  value: isAutoEnabled,
                  onChanged: (value) {
                    _autoIrrigationEnabled.value = value;
                  },
                  activeColor: Colors.green,
                  inactiveThumbColor: Colors.orange,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSensorGrid(int soilPercent, int soilRaw, String pumpStatus) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth > 600;
        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: isDesktop ? 3 : 2,
          childAspectRatio: isDesktop ? 1.8 : 1.3,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          children: [
            _buildSensorCard(
              'Soil Moisture',
              '$soilPercent%',
              'Calibrated moisture level',
              Icons.water_drop,
              Colors.blue,
              progress: soilPercent / 100.0,
            ),
            _buildSensorCard(
              'Raw Soil Reading',
              '$soilRaw',
              'Raw sensor value',
              Icons.analytics,
              Colors.purple,
            ),
            _buildSensorCard(
              'Pump Status',
              pumpStatus,
              'Water pump state',
              Icons.power_settings_new,
              pumpStatus == 'ON' ? _primaryColor : _textSecondary,
            ),
          ],
        );
      },
    );
  }

  Widget _buildSensorCard(
    String title,
    String value,
    String subtitle,
    IconData icon,
    Color color, {
    double? progress,
  }) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                    child: Text(title,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.bold),
                        overflow: TextOverflow.ellipsis)),
                Icon(icon, color: color),
              ],
            ),
            Text(value,
                style:
                    const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
            Text(subtitle,
                style: const TextStyle(color: Colors.grey, fontSize: 12)),
            if (progress != null)
              Padding(
                padding: const EdgeInsets.only(top: 8.0),
                child: LinearProgressIndicator(
                  value: progress.clamp(0.0, 1.0),
                  backgroundColor: Colors.grey[200],
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoAndControlsGrid(
      int soilPercent, int soilRaw, bool isPumpOn) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 3,
      crossAxisSpacing: 16,
      mainAxisSpacing: 16,
      childAspectRatio: 1.2,
      children: [
        _buildSensorCard('Soil Moisture', '$soilPercent%', 'Calibrated',
            Icons.water_drop, Colors.blue),
        _buildSensorCard('Raw Soil Reading', '$soilRaw', 'Sensor Value',
            Icons.analytics, Colors.purple),
        _buildPumpControlCard(isPumpOn),
      ],
    );
  }

  Widget _buildPumpControlCard(bool isOn) {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Water Pump',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Flexible(
                    child: Text('OFF',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12))),
                Switch.adaptive(
                  value: isOn,
                  onChanged: _setPumpStatus,
                  activeColor: _primaryColor,
                ),
                const Flexible(
                    child: Text('ON',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 12))),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartCard() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Soil Moisture Monitor',
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: Colors.green,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Colors.green.withOpacity(0.5),
                            blurRadius: 8,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    ValueListenableBuilder<int>(
                      valueListenable: _currentMoisture,
                      builder: (context, moisture, child) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.blue.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '$moisture%',
                            style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Colors.blue),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 280,
              child: ValueListenableBuilder<List<FlSpot>>(
                valueListenable: _soilMoistureData,
                builder: (context, data, child) {
                  if (data.isEmpty) {
                    return const Center(child: Text('Waiting for data...'));
                  }

                  final lastX = data.last.x;
                  double minX = 0;
                  double maxX = 60;

                  if (lastX > 60) {
                    minX = lastX - 60;
                    maxX = lastX;
                  } else {
                    maxX = 60;
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Recording for ${lastX.toInt()} seconds',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8, top: 8),
                          child: LineChart(
                            LineChartData(
                              clipData: const FlClipData.all(),
                              gridData: FlGridData(
                                show: true,
                                drawVerticalLine: true,
                                horizontalInterval: 20,
                                verticalInterval: 10,
                                getDrawingHorizontalLine: (value) {
                                  return FlLine(
                                    color: Colors.grey.withOpacity(0.2),
                                    strokeWidth: 1,
                                  );
                                },
                                getDrawingVerticalLine: (value) {
                                  return FlLine(
                                    color: Colors.grey.withOpacity(0.2),
                                    strokeWidth: 1,
                                  );
                                },
                              ),
                              titlesData: FlTitlesData(
                                show: true,
                                rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                bottomTitles: AxisTitles(
                                  axisNameWidget: const Text(
                                    'Time (seconds ago)',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    reservedSize: 30,
                                    interval: 10,
                                    getTitlesWidget: (value, meta) {
                                      final relativeTime =
                                          (lastX - value).toInt();
                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(top: 8.0),
                                        child: Text(
                                          relativeTime >= 0
                                              ? '-$relativeTime'
                                              : value.toInt().toString(),
                                          style: const TextStyle(fontSize: 10),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                leftTitles: AxisTitles(
                                  axisNameWidget: const Text(
                                    'Moisture %',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    interval: 20,
                                    reservedSize: 40,
                                    getTitlesWidget: (value, meta) {
                                      return Text(
                                        '${value.toInt()}%',
                                        style: const TextStyle(fontSize: 10),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              borderData: FlBorderData(
                                show: true,
                                border: Border.all(
                                    color: Colors.grey.withOpacity(0.5),
                                    width: 1),
                              ),
                              minX: minX,
                              maxX: maxX,
                              minY: 0,
                              maxY: 100,
                              lineBarsData: [
                                LineChartBarData(
                                  spots: data,
                                  isCurved: true,
                                  curveSmoothness: 0.3,
                                  color: Colors.blue,
                                  barWidth: 2.5,
                                  isStrokeCapRound: true,
                                  dotData: const FlDotData(
                                    show: false,
                                  ),
                                  belowBarData: BarAreaData(
                                    show: true,
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.blue.withOpacity(0.3),
                                        Colors.blue.withOpacity(0.05),
                                      ],
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                    ),
                                  ),
                                ),
                              ],
                              lineTouchData: LineTouchData(
                                enabled: true,
                                touchTooltipData: LineTouchTooltipData(
                                  getTooltipItems: (touchedSpots) {
                                    return touchedSpots.map((spot) {
                                      final time = spot.x.toInt();
                                      final moisture = spot.y.toInt();
                                      return LineTooltipItem(
                                        '$moisture% at ${time}s',
                                        const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold),
                                      );
                                    }).toList();
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _buildLegendItem('Soil Moisture %', Colors.blue),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPumpStatusChart() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Pump On-Time Monitor',
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                ValueListenableBuilder<bool>(
                  valueListenable: _isPumpOn,
                  builder: (context, isPumpOn, child) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: isPumpOn
                            ? Colors.green.withOpacity(0.1)
                            : Colors.grey.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        isPumpOn ? 'ON' : 'OFF',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isPumpOn ? Colors.green : Colors.grey,
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 200,
              child: ValueListenableBuilder<List<FlSpot>>(
                valueListenable: _pumpStatusData,
                builder: (context, data, child) {
                  if (data.isEmpty) {
                    return const Center(child: Text('Waiting for data...'));
                  }

                  final lastX = data.last.x;
                  double minX = 0;
                  double maxX = 60;

                  if (lastX > 60) {
                    minX = lastX - 60;
                    maxX = lastX;
                  } else {
                    maxX = 60;
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tracking for ${lastX.toInt()} seconds',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(
                              right: 8, top: 8, bottom: 8),
                          child: LineChart(
                            LineChartData(
                              clipData: const FlClipData.all(),
                              gridData: FlGridData(
                                show: true,
                                drawVerticalLine: true,
                                horizontalInterval: 0.5,
                                verticalInterval: 10,
                                getDrawingHorizontalLine: (value) {
                                  return FlLine(
                                    color: Colors.grey.withOpacity(0.2),
                                    strokeWidth: 1,
                                  );
                                },
                                getDrawingVerticalLine: (value) {
                                  return FlLine(
                                    color: Colors.grey.withOpacity(0.2),
                                    strokeWidth: 1,
                                  );
                                },
                              ),
                              titlesData: FlTitlesData(
                                show: true,
                                rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                bottomTitles: AxisTitles(
                                  axisNameWidget: const Text(
                                    'Time (seconds ago)',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    reservedSize: 30,
                                    interval: 10,
                                    getTitlesWidget: (value, meta) {
                                      final relativeTime =
                                          (lastX - value).toInt();
                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(top: 8.0),
                                        child: Text(
                                          relativeTime >= 0
                                              ? '-$relativeTime'
                                              : value.toInt().toString(),
                                          style: const TextStyle(fontSize: 10),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                leftTitles: AxisTitles(
                                  axisNameWidget: const Text(
                                    'Status',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    interval: 1,
                                    reservedSize: 40,
                                    getTitlesWidget: (value, meta) {
                                      if (value == 0) {
                                        return const Text('OFF',
                                            style: TextStyle(fontSize: 10));
                                      } else if (value == 1) {
                                        return const Text('ON',
                                            style: TextStyle(fontSize: 10));
                                      }
                                      return const SizedBox();
                                    },
                                  ),
                                ),
                              ),
                              borderData: FlBorderData(
                                show: true,
                                border: Border.all(
                                    color: Colors.grey.withOpacity(0.5),
                                    width: 1),
                              ),
                              minX: minX,
                              maxX: maxX,
                              minY: -0.1,
                              maxY: 1.1,
                              lineBarsData: [
                                LineChartBarData(
                                  spots: data,
                                  isCurved: false,
                                  color: Colors.green,
                                  barWidth: 3,
                                  isStrokeCapRound: false,
                                  isStepLineChart: true,
                                  dotData: const FlDotData(
                                    show: false,
                                  ),
                                  belowBarData: BarAreaData(
                                    show: true,
                                    color: Colors.green.withOpacity(0.2),
                                  ),
                                ),
                              ],
                              lineTouchData: LineTouchData(
                                enabled: true,
                                touchTooltipData: LineTouchTooltipData(
                                  getTooltipItems: (touchedSpots) {
                                    return touchedSpots.map((spot) {
                                      final time = spot.x.toInt();
                                      final status = spot.y == 1 ? 'ON' : 'OFF';
                                      return LineTooltipItem(
                                        'Pump $status at ${time}s',
                                        const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold),
                                      );
                                    }).toList();
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _buildLegendItem('Pump Status', Colors.green),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildElectricityConsumptionCard() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: ValueListenableBuilder<double>(
          valueListenable: _totalPumpOnTimeSeconds,
          builder: (context, runtime, child) {
            // Calculate energy consumed in kWh
            final energyConsumedKWh = (runtime / 3600) * (_pumpWattage / 1000);
            // Calculate cost in rupees
            final totalCost = energyConsumedKWh * _electricityRatePerKWh;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Electricity Consumption & Cost',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: _buildConsumptionMetric(
                        'Total Runtime',
                        '${(runtime / 60).toStringAsFixed(1)} min',
                        Icons.timer,
                        Colors.blue,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildConsumptionMetric(
                        'Energy Used',
                        '${energyConsumedKWh.toStringAsFixed(3)} kWh',
                        Icons.bolt,
                        Colors.orange,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _buildConsumptionMetric(
                        'Total Cost',
                        '₹${totalCost.toStringAsFixed(2)}',
                        Icons.currency_rupee,
                        Colors.green,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _buildConsumptionMetric(
                        'Rate',
                        '₹$_electricityRatePerKWh/kWh',
                        Icons.info_outline,
                        Colors.purple,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.lightbulb_outline,
                          size: 20, color: Colors.grey[700]),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Pump: ${_pumpWattage.toInt()}W (${(_pumpWattage / 1000).toStringAsFixed(2)} kW)',
                          style:
                              TextStyle(fontSize: 12, color: Colors.grey[700]),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildConsumptionMetric(
    String label,
    String value,
    IconData icon,
    Color color,
  ) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey[700],
                    fontWeight: FontWeight.w500,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEnergyConsumptionGraph() {
    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Energy & Cost Trends',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 250,
              child: ValueListenableBuilder<List<FlSpot>>(
                valueListenable: _energyConsumptionData,
                builder: (context, energyData, child) {
                  if (energyData.isEmpty) {
                    return const Center(child: Text('Waiting for data...'));
                  }

                  final lastX = energyData.last.x;
                  double minX = 0;
                  double maxX = 60;

                  if (lastX > 60) {
                    minX = lastX - 60;
                    maxX = lastX;
                  } else {
                    maxX = 60;
                  }

                  // Get max values for Y axis
                  final maxEnergy = energyData
                      .map((e) => e.y)
                      .reduce((a, b) => a > b ? a : b);
                  final maxCost = _costData.value.isNotEmpty
                      ? _costData.value
                          .map((e) => e.y)
                          .reduce((a, b) => a > b ? a : b)
                      : 0.0;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tracking for ${lastX.toInt()} seconds',
                        style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8, top: 8),
                          child: LineChart(
                            LineChartData(
                              clipData: const FlClipData.all(),
                              gridData: FlGridData(
                                show: true,
                                drawVerticalLine: true,
                                horizontalInterval:
                                    (maxEnergy > 0 ? maxEnergy / 5 : 0.001),
                                verticalInterval: 10,
                                getDrawingHorizontalLine: (value) {
                                  return FlLine(
                                    color: Colors.grey.withOpacity(0.2),
                                    strokeWidth: 1,
                                  );
                                },
                                getDrawingVerticalLine: (value) {
                                  return FlLine(
                                    color: Colors.grey.withOpacity(0.2),
                                    strokeWidth: 1,
                                  );
                                },
                              ),
                              titlesData: FlTitlesData(
                                show: true,
                                rightTitles: AxisTitles(
                                  axisNameWidget: const Text(
                                    'Cost (₹)',
                                    style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    reservedSize: 45,
                                    getTitlesWidget: (value, meta) {
                                      return Text(
                                        '₹${value.toStringAsFixed(2)}',
                                        style: const TextStyle(
                                            fontSize: 9, color: Colors.green),
                                      );
                                    },
                                  ),
                                ),
                                topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                bottomTitles: AxisTitles(
                                  axisNameWidget: const Text(
                                    'Time (seconds ago)',
                                    style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    reservedSize: 30,
                                    interval: 10,
                                    getTitlesWidget: (value, meta) {
                                      final relativeTime =
                                          (lastX - value).toInt();
                                      return Padding(
                                        padding:
                                            const EdgeInsets.only(top: 8.0),
                                        child: Text(
                                          relativeTime >= 0
                                              ? '-$relativeTime'
                                              : value.toInt().toString(),
                                          style: const TextStyle(fontSize: 10),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                leftTitles: AxisTitles(
                                  axisNameWidget: const Text(
                                    'Energy (kWh)',
                                    style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold),
                                  ),
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    reservedSize: 50,
                                    getTitlesWidget: (value, meta) {
                                      return Text(
                                        value.toStringAsFixed(3),
                                        style: const TextStyle(
                                            fontSize: 9, color: Colors.orange),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              borderData: FlBorderData(
                                show: true,
                                border: Border.all(
                                    color: Colors.grey.withOpacity(0.5),
                                    width: 1),
                              ),
                              minX: minX,
                              maxX: maxX,
                              minY: 0,
                              maxY: maxEnergy > 0 ? maxEnergy * 1.1 : 0.001,
                              lineBarsData: [
                                // Energy consumption line (Orange)
                                LineChartBarData(
                                  spots: energyData,
                                  isCurved: true,
                                  curveSmoothness: 0.3,
                                  color: Colors.orange,
                                  barWidth: 2.5,
                                  isStrokeCapRound: true,
                                  dotData: const FlDotData(show: false),
                                  belowBarData: BarAreaData(
                                    show: true,
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.orange.withOpacity(0.3),
                                        Colors.orange.withOpacity(0.05),
                                      ],
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                    ),
                                  ),
                                ),
                                // Cost line (Green) - scaled to fit on same axis
                                if (_costData.value.isNotEmpty)
                                  LineChartBarData(
                                    spots: _costData.value.map((spot) {
                                      // Scale cost to energy range for visualization
                                      final scaledY =
                                          maxEnergy > 0 && maxCost > 0
                                              ? (spot.y / maxCost) * maxEnergy
                                              : spot.y;
                                      return FlSpot(spot.x, scaledY);
                                    }).toList(),
                                    isCurved: true,
                                    curveSmoothness: 0.3,
                                    color: Colors.green,
                                    barWidth: 2.5,
                                    isStrokeCapRound: true,
                                    dotData: const FlDotData(show: false),
                                  ),
                              ],
                              lineTouchData: LineTouchData(
                                enabled: true,
                                touchTooltipData: LineTouchTooltipData(
                                  getTooltipItems: (touchedSpots) {
                                    return touchedSpots.map((spot) {
                                      final time = spot.x.toInt();
                                      if (spot.barIndex == 0) {
                                        return LineTooltipItem(
                                          'Energy: ${spot.y.toStringAsFixed(3)} kWh at ${time}s',
                                          const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold),
                                        );
                                      } else {
                                        // Get actual cost value
                                        final actualCost = _costData.value
                                            .firstWhere(
                                              (e) => e.x == spot.x,
                                              orElse: () => FlSpot(spot.x, 0),
                                            )
                                            .y;
                                        return LineTooltipItem(
                                          'Cost: ₹${actualCost.toStringAsFixed(2)} at ${time}s',
                                          const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold),
                                        );
                                      }
                                    }).toList();
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _buildLegendItem('Energy (kWh)', Colors.orange),
                          const SizedBox(width: 20),
                          _buildLegendItem('Cost (₹)', Colors.green),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLegendItem(String label, Color color) {
    return Row(
      children: [
        Container(
          width: 20,
          height: 3,
          color: color,
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: Colors.grey[700]),
        ),
      ],
    );
  }

  Widget _buildDebugLogCard() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Card(
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Debug Logs',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black,
              ),
            ),
            const SizedBox(height: 16),
            Container(
              height: 150,
              decoration: BoxDecoration(
                color: isDark ? Colors.grey[900] : Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: isDark ? Colors.grey[700]! : Colors.grey[300]!,
                  width: 1,
                ),
              ),
              child: ValueListenableBuilder<List<String>>(
                valueListenable: _debugLogs,
                builder: (context, logs, child) {
                  return ListView.builder(
                    reverse: true,
                    itemCount: logs.length,
                    itemBuilder: (context, index) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8.0, vertical: 4.0),
                        child: Text(
                          logs[index],
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: isDark ? Colors.green[300] : Colors.black87,
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _handleData(Map<String, dynamic> dataMap) {
    final int soilPercent = dataMap['soil_percent'] as int? ?? 0;
    final int soilRaw = dataMap['soil_raw'] as int? ?? 0;
    final String pumpStatus = dataMap['pump'] as String? ?? 'OFF';

    // Only update if data has changed
    if (soilPercent == _lastSoilPercent &&
        soilRaw == _lastSoilRaw &&
        pumpStatus == _lastPumpStatus) {
      return;
    }

    _lastSoilPercent = soilPercent;
    _lastSoilRaw = soilRaw;
    _lastPumpStatus = pumpStatus;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;

      // Update chart data without full rebuild
      final now = DateTime.now();
      final x = now.difference(_startTime!).inSeconds.toDouble();

      // Update soil moisture data
      final newData = List<FlSpot>.from(_soilMoistureData.value);
      newData.add(FlSpot(x, soilPercent.toDouble()));
      _soilMoistureData.value = newData;
      _currentMoisture.value = soilPercent;

      // Update pump status data (1 for ON, 0 for OFF)
      final isPumpCurrentlyOn = pumpStatus.toUpperCase() == 'ON';
      final pumpData = List<FlSpot>.from(_pumpStatusData.value);
      pumpData.add(FlSpot(x, isPumpCurrentlyOn ? 1.0 : 0.0));
      _pumpStatusData.value = pumpData;

      // Calculate total pump on-time and energy
      if (isPumpCurrentlyOn && !_isPumpOn.value) {
        // Pump just turned ON - start the continuous update timer
        _pumpOnStartTime = now;
        _startRuntimeUpdateTimer();
      } else if (isPumpCurrentlyOn && _pumpOnStartTime != null) {
        // Pump is still ON, calculate runtime
        final runtimeSeconds =
            now.difference(_pumpOnStartTime!).inSeconds.toDouble();
        _totalPumpOnTimeSeconds.value = runtimeSeconds;
      } else if (!isPumpCurrentlyOn && _isPumpOn.value) {
        // Pump just turned OFF, stop the timer and finalize the runtime
        _runtimeUpdateTimer?.cancel();
        if (_pumpOnStartTime != null) {
          final runtimeSeconds =
              now.difference(_pumpOnStartTime!).inSeconds.toDouble();
          _totalPumpOnTimeSeconds.value = runtimeSeconds;
        }
      }

      // Calculate and store energy consumption and cost
      final energyKWh =
          (_totalPumpOnTimeSeconds.value / 3600) * (_pumpWattage / 1000);
      final cost = energyKWh * _electricityRatePerKWh;

      final energyData = List<FlSpot>.from(_energyConsumptionData.value);
      energyData.add(FlSpot(x, energyKWh));
      _energyConsumptionData.value = energyData;

      final costDataList = List<FlSpot>.from(_costData.value);
      costDataList.add(FlSpot(x, cost));
      _costData.value = costDataList;

      _isPumpOn.value = isPumpCurrentlyOn;

      // No setState needed - ValueNotifiers handle updates automatically
    });
  }

  Future<void> _checkAndControlPump(
      int soilPercent, bool currentPumpStatus) async {
    try {
      // If soil moisture is too low and pump is OFF, turn it ON
      if (soilPercent < _soilMoistureThreshold && !currentPumpStatus) {
        _log(
            'Auto-Irrigation: Soil moisture ($soilPercent%) below threshold ($_soilMoistureThreshold%). Turning pump ON.');
        await _databaseRef.update({'pump': 'ON'});
      }
      // If soil moisture is sufficient and pump is ON, turn it OFF
      else if (soilPercent >= _soilMoistureSafeLevel && currentPumpStatus) {
        _log(
            'Auto-Irrigation: Soil moisture ($soilPercent%) reached safe level ($_soilMoistureSafeLevel%). Turning pump OFF.');
        await _databaseRef.update({'pump': 'OFF'});
      }
    } catch (e) {
      _log('Auto-Irrigation Error: $e');
    }
  }

  void _startRuntimeUpdateTimer() {
    // Cancel any existing timer
    _runtimeUpdateTimer?.cancel();

    // Create a timer that updates every second while pump is ON
    _runtimeUpdateTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || !_isPumpOn.value || _pumpOnStartTime == null) {
        timer.cancel();
        return;
      }

      // Calculate current runtime
      final now = DateTime.now();
      final runtimeSeconds =
          now.difference(_pumpOnStartTime!).inSeconds.toDouble();
      _totalPumpOnTimeSeconds.value = runtimeSeconds;

      // Calculate energy and cost
      final x = now.difference(_startTime!).inSeconds.toDouble();
      final energyKWh = (runtimeSeconds / 3600) * (_pumpWattage / 1000);
      final cost = energyKWh * _electricityRatePerKWh;

      // Update energy data
      final energyData = List<FlSpot>.from(_energyConsumptionData.value);
      energyData.add(FlSpot(x, energyKWh));
      _energyConsumptionData.value = energyData;

      // Update cost data
      final costDataList = List<FlSpot>.from(_costData.value);
      costDataList.add(FlSpot(x, cost));
      _costData.value = costDataList;

      // No setState needed - ValueNotifiers handle updates automatically
    });
  }

  void _log(String message) {
    final logMessage = '[${DateTime.now().toIso8601String()}] $message';
    debugPrint(logMessage);
    // Update logs without setState to avoid full UI rebuild
    if (mounted) {
      final newLogs = List<String>.from(_debugLogs.value);
      newLogs.insert(0, logMessage);
      if (newLogs.length > 100) {
        newLogs.removeLast();
      }
      _debugLogs.value = newLogs;
    }
  }
}
