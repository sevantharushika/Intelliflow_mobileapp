import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';

import 'patient_card.dart';
import 'screens/add_device_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() =>
      _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  late final DatabaseReference _devicesReference;
  late Future<DataSnapshot> _initialDeviceLoad;

  @override
  void initState() {
    super.initState();

    _devicesReference =
        FirebaseDatabase.instance.ref('devices');

    _initialDeviceLoad = _loadDevices();
  }

  Future<DataSnapshot> _loadDevices() {
    return _devicesReference.get().timeout(
      const Duration(seconds: 12),
      onTimeout: () {
        throw TimeoutException(
          'Firebase did not respond within 12 seconds. '
          'Check your internet connection, Firebase rules, '
          'google-services.json and database configuration.',
        );
      },
    );
  }

  void _retryLoading() {
    setState(() {
      _initialDeviceLoad = _loadDevices();
    });
  }

  Future<void> _refreshDevices() async {
    try {
      await _devicesReference.get();
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Unable to refresh devices: $error',
          ),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  Future<void> _openAddDeviceScreen() async {
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (_) => const AddDeviceScreen(),
      ),
    );

    if (!mounted) {
      return;
    }

    _retryLoading();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xffF3F7FC),

      appBar: AppBar(
        toolbarHeight: 72,
        titleSpacing: 20,

        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Intelliflow',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            SizedBox(height: 2),
            Text(
              'IV Monitoring Dashboard',
              style: TextStyle(
                fontSize: 12,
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
          IconButton(
            tooltip: 'Refresh devices',
            onPressed: _retryLoading,
            icon: const Icon(
              Icons.refresh_rounded,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),

      floatingActionButton:
          FloatingActionButton.extended(
        onPressed: _openAddDeviceScreen,
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Add Device',
          style: TextStyle(
            fontWeight: FontWeight.w700,
          ),
        ),
      ),

      body: FutureBuilder<DataSnapshot>(
        future: _initialDeviceLoad,
        builder: (
          BuildContext context,
          AsyncSnapshot<DataSnapshot> initialSnapshot,
        ) {
          if (initialSnapshot.connectionState ==
              ConnectionState.waiting) {
            return const _DashboardLoadingView();
          }

          if (initialSnapshot.hasError) {
            return _DashboardErrorView(
              message: initialSnapshot.error.toString(),
              onRetry: _retryLoading,
            );
          }

          return StreamBuilder<DatabaseEvent>(
            stream: _devicesReference.onValue,
            builder: (
              BuildContext context,
              AsyncSnapshot<DatabaseEvent> streamSnapshot,
            ) {
              if (streamSnapshot.hasError) {
                return _DashboardErrorView(
                  message:
                      streamSnapshot.error.toString(),
                  onRetry: _retryLoading,
                );
              }

              /*
               * Use the real-time Firebase value when the
               * stream has received an event.
               *
               * Until then, use the value returned by
               * the initial Firebase get() request.
               */
              final Object? rawData;

              if (streamSnapshot.hasData) {
                rawData = streamSnapshot
                    .data!.snapshot.value;
              } else {
                rawData = initialSnapshot.data?.value;
              }

              final List<DeviceDetails> devices =
                  _parseDevices(rawData);

              if (devices.isEmpty) {
                return _NoDevicesView(
                  onAddDevice:
                      _openAddDeviceScreen,
                );
              }

              return RefreshIndicator(
                onRefresh: _refreshDevices,
                child: ListView(
                  physics:
                      const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(
                    16,
                    18,
                    16,
                    100,
                  ),
                  children: [
                    _DashboardHeader(
                      deviceCount: devices.length,
                    ),

                    const SizedBox(height: 18),

                    ...devices.map(
                      (DeviceDetails device) {
                        return Padding(
                          padding:
                              const EdgeInsets.only(
                            bottom: 16,
                          ),
                          child: PatientCard(
                            key: ValueKey<String>(
                              device.id,
                            ),
                            deviceId: device.id,
                            ward: _formatLabel(
                              prefix: 'Ward',
                              value: device.ward,
                            ),
                            bed: _formatLabel(
                              prefix: 'Bed',
                              value: device.bed,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  List<DeviceDetails> _parseDevices(
    Object? rawData,
  ) {
    if (rawData is! Map) {
      return <DeviceDetails>[];
    }

    final List<DeviceDetails> devices =
        <DeviceDetails>[];

    rawData.forEach((
      dynamic rawKey,
      dynamic rawValue,
    ) {
      if (rawValue is! Map) {
        return;
      }

      final String deviceId =
          rawKey.toString().trim();

      if (deviceId.isEmpty) {
        return;
      }

      final Map<String, dynamic> deviceData =
          <String, dynamic>{};

      rawValue.forEach((
        dynamic key,
        dynamic value,
      ) {
        deviceData[key.toString()] = value;
      });

      final String ward =
          deviceData['ward']
                  ?.toString()
                  .trim() ??
              'Unknown';

      final String bed =
          deviceData['bed']
                  ?.toString()
                  .trim() ??
              'Unknown';

      devices.add(
        DeviceDetails(
          id: deviceId,
          ward: ward.isEmpty ? 'Unknown' : ward,
          bed: bed.isEmpty ? 'Unknown' : bed,
        ),
      );
    });

    devices.sort(
      (
        DeviceDetails first,
        DeviceDetails second,
      ) {
        return first.id.compareTo(second.id);
      },
    );

    return devices;
  }

  String _formatLabel({
    required String prefix,
    required String value,
  }) {
    final String cleanedValue = value.trim();

    if (cleanedValue.isEmpty) {
      return '$prefix Unknown';
    }

    if (cleanedValue
        .toLowerCase()
        .startsWith(prefix.toLowerCase())) {
      return cleanedValue;
    }

    return '$prefix $cleanedValue';
  }
}

class DeviceDetails {
  final String id;
  final String ward;
  final String bed;

  const DeviceDetails({
    required this.id,
    required this.ward,
    required this.bed,
  });
}

class _DashboardHeader extends StatelessWidget {
  final int deviceCount;

  const _DashboardHeader({
    required this.deviceCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xffEAF4FF),
            Color(0xffF7FBFF),
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: const Color(0xffC9E2F8),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: const Color(0xff0B5FA5),
              borderRadius: BorderRadius.circular(17),
            ),
            child: const Icon(
              Icons.monitor_heart_rounded,
              color: Colors.white,
              size: 29,
            ),
          ),

          const SizedBox(width: 14),

          Expanded(
            child: Column(
              crossAxisAlignment:
                  CrossAxisAlignment.start,
              children: [
                const Text(
                  'Patient Monitoring',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: Color(0xff102A43),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$deviceCount registered '
                  '${deviceCount == 1 ? 'device' : 'devices'}',
                  style: const TextStyle(
                    color: Color(0xff52667A),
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
              color: const Color(0xffDCFCE7),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.circle,
                  size: 9,
                  color: Color(0xff16A34A),
                ),
                SizedBox(width: 6),
                Text(
                  'LIVE',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xff166534),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardLoadingView
    extends StatelessWidget {
  const _DashboardLoadingView();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 38,
            height: 38,
            child: CircularProgressIndicator(
              strokeWidth: 3.5,
            ),
          ),
          SizedBox(height: 18),
          Text(
            'Loading monitoring devices...',
            style: TextStyle(
              color: Color(0xff52667A),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _DashboardErrorView
    extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _DashboardErrorView({
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(26),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 82,
              height: 82,
              decoration: BoxDecoration(
                color: const Color(0xffFEE2E2),
                borderRadius: BorderRadius.circular(26),
              ),
              child: const Icon(
                Icons.cloud_off_rounded,
                color: Color(0xffDC2626),
                size: 44,
              ),
            ),

            const SizedBox(height: 20),

            const Text(
              'Unable to load devices',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: Color(0xff102A43),
              ),
            ),

            const SizedBox(height: 10),

            SelectableText(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xffB91C1C),
                height: 1.5,
              ),
            ),

            const SizedBox(height: 22),

            FilledButton.icon(
              onPressed: onRetry,
              icon:
                  const Icon(Icons.refresh_rounded),
              label: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoDevicesView extends StatelessWidget {
  final VoidCallback onAddDevice;

  const _NoDevicesView({
    required this.onAddDevice,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                color: const Color(0xffEAF4FF),
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Icon(
                Icons.devices_other_rounded,
                size: 47,
                color: Color(0xff1976D2),
              ),
            ),

            const SizedBox(height: 22),

            const Text(
              'No devices registered',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: Color(0xff102A43),
              ),
            ),

            const SizedBox(height: 9),

            const Text(
              'Add an IV monitoring device to start '
              'viewing live patient information.',
              textAlign: TextAlign.center,
              style: TextStyle(
                height: 1.5,
                color: Color(0xff52667A),
              ),
            ),

            const SizedBox(height: 24),

            FilledButton.icon(
              onPressed: onAddDevice,
              icon: const Icon(Icons.add_rounded),
              label: const Text(
                'Add First Device',
              ),
            ),
          ],
        ),
      ),
    );
  }
}