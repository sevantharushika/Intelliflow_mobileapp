import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_database/firebase_database.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

class GraphScreen extends StatefulWidget {
  final String deviceId;
  final String ward;
  final String bed;

  const GraphScreen({
    super.key,
    required this.deviceId,
    required this.ward,
    required this.bed,
  });

  @override
  State<GraphScreen> createState() => _GraphScreenState();
}

class _GraphScreenState extends State<GraphScreen> {
  static const int _maximumSamples = 60;
  static const Duration _offlineTimeout =
      Duration(seconds: 15);

  late final DatabaseReference _liveDataReference;

  StreamSubscription<DatabaseEvent>? _liveDataSubscription;
  Timer? _connectionTimer;

  final List<_GraphSample> _samples = <_GraphSample>[];

  DateTime? _lastFirebaseEventReceived;

  bool _loading = true;
  bool _deviceOnline = false;
  String? _errorMessage;

  double _currentFlowRate = 0;
  double _currentVoltage = 0;
  int _currentDrops = 0;
  bool _sessionRunning = false;

  @override
  void initState() {
    super.initState();

    _liveDataReference = FirebaseDatabase.instance.ref(
      'liveData/${widget.deviceId}',
    );

    _listenToLiveData();

    _connectionTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        _updateOnlineState();
      },
    );
  }

  void _listenToLiveData() {
    debugPrint(
      'Graph listening to: '
      'liveData/${widget.deviceId}',
    );

    _liveDataSubscription =
        _liveDataReference.onValue.listen(
      _handleFirebaseEvent,
      onError: (Object error) {
        debugPrint(
          'Graph Firebase error: $error',
        );

        if (!mounted) {
          return;
        }

        setState(() {
          _loading = false;
          _deviceOnline = false;
          _errorMessage = error.toString();
        });
      },
    );
  }

  void _handleFirebaseEvent(DatabaseEvent event) {
    if (!mounted) {
      return;
    }

    final Object? rawValue = event.snapshot.value;

    debugPrint(
      'Graph update ${widget.deviceId}: $rawValue',
    );

    if (rawValue == null || rawValue is! Map) {
      setState(() {
        _loading = false;
        _deviceOnline = false;
        _errorMessage =
            'No live data found for ${widget.deviceId}.';
      });

      return;
    }

    final Map<String, dynamic> data =
        <String, dynamic>{};

    rawValue.forEach((
      dynamic key,
      dynamic value,
    ) {
      data[key.toString()] = value;
    });

    final double flowRate = _toDouble(
          data['flowRate'] ??
              data['rate'] ??
              data['flow_rate'] ??
              data['dropsPerMinute'],
        ) ??
        0;

    final double voltage = _toDouble(
          data['voltage'] ??
              data['batteryVoltage'] ??
              data['battery_voltage'],
        ) ??
        0;

    final int drops = _toInt(
          data['drops'] ??
              data['dropCount'] ??
              data['drop_count'],
        ) ??
        0;

    final bool running = _toBool(
      data['isRunning'] ??
          data['sessionActive'] ??
          data['running'] ??
          data['is_running'],
    );

    final DateTime timestamp =
        _toDateTime(
          data['lastSeen'] ??
              data['updatedAt'] ??
              data['heartbeat'] ??
              data['last_seen'],
        ) ??
        DateTime.now();

    final _GraphSample newSample = _GraphSample(
      timestamp: timestamp,
      flowRate: flowRate,
      voltage: voltage,
      drops: drops,
    );

    /*
     * The ESP32 can update several values using the same
     * Firebase timestamp. When that happens, replace the
     * newest point instead of creating a duplicate.
     */
    if (_samples.isNotEmpty &&
        _samples.last.timestamp
                .millisecondsSinceEpoch ==
            timestamp.millisecondsSinceEpoch) {
      _samples[_samples.length - 1] = newSample;
    } else {
      _samples.add(newSample);
    }

    if (_samples.length > _maximumSamples) {
      _samples.removeRange(
        0,
        _samples.length - _maximumSamples,
      );
    }

    _lastFirebaseEventReceived = DateTime.now();

    setState(() {
      _loading = false;
      _errorMessage = null;
      _deviceOnline = true;

      _currentFlowRate = flowRate;
      _currentVoltage = voltage;
      _currentDrops = drops;
      _sessionRunning = running;
    });
  }

  void _updateOnlineState() {
    if (!mounted) {
      return;
    }

    final DateTime? lastEvent =
        _lastFirebaseEventReceived;

    final bool online = lastEvent != null &&
        DateTime.now().difference(lastEvent) <=
            _offlineTimeout;

    if (online == _deviceOnline) {
      return;
    }

    setState(() {
      _deviceOnline = online;
    });
  }

  double? _toDouble(Object? value) {
    if (value == null) {
      return null;
    }

    if (value is num) {
      return value.toDouble();
    }

    final String text = value.toString().trim();

    final double? directValue =
        double.tryParse(text);

    if (directValue != null) {
      return directValue;
    }

    final RegExpMatch? match = RegExp(
      r'-?\d+(?:\.\d+)?',
    ).firstMatch(text);

    if (match == null) {
      return null;
    }

    return double.tryParse(
      match.group(0)!,
    );
  }

  int? _toInt(Object? value) {
    if (value == null) {
      return null;
    }

    if (value is int) {
      return value;
    }

    if (value is num) {
      return value.toInt();
    }

    final RegExpMatch? match = RegExp(
      r'-?\d+',
    ).firstMatch(
      value.toString(),
    );

    if (match == null) {
      return null;
    }

    return int.tryParse(
      match.group(0)!,
    );
  }

  bool _toBool(Object? value) {
    if (value is bool) {
      return value;
    }

    if (value is num) {
      return value != 0;
    }

    final String text =
        value?.toString().trim().toLowerCase() ??
            '';

    return text == 'true' ||
        text == '1' ||
        text == 'yes' ||
        text == 'on' ||
        text == 'running' ||
        text == 'active';
  }

  DateTime? _toDateTime(Object? value) {
    final int? timestamp = _toInt(value);

    if (timestamp == null || timestamp <= 0) {
      return null;
    }

    final int milliseconds =
        timestamp < 100000000000
            ? timestamp * 1000
            : timestamp;

    return DateTime.fromMillisecondsSinceEpoch(
      milliseconds,
    );
  }

  List<FlSpot> _createSpots(
    double Function(_GraphSample sample) valueGetter,
  ) {
    if (_samples.isEmpty) {
      return <FlSpot>[];
    }

    final DateTime firstTimestamp =
        _samples.first.timestamp;

    return _samples.map((
      _GraphSample sample,
    ) {
      final double seconds =
          sample.timestamp
                  .difference(firstTimestamp)
                  .inMilliseconds /
              1000.0;

      return FlSpot(
        seconds,
        valueGetter(sample),
      );
    }).toList();
  }

  double _maximumX(List<FlSpot> spots) {
    if (spots.isEmpty) {
      return 10;
    }

    return math.max(
      10,
      spots.last.x,
    );
  }

  double _maximumY({
    required List<FlSpot> spots,
    required double minimumMaximum,
  }) {
    if (spots.isEmpty) {
      return minimumMaximum;
    }

    double maximum = minimumMaximum;

    for (final FlSpot spot in spots) {
      maximum = math.max(
        maximum,
        spot.y,
      );
    }

    return math.max(
      minimumMaximum,
      maximum * 1.20,
    );
  }

  double _horizontalInterval(double maximumX) {
    if (maximumX <= 20) {
      return 5;
    }

    if (maximumX <= 60) {
      return 15;
    }

    if (maximumX <= 180) {
      return 30;
    }

    return 60;
  }

  String _formatGraphTime(double seconds) {
    final int totalSeconds = seconds.round();

    if (totalSeconds < 60) {
      return '${totalSeconds}s';
    }

    final int minutes = totalSeconds ~/ 60;
    final int remainingSeconds =
        totalSeconds.remainder(60);

    if (remainingSeconds == 0) {
      return '${minutes}m';
    }

    return '${minutes}m ${remainingSeconds}s';
  }

  Color _statusColor() {
    if (!_deviceOnline) {
      return const Color(0xff64748B);
    }

    if (!_sessionRunning) {
      return const Color(0xff2563EB);
    }

    if (_currentFlowRate < 10) {
      return const Color(0xffDC2626);
    }

    if (_currentFlowRate < 18) {
      return const Color(0xffEA580C);
    }

    return const Color(0xff16A34A);
  }

  String _statusText() {
    if (!_deviceOnline) {
      return 'OFFLINE';
    }

    if (!_sessionRunning) {
      return 'IDLE';
    }

    if (_currentFlowRate < 10) {
      return 'CRITICAL';
    }

    if (_currentFlowRate < 18) {
      return 'WARNING';
    }

    return 'NORMAL';
  }

  @override
  void dispose() {
    _liveDataSubscription?.cancel();
    _connectionTimer?.cancel();

    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xffF3F7FC),
      appBar: AppBar(
        titleSpacing: 8,
        title: Column(
          crossAxisAlignment:
              CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.ward} • ${widget.bed}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            Text(
              widget.deviceId,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w400,
                color: Color(0xffD9EEFF),
              ),
            ),
          ],
        ),
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                Color(0xff073763),
                Color(0xff0B5FA5),
                Color(0xff1976D2),
              ],
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(
              right: 14,
            ),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: _statusColor(),
                  borderRadius:
                      BorderRadius.circular(20),
                ),
                child: Text(
                  _statusText(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text(
              'Loading live graph data...',
              style: TextStyle(
                color: Color(0xff52667A),
              ),
            ),
          ],
        ),
      );
    }

    if (_errorMessage != null &&
        _samples.isEmpty) {
      return _buildErrorView();
    }

    return RefreshIndicator(
      onRefresh: () async {
        try {
          final DataSnapshot snapshot =
              await _liveDataReference.get();

          _handleFirebaseSnapshot(snapshot);
        } catch (error) {
          if (!mounted) {
            return;
          }

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Refresh failed: $error',
              ),
            ),
          );
        }
      },
      child: ListView(
        physics:
            const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          16,
          18,
          16,
          30,
        ),
        children: [
          _buildCurrentValues(),
          const SizedBox(height: 18),
          _buildFlowRateChart(),
          const SizedBox(height: 18),
          _buildVoltageChart(),
          const SizedBox(height: 18),
          _buildDropsChart(),
          const SizedBox(height: 14),
          Text(
            'The graph stores the latest '
            '$_maximumSamples updates while this screen '
            'is open.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xff64748B),
            ),
          ),
        ],
      ),
    );
  }

  void _handleFirebaseSnapshot(
    DataSnapshot snapshot,
  ) {
    final Object? value = snapshot.value;

    if (value == null || value is! Map) {
      return;
    }

    final Map<String, dynamic> data =
        <String, dynamic>{};

    value.forEach((
      dynamic key,
      dynamic mapValue,
    ) {
      data[key.toString()] = mapValue;
    });

    final double flowRate = _toDouble(
          data['flowRate'] ??
              data['rate'] ??
              data['flow_rate'],
        ) ??
        0;

    final double voltage = _toDouble(
          data['voltage'] ??
              data['batteryVoltage'],
        ) ??
        0;

    final int drops = _toInt(
          data['drops'] ??
              data['dropCount'],
        ) ??
        0;

    final DateTime timestamp =
        _toDateTime(
          data['lastSeen'] ??
              data['updatedAt'] ??
              data['heartbeat'],
        ) ??
        DateTime.now();

    final _GraphSample sample = _GraphSample(
      timestamp: timestamp,
      flowRate: flowRate,
      voltage: voltage,
      drops: drops,
    );

    if (_samples.isEmpty ||
        _samples.last.timestamp
                .millisecondsSinceEpoch !=
            timestamp.millisecondsSinceEpoch) {
      _samples.add(sample);
    } else {
      _samples[_samples.length - 1] = sample;
    }

    if (_samples.length > _maximumSamples) {
      _samples.removeRange(
        0,
        _samples.length - _maximumSamples,
      );
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _currentFlowRate = flowRate;
      _currentVoltage = voltage;
      _currentDrops = drops;
    });
  }

  Widget _buildErrorView() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.show_chart_rounded,
              size: 72,
              color: Color(0xffDC2626),
            ),
            const SizedBox(height: 18),
            const Text(
              'Unable to load graph',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: Color(0xff102A43),
              ),
            ),
            const SizedBox(height: 10),
            SelectableText(
              _errorMessage ??
                  'Unknown graph error',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xffB91C1C),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentValues() {
    return Row(
      children: [
        Expanded(
          child: _summaryCard(
            icon: Icons.speed_rounded,
            label: 'Flow rate',
            value:
                '${_currentFlowRate.toStringAsFixed(1)} /min',
            color: const Color(0xff1976D2),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _summaryCard(
            icon: Icons.bolt_rounded,
            label: 'Voltage',
            value:
                '${_currentVoltage.toStringAsFixed(2)} V',
            color: const Color(0xff7C3AED),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _summaryCard(
            icon: Icons.water_drop_rounded,
            label: 'Drops',
            value: '$_currentDrops',
            color: const Color(0xff0891B2),
          ),
        ),
      ],
    );
  }

  Widget _summaryCard({
    required IconData icon,
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      constraints: const BoxConstraints(
        minHeight: 108,
      ),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: color.withOpacity(0.24),
        ),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.08),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        mainAxisAlignment:
            MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            color: color,
            size: 25,
          ),
          const SizedBox(height: 7),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 10,
              color: Color(0xff64748B),
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Color(0xff102A43),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlowRateChart() {
    final List<FlSpot> spots =
        _createSpots(
      (_GraphSample sample) =>
          sample.flowRate,
    );

    return _chartContainer(
      title: 'Flow Rate',
      subtitle:
          'Live IV drops per minute',
      child: _lineChart(
        spots: spots,
        lineColor: const Color(0xff1976D2),
        fillColor: const Color(0xffDBEAFE),
        maximumY: _maximumY(
          spots: spots,
          minimumMaximum: 25,
        ),
        yInterval: 5,
        valueSuffix: '/min',
      ),
    );
  }

  Widget _buildVoltageChart() {
    final List<FlSpot> spots =
        _createSpots(
      (_GraphSample sample) =>
          sample.voltage,
    );

    return _chartContainer(
      title: 'Voltage',
      subtitle:
          'Live sensor or battery voltage',
      child: _lineChart(
        spots: spots,
        lineColor: const Color(0xff7C3AED),
        fillColor: const Color(0xffEDE9FE),
        maximumY: _maximumY(
          spots: spots,
          minimumMaximum: 5,
        ),
        yInterval: 1,
        valueSuffix: 'V',
      ),
    );
  }

  Widget _buildDropsChart() {
    final List<FlSpot> spots =
        _createSpots(
      (_GraphSample sample) =>
          sample.drops.toDouble(),
    );

    final double dropsMaximum =
        _maximumY(
      spots: spots,
      minimumMaximum: 10,
    );

    return _chartContainer(
      title: 'Drop Count',
      subtitle:
          'Cumulative detected drops',
      child: _lineChart(
        spots: spots,
        lineColor: const Color(0xff0891B2),
        fillColor: const Color(0xffCFFAFE),
        maximumY: dropsMaximum,
        yInterval: math.max(
          1,
          (dropsMaximum / 5).ceilToDouble(),
        ),
        valueSuffix: '',
      ),
    );
  }

  Widget _chartContainer({
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        15,
        16,
        15,
        14,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xffD8E4F0),
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D0F172A),
            blurRadius: 18,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment:
            CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Color(0xff102A43),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xff64748B),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 230,
            child: child,
          ),
        ],
      ),
    );
  }

  Widget _lineChart({
    required List<FlSpot> spots,
    required Color lineColor,
    required Color fillColor,
    required double maximumY,
    required double yInterval,
    required String valueSuffix,
  }) {
    if (spots.isEmpty) {
      return const Center(
        child: Text(
          'Waiting for live samples...',
          style: TextStyle(
            color: Color(0xff64748B),
          ),
        ),
      );
    }

    final double maximumX =
        _maximumX(spots);

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: maximumX,
        minY: 0,
        maxY: maximumY,
        clipData: const FlClipData.all(),
        gridData: FlGridData(
          show: true,
          drawVerticalLine: true,
          horizontalInterval: yInterval,
          verticalInterval:
              _horizontalInterval(maximumX),
          getDrawingHorizontalLine: (
            double value,
          ) {
            return const FlLine(
              color: Color(0xffE2E8F0),
              strokeWidth: 1,
            );
          },
          getDrawingVerticalLine: (
            double value,
          ) {
            return const FlLine(
              color: Color(0xffEEF2F7),
              strokeWidth: 1,
            );
          },
        ),
        borderData: FlBorderData(
          show: true,
          border: Border.all(
            color: const Color(0xffCBD5E1),
          ),
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(
            sideTitles: SideTitles(
              showTitles: false,
            ),
          ),
          rightTitles: const AxisTitles(
            sideTitles: SideTitles(
              showTitles: false,
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 42,
              interval: yInterval,
              getTitlesWidget: (
                double value,
                TitleMeta meta,
              ) {
                return SideTitleWidget(
                  meta: meta,
                  child: Text(
                    value.toStringAsFixed(
                      value % 1 == 0 ? 0 : 1,
                    ),
                    style: const TextStyle(
                      fontSize: 9,
                      color: Color(0xff64748B),
                    ),
                  ),
                );
              },
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 30,
              interval:
                  _horizontalInterval(maximumX),
              getTitlesWidget: (
                double value,
                TitleMeta meta,
              ) {
                return SideTitleWidget(
                  meta: meta,
                  space: 7,
                  child: Text(
                    _formatGraphTime(value),
                    style: const TextStyle(
                      fontSize: 9,
                      color: Color(0xff64748B),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          enabled: true,
          touchTooltipData:
              LineTouchTooltipData(
            getTooltipItems: (
              List<LineBarSpot>
                  touchedSpots,
            ) {
              return touchedSpots.map((
                LineBarSpot touchedSpot,
              ) {
                return LineTooltipItem(
                  '${touchedSpot.y.toStringAsFixed(2)}'
                  '$valueSuffix\n'
                  '${_formatGraphTime(touchedSpot.x)}',
                  const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight:
                        FontWeight.w700,
                  ),
                );
              }).toList();
            },
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: spots,
            isCurved: true,
            curveSmoothness: 0.25,
            color: lineColor,
            barWidth: 3,
            isStrokeCapRound: true,
            dotData: FlDotData(
              show: spots.length < 20,
            ),
            belowBarData: BarAreaData(
              show: true,
              color: fillColor.withOpacity(0.55),
            ),
          ),
        ],
      ),
      duration:
          const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }
}

class _GraphSample {
  final DateTime timestamp;
  final double flowRate;
  final double voltage;
  final int drops;

  const _GraphSample({
    required this.timestamp,
    required this.flowRate,
    required this.voltage,
    required this.drops,
  });
}