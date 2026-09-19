import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'graph_screen.dart';

class PatientCard extends StatefulWidget {
  final String deviceId;
  final String ward;
  final String bed;

  const PatientCard({
    super.key,
    required this.deviceId,
    required this.ward,
    required this.bed,
  });

  @override
  State<PatientCard> createState() => _PatientCardState();
}

class _PatientCardState extends State<PatientCard>
    with WidgetsBindingObserver {
  // The ESP32 updates Firebase every 5 seconds.
  // The app marks it offline only after 20 seconds.
  static const Duration _offlineTimeout =
      Duration(seconds: 20);

  static const double _criticalFlowRate = 10.0;
  static const double _warningFlowRate = 18.0;

  StreamSubscription<DatabaseEvent>? _deviceSubscription;

  Timer? _displayTimer;

  late DatabaseReference _deviceReference;

  // Local time when the newest Firebase event reached the app.
  DateTime? _lastFirebaseEventReceivedAt;

  // Timer duration confirmed by Firebase:
  // lastSeen - startTime.
  Duration _confirmedElapsed = Duration.zero;

  Duration _elapsed = Duration.zero;

  int? _sessionStartMilliseconds;
  int? _lastSeenMilliseconds;

  bool _hasReceivedData = false;
  bool _deviceOnline = false;
  bool _sessionRunning = false;

  int _drops = 0;
  double _flowRate = 0.0;
  double _voltage = 0.0;

  String _status = 'Loading';
  String _alert = 'Waiting for live device data';

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _subscribeToDevice();

    _displayTimer = Timer.periodic(
      const Duration(seconds: 1),
      (_) {
        _refreshCalculatedValues();
      },
    );
  }

  @override
  void didUpdateWidget(
    covariant PatientCard oldWidget,
  ) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.deviceId != widget.deviceId) {
      _resetState();
      _subscribeToDevice();
    }
  }

  @override
  void didChangeAppLifecycleState(
    AppLifecycleState state,
  ) {
    if (state == AppLifecycleState.resumed) {
      _refreshCalculatedValues(force: true);
    }
  }

  // =====================================================
  // FIREBASE LISTENER
  // =====================================================

  void _subscribeToDevice() {
    _deviceSubscription?.cancel();

    _deviceReference = FirebaseDatabase.instance.ref(
      'liveData/${widget.deviceId}',
    );

    debugPrint(
      'Listening to liveData/${widget.deviceId}',
    );

    _deviceSubscription =
        _deviceReference.onValue.listen(
      _handleDeviceUpdate,
      onError: (Object error) {
        debugPrint(
          'Firebase listener error for '
          '${widget.deviceId}: $error',
        );

        if (!mounted) {
          return;
        }

        setState(() {
          _deviceOnline = false;
          _status = 'Offline';
          _alert = 'Unable to read device data';
        });
      },
    );
  }

  void _handleDeviceUpdate(
    DatabaseEvent event,
  ) {
    if (!mounted) {
      return;
    }

    final Object? rawValue =
        event.snapshot.value;

    debugPrint(
      'Firebase update for '
      '${widget.deviceId}: $rawValue',
    );

    if (rawValue == null || rawValue is! Map) {
      setState(() {
        _hasReceivedData = true;
        _deviceOnline = false;
        _sessionRunning = false;

        _sessionStartMilliseconds = null;
        _lastSeenMilliseconds = null;
        _lastFirebaseEventReceivedAt = null;

        _confirmedElapsed = Duration.zero;
        _elapsed = Duration.zero;

        _drops = 0;
        _flowRate = 0.0;
        _voltage = 0.0;

        _status = 'Offline';
        _alert = 'No live data available';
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

    // Supports different possible field names.
    final int newDrops = _toInt(
          data['drops'] ??
              data['dropCount'] ??
              data['drop_count'],
        ) ??
        0;

    final double newFlowRate = _toDouble(
          data['flowRate'] ??
              data['rate'] ??
              data['flow_rate'] ??
              data['dropsPerMinute'],
        ) ??
        0.0;

    final double newVoltage = _toDouble(
          data['voltage'] ??
              data['batteryVoltage'] ??
              data['battery_voltage'],
        ) ??
        0.0;

    final int? newStartTime =
        _toTimestampMilliseconds(
      data['startTime'] ??
          data['sessionStartTime'] ??
          data['start_time'],
    );

    final int? newLastSeen =
        _toTimestampMilliseconds(
      data['lastSeen'] ??
          data['updatedAt'] ??
          data['heartbeat'] ??
          data['last_seen'],
    );

    final bool? explicitRunning =
        _toNullableBool(
      data['isRunning'] ??
          data['sessionActive'] ??
          data['running'] ??
          data['is_running'],
    );

    // Respect isRunning when it exists.
    // Otherwise, infer the state from the timestamps.
    final bool newSessionRunning =
        explicitRunning ??
            (newStartTime != null &&
                newLastSeen != null);

    /*
     * A Firebase event has just reached the app.
     * Therefore, the device is online now.
     *
     * Do not compare lastSeen against the phone clock
     * to decide online/offline status.
     */
    final DateTime eventReceivedAt =
        DateTime.now();

    Duration newConfirmedElapsed =
        Duration.zero;

    /*
     * Firebase timestamps are used only for the
     * monitoring-duration calculation.
     */
    if (newSessionRunning &&
        newStartTime != null &&
        newLastSeen != null &&
        newLastSeen >= newStartTime) {
      newConfirmedElapsed = Duration(
        milliseconds:
            newLastSeen - newStartTime,
      );
    }

    final String newStatus =
        _calculateStatus(
      online: true,
      running: newSessionRunning,
      startTimeAvailable:
          newStartTime != null,
      rate: newFlowRate,
    );

    final String newAlert =
        _calculateAlert(
      online: true,
      running: newSessionRunning,
      startTimeAvailable:
          newStartTime != null,
      rate: newFlowRate,
    );

    debugPrint(
      'Device ${widget.deviceId} | '
      'drops=$newDrops | '
      'rate=$newFlowRate | '
      'voltage=$newVoltage | '
      'running=$newSessionRunning | '
      'online=true | '
      'status=$newStatus | '
      'startTime=$newStartTime | '
      'lastSeen=$newLastSeen',
    );

    setState(() {
      _hasReceivedData = true;

      _drops = newDrops;
      _flowRate = newFlowRate;
      _voltage = newVoltage;

      _sessionStartMilliseconds =
          newStartTime;

      _lastSeenMilliseconds =
          newLastSeen;

      _sessionRunning =
          newSessionRunning;

      _lastFirebaseEventReceivedAt =
          eventReceivedAt;

      _confirmedElapsed =
          newConfirmedElapsed;

      _elapsed = newConfirmedElapsed;

      _deviceOnline = true;
      _status = newStatus;
      _alert = newAlert;
    });
  }

  // =====================================================
  // TIMER AND ONLINE STATUS
  // =====================================================

  void _refreshCalculatedValues({
    bool force = false,
  }) {
    if (!mounted || !_hasReceivedData) {
      return;
    }

    final DateTime? lastEventTime =
        _lastFirebaseEventReceivedAt;

    final Duration timeSinceLastEvent;

    if (lastEventTime == null) {
      timeSinceLastEvent =
          _offlineTimeout +
              const Duration(seconds: 1);
    } else {
      timeSinceLastEvent =
          DateTime.now().difference(
        lastEventTime,
      );
    }

    final bool newOnline =
        timeSinceLastEvent <=
            _offlineTimeout;

    Duration newElapsed =
        _confirmedElapsed;

    /*
     * Continue counting locally between Firebase
     * heartbeats.
     *
     * When the next Firebase event arrives, the timer
     * is synchronized with lastSeen - startTime.
     */
    if (_sessionRunning && newOnline) {
      newElapsed =
          _confirmedElapsed +
              timeSinceLastEvent;
    }

    final String newStatus =
        _calculateStatus(
      online: newOnline,
      running: _sessionRunning,
      startTimeAvailable:
          _sessionStartMilliseconds != null,
      rate: _flowRate,
    );

    final String newAlert =
        _calculateAlert(
      online: newOnline,
      running: _sessionRunning,
      startTimeAvailable:
          _sessionStartMilliseconds != null,
      rate: _flowRate,
    );

    final bool changed =
        force ||
            newOnline != _deviceOnline ||
            newElapsed.inSeconds !=
                _elapsed.inSeconds ||
            newStatus != _status ||
            newAlert != _alert;

    if (!changed) {
      return;
    }

    setState(() {
      _deviceOnline = newOnline;
      _elapsed = newElapsed;
      _status = newStatus;
      _alert = newAlert;
    });
  }

  // =====================================================
  // WARNING STATUS
  // =====================================================

  String _calculateStatus({
    required bool online,
    required bool running,
    required bool startTimeAvailable,
    required double rate,
  }) {
    if (!online) {
      return 'Offline';
    }

    if (!running) {
      return 'Idle';
    }

    /*
     * Warning checks are performed before the timer
     * start-time check. This allows warnings to work
     * even if startTime is temporarily missing.
     */
    if (rate < _criticalFlowRate) {
      return 'Critical';
    }

    if (rate < _warningFlowRate) {
      return 'Warning';
    }

    if (!startTimeAvailable) {
      return 'Syncing';
    }

    return 'Normal';
  }

  String _calculateAlert({
    required bool online,
    required bool running,
    required bool startTimeAvailable,
    required double rate,
  }) {
    if (!online) {
      if (running) {
        return 'Device offline — timer paused';
      }

      return 'Device is currently offline';
    }

    if (!running) {
      return 'Waiting for a monitoring session';
    }

    if (rate <= 0.0) {
      return 'Critical: no IV flow detected';
    }

    if (rate < _criticalFlowRate) {
      return 'Critical: IV flow rate is too low';
    }

    if (rate < _warningFlowRate) {
      return 'Warning: IV flow rate is below normal';
    }

    if (!startTimeAvailable) {
      return 'Flow is normal — timer is synchronizing';
    }

    return 'IV flow rate is within the normal range';
  }

  // =====================================================
  // FIREBASE VALUE CONVERSION
  // =====================================================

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

    final String text =
        value.toString().trim();

    final int? directValue =
        int.tryParse(text);

    if (directValue != null) {
      return directValue;
    }

    final RegExpMatch? match = RegExp(
      r'-?\d+',
    ).firstMatch(text);

    if (match == null) {
      return null;
    }

    return int.tryParse(
      match.group(0)!,
    );
  }

  double? _toDouble(Object? value) {
    if (value == null) {
      return null;
    }

    if (value is double) {
      return value;
    }

    if (value is num) {
      return value.toDouble();
    }

    final String text =
        value.toString().trim();

    final double? directValue =
        double.tryParse(text);

    if (directValue != null) {
      return directValue;
    }

    /*
     * Also supports:
     *
     * "12.5 /min"
     * "Rate: 12.5"
     * "12.5 drops/min"
     */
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

  bool? _toNullableBool(Object? value) {
    if (value == null) {
      return null;
    }

    if (value is bool) {
      return value;
    }

    if (value is num) {
      return value != 0;
    }

    final String normalized =
        value.toString().trim().toLowerCase();

    switch (normalized) {
      case 'true':
      case '1':
      case 'yes':
      case 'on':
      case 'active':
      case 'running':
      case 'started':
        return true;

      case 'false':
      case '0':
      case 'no':
      case 'off':
      case 'idle':
      case 'stopped':
      case 'inactive':
        return false;

      default:
        return null;
    }
  }

  int? _toTimestampMilliseconds(
    Object? value,
  ) {
    final int? timestamp =
        _toInt(value);

    if (timestamp == null ||
        timestamp <= 0) {
      return null;
    }

    // Convert epoch seconds to milliseconds.
    if (timestamp < 100000000000) {
      return timestamp * 1000;
    }

    return timestamp;
  }

  // =====================================================
  // DISPLAY HELPERS
  // =====================================================

  String _formatDuration(
    Duration duration,
  ) {
    final int days = duration.inDays;

    final int hours =
        duration.inHours.remainder(24);

    final int minutes =
        duration.inMinutes.remainder(60);

    final int seconds =
        duration.inSeconds.remainder(60);

    final String clock =
        '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';

    if (days > 0) {
      return '${days}d $clock';
    }

    return clock;
  }

  _PatientCardColors _getCardColors() {
    if (!_deviceOnline) {
      return const _PatientCardColors(
        background: Color(0xffF4F6F8),
        border: Color(0xffCBD5E1),
        accent: Color(0xff64748B),
        accentLight: Color(0xffE2E8F0),
        text: Color(0xff334155),
        alertBackground: Color(0xff64748B),
      );
    }

    switch (_status) {
      case 'Critical':
        return const _PatientCardColors(
          background: Color(0xffFFF1F2),
          border: Color(0xffFDA4AF),
          accent: Color(0xffDC2626),
          accentLight: Color(0xffFEE2E2),
          text: Color(0xff7F1D1D),
          alertBackground: Color(0xffB91C1C),
        );

      case 'Warning':
        return const _PatientCardColors(
          background: Color(0xffFFF7ED),
          border: Color(0xffFDBA74),
          accent: Color(0xffEA580C),
          accentLight: Color(0xffFFEDD5),
          text: Color(0xff7C2D12),
          alertBackground: Color(0xffC2410C),
        );

      case 'Normal':
        return const _PatientCardColors(
          background: Color(0xffF0FDF4),
          border: Color(0xff86EFAC),
          accent: Color(0xff16A34A),
          accentLight: Color(0xffDCFCE7),
          text: Color(0xff14532D),
          alertBackground: Color(0xff15803D),
        );

      case 'Syncing':
        return const _PatientCardColors(
          background: Color(0xffF5F3FF),
          border: Color(0xffC4B5FD),
          accent: Color(0xff7C3AED),
          accentLight: Color(0xffEDE9FE),
          text: Color(0xff4C1D95),
          alertBackground: Color(0xff6D28D9),
        );

      case 'Idle':
      default:
        return const _PatientCardColors(
          background: Color(0xffEFF6FF),
          border: Color(0xff93C5FD),
          accent: Color(0xff2563EB),
          accentLight: Color(0xffDBEAFE),
          text: Color(0xff1E3A8A),
          alertBackground: Color(0xff1D4ED8),
        );
    }
  }

  IconData _alertIcon() {
    switch (_status) {
      case 'Normal':
        return Icons.check_circle_rounded;

      case 'Critical':
        return Icons.error_rounded;

      case 'Warning':
        return Icons.warning_amber_rounded;

      case 'Offline':
        return Icons.cloud_off_rounded;

      case 'Syncing':
        return Icons.sync_rounded;

      default:
        return Icons.info_rounded;
    }
  }

  void _resetState() {
    _hasReceivedData = false;
    _deviceOnline = false;
    _sessionRunning = false;

    _sessionStartMilliseconds = null;
    _lastSeenMilliseconds = null;
    _lastFirebaseEventReceivedAt = null;

    _confirmedElapsed = Duration.zero;
    _elapsed = Duration.zero;

    _drops = 0;
    _flowRate = 0.0;
    _voltage = 0.0;

    _status = 'Loading';
    _alert = 'Waiting for live device data';
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _deviceSubscription?.cancel();
    _displayTimer?.cancel();

    super.dispose();
  }

  // =====================================================
  // USER INTERFACE
  // =====================================================

  @override
  Widget build(BuildContext context) {
    final _PatientCardColors colors =
        _getCardColors();

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute<void>(
              builder: (_) {
                return GraphScreen(
                  deviceId: widget.deviceId,
                  ward: widget.ward,
                  bed: widget.bed,
                );
              },
            ),
          );
        },
        child: Ink(
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: colors.border,
              width: 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: colors.accent.withOpacity(0.10),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: colors.accentLight,
                        borderRadius:
                            BorderRadius.circular(17),
                      ),
                      child: Icon(
                        Icons.local_hospital_rounded,
                        color: colors.accent,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment:
                            CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.ward,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              color: colors.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.bed,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: colors.text.withOpacity(
                                0.72,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: colors.accent,
                        borderRadius:
                            BorderRadius.circular(20),
                      ),
                      child: Text(
                        _hasReceivedData
                            ? _status.toUpperCase()
                            : 'LOADING',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          letterSpacing: 0.3,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.only(left: 65),
                  child: Text(
                    'Device ID: ${widget.deviceId}',
                    style: TextStyle(
                      fontSize: 11,
                      color: colors.text.withOpacity(0.58),
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Monitoring timer
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 13,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.75),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: colors.border.withOpacity(0.75),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: colors.accentLight,
                          borderRadius:
                              BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.timer_outlined,
                          color: colors.accent,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Column(
                          crossAxisAlignment:
                              CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Monitoring Time',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight:
                                    FontWeight.w600,
                                color: colors.text.withOpacity(
                                  0.65,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _formatDuration(_elapsed),
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight:
                                    FontWeight.w800,
                                color: colors.text,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_sessionRunning &&
                          !_deviceOnline)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: colors.accentLight,
                            borderRadius:
                                BorderRadius.circular(12),
                          ),
                          child: Text(
                            'PAUSED',
                            style: TextStyle(
                              color: colors.accent,
                              fontSize: 10,
                              fontWeight:
                                  FontWeight.w800,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Live measurements
                Row(
                  children: [
                    Expanded(
                      child: _metricBox(
                        icon: Icons.water_drop_rounded,
                        label: 'Drops',
                        value: '$_drops',
                        colors: colors,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _metricBox(
                        icon: Icons.speed_rounded,
                        label: 'Flow Rate',
                        value:
                            '${_flowRate.toStringAsFixed(1)} /min',
                        colors: colors,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _metricBox(
                        icon: Icons.bolt_rounded,
                        label: 'Voltage',
                        value:
                            '${_voltage.toStringAsFixed(2)} V',
                        colors: colors,
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Warning/status banner
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: colors.alertBackground,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _alertIcon(),
                        color: Colors.white,
                        size: 21,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _alert,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white70,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _metricBox({
    required IconData icon,
    required String label,
    required String value,
    required _PatientCardColors colors,
  }) {
    return Container(
      constraints: const BoxConstraints(
        minHeight: 98,
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 11,
      ),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.75),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: colors.border.withOpacity(0.75),
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            icon,
            color: colors.accent,
            size: 23,
          ),
          const SizedBox(height: 7),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: colors.text.withOpacity(0.65),
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: colors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PatientCardColors {
  final Color background;
  final Color border;
  final Color accent;
  final Color accentLight;
  final Color text;
  final Color alertBackground;

  const _PatientCardColors({
    required this.background,
    required this.border,
    required this.accent,
    required this.accentLight,
    required this.text,
    required this.alertBackground,
  });
}