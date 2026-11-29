import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import '../../models/irrigation_models.dart';

class SoilMoistureChartCard extends StatelessWidget {
  final List<FlSpot> spots;
  final int? currentMoisture;
  final IrrigationThresholds thresholds;

  const SoilMoistureChartCard({
    super.key,
    required this.spots,
    required this.currentMoisture,
    required this.thresholds,
  });

  @override
  Widget build(BuildContext context) {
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
                const Expanded(
                  child: Text(
                    'Soil Moisture History',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    currentMoisture != null ? '$currentMoisture%' : '--%',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 240,
              child: spots.isEmpty
                  ? const Center(child: Text('Waiting for sensor readings...'))
                  : _buildLineChart(spots),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 16,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              children: [
                const _LegendItem(label: 'Soil Moisture %', color: Colors.blue),
                _LegendItem(
                  label: 'ON Threshold (${thresholds.onThreshold}%)',
                  color: Colors.orange,
                ),
                _LegendItem(
                  label: 'OFF Target (${thresholds.offThreshold}%)',
                  color: Colors.green,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLineChart(List<FlSpot> data) {
    final lastX = data.last.x;
    final minX = lastX > 60 ? lastX - 60 : 0.0;
    final maxX = lastX > 60 ? lastX : 60.0;

    return LineChart(
      LineChartData(
        clipData: const FlClipData.all(),
        minX: minX,
        maxX: maxX,
        minY: 0,
        maxY: 100,
        gridData: FlGridData(
          show: true,
          horizontalInterval: 20,
          verticalInterval: 10,
          getDrawingHorizontalLine: (_) => FlLine(
            color: Colors.grey.withValues(alpha: 0.2),
            strokeWidth: 1,
          ),
          getDrawingVerticalLine: (_) => FlLine(
            color: Colors.grey.withValues(alpha: 0.2),
            strokeWidth: 1,
          ),
        ),
        extraLinesData: ExtraLinesData(
          horizontalLines: [
            HorizontalLine(
              y: thresholds.onThreshold.toDouble(),
              color: Colors.orange.withValues(alpha: 0.7),
              strokeWidth: 1.5,
              dashArray: [5, 4],
            ),
            HorizontalLine(
              y: thresholds.offThreshold.toDouble(),
              color: Colors.green.withValues(alpha: 0.7),
              strokeWidth: 1.5,
              dashArray: [5, 4],
            ),
          ],
        ),
        titlesData: FlTitlesData(
          rightTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          topTitles:
              const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              interval: 10,
              getTitlesWidget: (value, _) {
                final rel = (lastX - value).round();
                return Text(
                  rel >= 0 ? '-${rel}s' : '${value.round()}s',
                  style: const TextStyle(fontSize: 10),
                );
              },
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              interval: 20,
              getTitlesWidget: (value, _) => Text(
                '${value.toInt()}%',
                style: const TextStyle(fontSize: 10),
              ),
            ),
          ),
        ),
        borderData: FlBorderData(
          show: true,
          border: Border.all(color: Colors.grey.withValues(alpha: 0.35)),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: data,
            isCurved: true,
            curveSmoothness: 0.25,
            color: Colors.blue,
            barWidth: 2.5,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              gradient: LinearGradient(
                colors: [
                  Colors.blue.withValues(alpha: 0.28),
                  Colors.blue.withValues(alpha: 0.04),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class EnvironmentChartCard extends StatelessWidget {
  final List<FlSpot> tempSpots;
  final List<FlSpot> humiditySpots;

  const EnvironmentChartCard({
    super.key,
    required this.tempSpots,
    required this.humiditySpots,
  });

  @override
  Widget build(BuildContext context) {
    final hasAny = tempSpots.isNotEmpty || humiditySpots.isNotEmpty;
    final lastX = tempSpots.isNotEmpty
        ? tempSpots.last.x
        : (humiditySpots.isNotEmpty ? humiditySpots.last.x : 60.0);
    final minX = lastX > 60 ? lastX - 60 : 0.0;
    final maxX = lastX > 60 ? lastX : 60.0;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Temperature & Humidity Trends',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 220,
              child: !hasAny
                  ? const Center(
                      child: Text('Waiting for DHT temperature/humidity...'),
                    )
                  : LineChart(
                      LineChartData(
                        clipData: const FlClipData.all(),
                        minX: minX,
                        maxX: maxX,
                        minY: 0,
                        maxY: 100,
                        gridData: FlGridData(
                          show: true,
                          horizontalInterval: 20,
                          verticalInterval: 10,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: Colors.grey.withValues(alpha: 0.2),
                            strokeWidth: 1,
                          ),
                          getDrawingVerticalLine: (_) => FlLine(
                            color: Colors.grey.withValues(alpha: 0.2),
                            strokeWidth: 1,
                          ),
                        ),
                        titlesData: FlTitlesData(
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 24,
                              interval: 10,
                              getTitlesWidget: (value, _) {
                                final rel = (lastX - value).round();
                                return Text(
                                  rel >= 0 ? '-${rel}s' : '${value.round()}s',
                                  style: const TextStyle(fontSize: 10),
                                );
                              },
                            ),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 38,
                              interval: 20,
                              getTitlesWidget: (value, _) => Text(
                                '${value.toInt()}',
                                style: const TextStyle(fontSize: 10),
                              ),
                            ),
                          ),
                        ),
                        borderData: FlBorderData(
                          show: true,
                          border: Border.all(
                            color: Colors.grey.withValues(alpha: 0.35),
                          ),
                        ),
                        lineBarsData: [
                          if (tempSpots.isNotEmpty)
                            LineChartBarData(
                              spots: tempSpots,
                              isCurved: true,
                              color: Colors.deepOrange,
                              barWidth: 2.4,
                              dotData: const FlDotData(show: false),
                            ),
                          if (humiditySpots.isNotEmpty)
                            LineChartBarData(
                              spots: humiditySpots,
                              isCurved: true,
                              color: Colors.teal,
                              barWidth: 2.4,
                              dotData: const FlDotData(show: false),
                            ),
                        ],
                      ),
                    ),
            ),
            const SizedBox(height: 8),
            const Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _LegendItem(
                    label: 'Temperature (°C)', color: Colors.deepOrange),
                SizedBox(width: 16),
                _LegendItem(label: 'Humidity (%)', color: Colors.teal),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class PumpStatusChartCard extends StatelessWidget {
  final List<FlSpot> spots;
  final bool isPumpOn;

  const PumpStatusChartCard({
    super.key,
    required this.spots,
    required this.isPumpOn,
  });

  @override
  Widget build(BuildContext context) {
    final lastX = spots.isNotEmpty ? spots.last.x : 60.0;
    final minX = lastX > 60 ? lastX - 60 : 0.0;
    final maxX = lastX > 60 ? lastX : 60.0;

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
                  'Pump Activity Monitor',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: (isPumpOn ? Colors.green : Colors.grey)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isPumpOn ? 'ON' : 'OFF',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isPumpOn ? Colors.green : Colors.grey,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 180,
              child: spots.isEmpty
                  ? const Center(child: Text('Waiting for pump telemetry...'))
                  : LineChart(
                      LineChartData(
                        clipData: const FlClipData.all(),
                        minX: minX,
                        maxX: maxX,
                        minY: -0.1,
                        maxY: 1.1,
                        gridData: FlGridData(
                          show: true,
                          horizontalInterval: 0.5,
                          verticalInterval: 10,
                          getDrawingHorizontalLine: (_) => FlLine(
                            color: Colors.grey.withValues(alpha: 0.2),
                            strokeWidth: 1,
                          ),
                          getDrawingVerticalLine: (_) => FlLine(
                            color: Colors.grey.withValues(alpha: 0.2),
                            strokeWidth: 1,
                          ),
                        ),
                        titlesData: FlTitlesData(
                          rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false),
                          ),
                          bottomTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 24,
                              interval: 10,
                              getTitlesWidget: (value, _) {
                                final rel = (lastX - value).round();
                                return Text(
                                  rel >= 0 ? '-${rel}s' : '${value.round()}s',
                                  style: const TextStyle(fontSize: 10),
                                );
                              },
                            ),
                          ),
                          leftTitles: AxisTitles(
                            sideTitles: SideTitles(
                              showTitles: true,
                              reservedSize: 36,
                              interval: 1,
                              getTitlesWidget: (value, _) {
                                if (value == 0) {
                                  return const Text(
                                    'OFF',
                                    style: TextStyle(fontSize: 10),
                                  );
                                }
                                if (value == 1) {
                                  return const Text(
                                    'ON',
                                    style: TextStyle(fontSize: 10),
                                  );
                                }
                                return const SizedBox.shrink();
                              },
                            ),
                          ),
                        ),
                        borderData: FlBorderData(
                          show: true,
                          border: Border.all(
                            color: Colors.grey.withValues(alpha: 0.35),
                          ),
                        ),
                        lineBarsData: [
                          LineChartBarData(
                            spots: spots,
                            isCurved: false,
                            isStepLineChart: true,
                            color: Colors.green,
                            barWidth: 2.8,
                            dotData: const FlDotData(show: false),
                            belowBarData: BarAreaData(
                              show: true,
                              color: Colors.green.withValues(alpha: 0.18),
                            ),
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

class _LegendItem extends StatelessWidget {
  final String label;
  final Color color;

  const _LegendItem({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 14, height: 3, color: color),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 11)),
      ],
    );
  }
}
