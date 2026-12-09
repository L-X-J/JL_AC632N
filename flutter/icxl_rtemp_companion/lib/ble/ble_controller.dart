import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:icxl_rtemp_companion/ble/frame_parser.dart';
import 'package:icxl_rtemp_companion/ble/uuids.dart';
import 'package:icxl_rtemp_companion/models/device_status.dart';
import 'package:icxl_rtemp_companion/models/temp_sample.dart';
import 'package:permission_handler/permission_handler.dart';

/// BLE + mock controller for ICXL-RTemp.
///
/// Critical connect order: **requestMtu(247) before setNotifyValue(true)**
/// so the 41-byte notify payload is not fragmented on Android.
class BleController extends ChangeNotifier {
  BleController({FrameParser parser = const FrameParser()}) : _parser = parser;

  final FrameParser _parser;

  DeviceStatus _status = const DeviceStatus();
  DeviceStatus get status => _status;

  final List<TempSample> _samples = <TempSample>[];
  List<TempSample> get samples => List.unmodifiable(_samples);

  final StreamController<TempSample> _sampleController =
      StreamController<TempSample>.broadcast();
  Stream<TempSample> get sampleStream => _sampleController.stream;

  /// Rolling chart window (last 5 minutes).
  static const Duration chartWindow = Duration(minutes: 5);
  static const int maxSamples = 1200;

  BluetoothDevice? _device;
  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<List<int>>? _notifySub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  Timer? _mockTimer;
  Timer? _telemetryTimer;
  final Stopwatch _frameAge = Stopwatch();
  Future<void> _linkCleanup = Future<void>.value();
  int _session = 0;
  int _scanId = 0;
  bool _mockMode = false;
  bool get mockMode => _mockMode;

  final List<ScanResult> _scanResults = <ScanResult>[];
  List<ScanResult> get scanResults => List.unmodifiable(_scanResults);

