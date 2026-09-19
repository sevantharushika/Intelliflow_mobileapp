import 'package:flutter_test/flutter_test.dart';

import 'package:iv_drop_monitor/dashboard_screen.dart';

void main() {
  group('Intelliflow application tests', () {
    test('DeviceDetails stores device information correctly', () {
      const DeviceDetails device = DeviceDetails(
        id: 'DEVICE_001',
        ward: '01',
        bed: '01',
      );

      expect(device.id, 'DEVICE_001');
      expect(device.ward, '01');
      expect(device.bed, '01');
    });

    test('Different devices keep different IDs', () {
      const DeviceDetails firstDevice = DeviceDetails(
        id: 'DEVICE_001',
        ward: '01',
        bed: '01',
      );

      const DeviceDetails secondDevice = DeviceDetails(
        id: 'DEVICE_002',
        ward: '01',
        bed: '02',
      );

      expect(firstDevice.id, isNot(secondDevice.id));
      expect(firstDevice.bed, isNot(secondDevice.bed));
    });
  });
}