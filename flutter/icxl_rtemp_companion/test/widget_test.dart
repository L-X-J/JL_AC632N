import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:icxl_rtemp_companion/ble/ble_controller.dart';
import 'package:icxl_rtemp_companion/theme/app_theme.dart';
import 'package:icxl_rtemp_companion/ui/scan_page.dart';
import 'package:icxl_rtemp_companion/ui/status_labels.dart';
import 'package:icxl_rtemp_companion/ui/status_panel.dart';
import 'package:icxl_rtemp_companion/models/device_status.dart';

// Model the two events of a manual physical disconnect: the link listener
// notifies immediately, then the plugin's disconnect Future completes later.
class _TestLink extends BleController {
  bool connected = false;
  int disconnects = 0;

  @override
  DeviceStatus get status => DeviceStatus(
    connection: connected
        ? ConnectionStateUi.connected
        : ConnectionStateUi.disconnected,
    deviceName: 'Rider test',
  );
  @override
  List<ScanResult> get scanResults => [
    ScanResult(
      device: BluetoothDevice.fromId('11:22:33:44:55:66'),
      advertisementData: AdvertisementData(
        advName: 'Rider test',
        txPowerLevel: null,
        appearance: null,
        connectable: true,
        manufacturerData: {},
        serviceData: {},
        serviceUuids: [],
      ),
      rssi: -61,
      timeStamp: DateTime(2026),
    ),
  ];
  @override
  Future<void> connect(BluetoothDevice device) async {
    connected = true;
    notifyListeners();
  }

  @override
  Future<void> disconnect({bool clearSamples = false}) async {
    disconnects++;
    connected = false;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 30));
  }
}

void main() {
  testWidgets(
    'disconnect and system back each leave the scan route available',
    (tester) async {
      final controller = BleController();
      final navigator = GlobalKey<NavigatorState>();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: buildAppTheme(Brightness.light),
          home: ScanPage(controller: controller),
        ),
      );

      final demo = find.byKey(const ValueKey('open-demo'));
      final leave = find.byKey(const ValueKey('disconnect-device'));
      await tester.pumpAndSettle();
      for (final useBack in [false, true]) {
        await tester.ensureVisible(demo);
        await tester.tap(demo);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        expect(find.byKey(const ValueKey('device-page')), findsOneWidget);
        if (useBack) {
          await tester.binding.handlePopRoute();
        } else {
          await tester.tap(leave);
        }
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 450));
        await tester.pumpAndSettle();
        expect(controller.mockMode, isFalse);
        expect(find.byKey(const ValueKey('scan-page')), findsOneWidget);
        expect(navigator.currentState!.canPop(), isFalse);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets('manual disconnect handles the link event and completion once', (
    tester,
  ) async {
    final controller = _TestLink();
    addTearDown(controller.dispose);
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: ScanPage(controller: controller),
      ),
    );
    final entry = find.text('Rider test');
    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pumpAndSettle();
    final leave = find.byKey(const ValueKey('disconnect-device'));
    expect(leave, findsOneWidget);
    await tester.tap(leave);
    await tester.pumpAndSettle();
    expect(controller.disconnects, 1);
    expect(find.byKey(const ValueKey('scan-page')), findsOneWidget);
    expect(navigator.currentState!.canPop(), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'device diagnostics show received values and independent HR use',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(Brightness.light),
          home: Scaffold(
            body: StatusPanel(
              status: const DeviceStatus(
                connection: ConnectionStateUi.connected,
                deviceName: 'ICXL-RTemp',
                batteryPercent: 80,
                firmwareVersion: '0.3.0',
                flags: 0x20,
                heartRateBpm: 148,
                heartRateUsed: false,
                rssiDbm: -63,
                sensorStatus: 0,
                temperatureState: 3,
                coreState: 2,
              ),
            ),
          ),
        ),
      );

      expect(find.text('0.3.0'), findsOneWidget);
      expect(find.text('148 BPM', findRichText: true), findsOneWidget);
      expect(find.text('尚未用于估算'), findsOneWidget);
      expect(find.text('-63 dBm', findRichText: true), findsOneWidget);
      expect(find.text('80%'), findsOneWidget);
      await tester.tap(find.text('传感器诊断'));
      await tester.pumpAndSettle();
      expect(find.text('可信皮温'), findsOneWidget);
      expect(find.text('就绪'), findsOneWidget);
    },
  );

  test('StatusLabels maps known firmware codes', () {
    expect(StatusLabels.sensor(0), '正常');
    expect(StatusLabels.sensor(4), '未佩戴');
    expect(StatusLabels.temperature(3), '可信皮温');
    expect(StatusLabels.core(2), '就绪');
    expect(StatusLabels.sensor(99), '状态99');
    expect(StatusLabels.sensor(null), '—');
  });
}