  Future<bool> ensurePermissions() async {
    if (kIsWeb) return false;
    if (Platform.isIOS) return (await Permission.bluetooth.request()).isGranted;
    if (!Platform.isAndroid) return false;
    // On API <= 30 the permission plugin checks legacy BLUETOOTH for both
    // groups. flutter_blue_plus requests fine location when it starts the
    // legacy scan. API >= 31 needs only Nearby Devices.
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
    ].request();
    return statuses[Permission.bluetoothScan]?.isGranted == true &&
        statuses[Permission.bluetoothConnect]?.isGranted == true;
  }

  Future<void> startScan({
    Duration timeout = const Duration(seconds: 12),
  }) async {
    if (_mockMode || _disposed) return;
    await stopScan();
    if (_mockMode || _disposed) return;
    final scan = ++_scanId;
    bool current() => !_disposed && !_mockMode && scan == _scanId;
    _scanResults.clear();
    _setStatus(
      _status.copyWith(
        connection: ConnectionStateUi.scanning,
        clearError: true,
      ),
    );

    final supported = await FlutterBluePlus.isSupported;
    if (!current()) return;
    if (!supported) {
      _setStatus(
        _status.copyWith(
          connection: ConnectionStateUi.disconnected,
          lastError: '此设备不支持蓝牙',
        ),
      );
      return;
    }

    try {
      await FlutterBluePlus.adapterState
          .where((s) => s == BluetoothAdapterState.on)
          .first
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      if (!current()) return;
      _setStatus(
        _status.copyWith(
          connection: ConnectionStateUi.disconnected,
          lastError: '请先打开蓝牙',
        ),
      );
      return;
    }

    if (!current()) return;

    _scanSub = FlutterBluePlus.onScanResults.listen(
      (results) {
        if (!current()) return;
        // Primary filter: advertised / platform name == ICXL-RTemp
        final filtered = results.where((r) {
          final name = r.advertisementData.advName.isNotEmpty
              ? r.advertisementData.advName
              : r.device.platformName;
          return name == kDeviceAdvertisedName;
        }).toList();

        _scanResults
          ..clear()
          ..addAll(filtered);
        final seen = <String>{};
        _scanResults.retainWhere((r) => seen.add(r.device.remoteId.str));
        notifyListeners();
      },
      onError: (Object e) {
        if (!current()) return;
        _setStatus(_status.copyWith(lastError: '扫描错误: $e'));
      },
    );

    try {
      await FlutterBluePlus.startScan(
        timeout: timeout,
        withNames: [kDeviceAdvertisedName],
        androidUsesFineLocation: false,
      );
    } catch (e) {
      if (!current()) return;
      final details = e.toString();
      final message = details.contains('ACCESS_FINE_LOCATION')
          ? '此 Android 版本扫描蓝牙需要定位权限，请在应用设置中允许后重试。'
          : details.contains('Location services are required')
          ? '此 Android 版本需要开启系统定位服务才能扫描附近设备。'
          : '无法开始扫描: $e';
      _setStatus(
        _status.copyWith(
          connection: ConnectionStateUi.disconnected,
          lastError: message,
        ),
      );
      return;
    }

    Future<void>.delayed(timeout, () {
      if (current() && _status.connection == ConnectionStateUi.scanning) {
        _setStatus(
          _status.copyWith(connection: ConnectionStateUi.disconnected),
        );
      }
    });
  }

  Future<void> stopScan() async {
    final scan = ++_scanId;
    final sub = _scanSub;
    _scanSub = null;
    await sub?.cancel();
    if (sub != null || _status.connection == ConnectionStateUi.scanning) {
      try {
        await FlutterBluePlus.stopScan();
      } catch (_) {}
    }
    if (!_disposed &&
        scan == _scanId &&
        _status.connection == ConnectionStateUi.scanning) {
      _setStatus(_status.copyWith(connection: ConnectionStateUi.disconnected));
    }
  }

  Future<void> connect(BluetoothDevice device) async {
    if (_mockMode || _disposed) return;
    final session = ++_session;
    bool current() => !_disposed && !_mockMode && _session == session;
    await stopScan();
    if (!current()) return;
    await _releaseLink(disconnectDevice: true);
    if (!current()) return;

    _device = device;
    _samples.clear();
    _setStatus(
      DeviceStatus(
        connection: ConnectionStateUi.connecting,
        deviceName: device.platformName.isNotEmpty
            ? device.platformName
            : kDeviceAdvertisedName,
      ),
    );
    var physicalLinkEstablished = false;
    _connSub = device.connectionState.listen((state) {
      if (current() &&
          state == BluetoothConnectionState.disconnected &&
          physicalLinkEstablished) {
        ++_session;
        unawaited(_releaseLink(disconnectDevice: false));
        _setStatus(
          DeviceStatus(
            deviceName: _status.deviceName,
            lastError: _status.connection == ConnectionStateUi.connected
                ? '设备已断开'
                : '连接失败: 设备已断开',
          ),
        );
      }
    });

    try {
      await device.connect(
        license: License.nonprofit,
        timeout: const Duration(seconds: 15),
        mtu: null,
      );
      if (!current()) return;
      physicalLinkEstablished = true;
      final services = await device.discoverServices();
      if (!current()) return;
      BluetoothCharacteristic? notifyChar;
      BluetoothCharacteristic? firmwareChar;
      BluetoothCharacteristic? batteryChar;
      for (final service in services) {
        for (final c in service.characteristics) {
          if (c.uuid == kNotifyCharacteristicUuid) notifyChar = c;
          if (service.uuid == kDeviceInformationServiceUuid &&
              c.uuid == kFirmwareRevisionUuid &&
              c.properties.read) {
            firmwareChar = c;
          }
          if (service.uuid == kBatteryServiceUuid &&
              c.uuid == kBatteryLevelUuid &&
              c.properties.read) {
            batteryChar = c;
          }
        }
      }
      if (notifyChar == null) {
        throw StateError('未找到通知特征 $kNotifyCharacteristicUuid');
      }
      // The debug frame needs ATT MTU >= 44. iOS negotiates automatically.
      if (!kIsWeb && Platform.isAndroid) {
        try {
          await device.requestMtu(247);
        } catch (e) {
          debugPrint('requestMtu(247) failed: $e');
        }
      }
      if (!current()) return;
      _notifySub = notifyChar.onValueReceived.listen((value) {
        if (current()) _onNotify(value);
      });
      await notifyChar.setNotifyValue(true);
      if (!current()) return;
      if (!device.isConnected) throw StateError('设备已断开');
      _setStatus(_status.copyWith(connection: ConnectionStateUi.connected));
      _startTelemetry(device, firmwareChar, batteryChar, session);
    } catch (e) {
      if (!current()) return;
      ++_session;
      final cleanup = _releaseLink(disconnectDevice: true);
      _setStatus(
        DeviceStatus(deviceName: _status.deviceName, lastError: '连接失败: $e'),
      );
      await cleanup;
    }
  }

  /// A delayed GATT result must never populate a subsequent connection to
  /// the same device. Skip a poll if the previous one is still in flight.
  void _startTelemetry(
    BluetoothDevice device,
    BluetoothCharacteristic? firmware,
    BluetoothCharacteristic? battery,
    int session,
  ) {
    bool current() => !_disposed && !_mockMode && _session == session;
    final elapsed = Stopwatch()..start();
    var nextMetadataReadMs = 0;
    Future<void> poll() async {
      if (!current()) return;
      final readMetadata = elapsed.elapsedMilliseconds >= nextMetadataReadMs;
      if (readMetadata) {
        nextMetadataReadMs = elapsed.elapsedMilliseconds + 60000;
      }
      if (readMetadata && firmware != null && _status.firmwareVersion == null) {
        try {
          final bytes = await firmware.read(timeout: 4);
          if (!current()) return;
          final revision = utf8
              .decode(bytes.takeWhile((b) => b != 0).toList())
              .trim();
          if (revision.isNotEmpty) {
            _setStatus(_status.copyWith(firmwareVersion: revision));
          }
        } catch (e) {
          debugPrint('Firmware revision read failed: $e');
        }
      }
      if (!current()) return;
      int? dbm;
      try {
        final reading = await device.readRssi(timeout: 3);
        // HCI RSSI 127 means unavailable.
        if (reading >= -127 && reading <= 20) dbm = reading;
      } catch (e) {
        debugPrint('RSSI read failed: $e');
      }
      if (!current()) return;
      if (dbm != _status.rssiDbm) {
        _setStatus(_status.copyWith(rssiDbm: dbm, clearRssi: dbm == null));
      }
      if (readMetadata && battery != null && current()) {
        try {
          final value = await battery.read(timeout: 4);
          if (!current()) return;
          if (value.isNotEmpty && value.first <= 100) {
            _setStatus(_status.copyWith(batteryPercent: value.first));
          }
        } catch (e) {
          debugPrint('Battery read failed: $e');
        }
      }
    }

    var busy = false;
    void tick() {
      if (!current()) return;
      // 2111 normally arrives every 200 ms. Loss of the debug stream is
      // unknown, distinct from a fresh frame reporting no incoming BPM.
      if (_frameAge.isRunning &&
          _frameAge.elapsed >= const Duration(seconds: 5)) {
        _frameAge.stop();
        _setStatus(_status.withoutLiveFrame());
      }
      if (busy) return;
      busy = true;
      unawaited(poll().whenComplete(() => busy = false));
    }

    if (!current()) return;
    _telemetryTimer = Timer.periodic(const Duration(seconds: 3), (_) => tick());
    tick();
  }

  void _onNotify(List<int> value) {
    final sample = _parser.parse(value);
    if (sample == null) return;
    _frameAge
      ..reset()
      ..start();
    _appendSample(sample);
    _setStatus(
      _status.copyWith(
        protocolVersion: sample.protocolVersion,
        flags: sample.flags,
        sequence: sample.sequence,
        quality: sample.quality,
        sensorStatus: sample.sensorStatus,
        temperatureState: sample.temperatureState,
        coreState: sample.coreState,
        heartRateBpm: sample.heartRateBpm,
        clearHeartRate: sample.heartRateBpm == null,
        heartRateUsed: sample.heartRateUsed,
      ),
    );
  }

  void _appendSample(TempSample sample) {
    _samples.add(sample);
    if (!_sampleController.isClosed) {
      _sampleController.add(sample);
    }
    final cutoff = DateTime.now().subtract(chartWindow);
    while (_samples.isNotEmpty && _samples.first.timestamp.isBefore(cutoff)) {
      _samples.removeAt(0);
    }
    while (_samples.length > maxSamples) {
      _samples.removeAt(0);
    }
  }

  Future<void> _releaseLink({required bool disconnectDevice}) {
    _frameAge.stop();
    _telemetryTimer?.cancel();
    _telemetryTimer = null;
    final notify = _notifySub;
    final conn = _connSub;
    final device = _device;
    _notifySub = null;
    _connSub = null;
    _device = null;
    if (device == null && notify == null && conn == null) return _linkCleanup;
    // Wait for the physical disconnect before reconnecting, even on a quick
    // switch through demo mode to the same peripheral.
    return _linkCleanup = _linkCleanup
        .then((_) async {
          try {
            await notify?.cancel();
            await conn?.cancel();
          } finally {
            if (disconnectDevice && device != null) {
              await device.disconnect();
            }
          }
        })
        .catchError((Object e) {
          debugPrint('Disconnect failed: $e');
        });
  }

  Future<void> disconnect({bool clearSamples = false}) async {
    ++_session;
    _stopMock();
    _mockMode = false;
    final cleanup = _releaseLink(disconnectDevice: true);
    if (clearSamples) _samples.clear();
    _setStatus(const DeviceStatus());
    await cleanup;
  }

  // ── Mock / offline demo ──────────────────────────────────────────

  void setMockMode(bool enabled) {
    if (_disposed || _mockMode == enabled) return;
    ++_session;
    _mockMode = enabled;
    if (enabled) {
      unawaited(stopScan());
      unawaited(_releaseLink(disconnectDevice: true));
      _samples.clear();
      _startMock();
    } else {
      _stopMock();
      _setStatus(const DeviceStatus());
      _samples.clear();
    }
  }

  void _startMock() {
    _stopMock();
    _setStatus(
      const DeviceStatus(
        connection: ConnectionStateUi.mock,
        deviceName: 'ICXL-RTemp (Mock)',
        batteryPercent: 87,
      ),
    );
    final rng = Random(42);
    var t = 0.0;
    _mockTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      t += 0.2;
      // Sine-ish physiology around body temperature.
      final core = 36.6 + 0.3 * sin(t / 20) + rng.nextDouble() * 0.04;
      final skin = core - 0.8 + 0.15 * sin(t / 8) + rng.nextDouble() * 0.05;
      final raw = skin + 0.2 * sin(t / 3) + (rng.nextDouble() - 0.5) * 0.15;

      // Occasionally inject 0x7FFF gaps (~2%).
      final gap = rng.nextDouble() < 0.02;
      final missingSensor = gap && rng.nextBool();
      final missingSkin = gap && rng.nextBool();
      final frame = FrameParser.buildMockFrame(
        protocolVersion: 2,
        flags:
            0x20 |
            (missingSensor ? 0 : 0x01) |
            (missingSkin ? 0 : 0x06) |
            (gap ? 0 : 0x18),
        heartRateBpm: (132 + 12 * sin(t / 13)).round(),
        heartRateUsed: !gap,
        quality: 3,
        sensorStatus: 0,
        temperatureState: 3,
        coreState: gap ? 1 : 2,
        sequence: t.floor(),
        sensorRawC: raw,
        skinFilteredC: skin,
        coreC: core,
        invalidateSensor: missingSensor,
        invalidateSkin: missingSkin,
        invalidateCore: gap,
      );
      _onNotify(frame);
    });
  }

  void _stopMock() {
    _mockTimer?.cancel();
    _mockTimer = null;
  }

  void clearSamples() {
    _samples.clear();
    if (!_disposed) notifyListeners();
  }

  bool _disposed = false;

  void _setStatus(DeviceStatus s) {
    _status = s;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopMock();
    ++_session;
    unawaited(_releaseLink(disconnectDevice: true));
    unawaited(stopScan());
    if (!_sampleController.isClosed) {
      _sampleController.close();
    }
    super.dispose();
  }
}
