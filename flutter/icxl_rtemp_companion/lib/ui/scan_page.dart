import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:icxl_rtemp_companion/ble/ble_controller.dart';
import 'package:icxl_rtemp_companion/ble/uuids.dart';
import 'package:icxl_rtemp_companion/models/device_status.dart';
import 'package:icxl_rtemp_companion/theme/app_theme.dart';
import 'package:icxl_rtemp_companion/ui/device_page.dart';
import 'package:icxl_rtemp_companion/ui/rider_header.dart';
import 'package:permission_handler/permission_handler.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key, required this.controller});
  final BleController controller;

  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  BleController get c => widget.controller;
  String? _connectingId;
  String? _notice;
  bool _scanAction = false;
  bool _showSettings = false;
  bool _deviceOpen = false;
  bool get _busy => _connectingId != null || _scanAction || _deviceOpen;

  @override
  void initState() {
    super.initState();
    c.addListener(_refresh);
  }

  void _refresh() {
    if (mounted && !_deviceOpen) setState(() {});
  }

  @override
  void dispose() {
    c.removeListener(_refresh);
    super.dispose();
  }

  // A route owns one session. Button, system Back and iOS back swipe all
  // resolve this same push, then release the connection before the next scan.
  Future<void> _showDevice() async {
    if (!mounted || _deviceOpen) return;
    setState(() => _deviceOpen = true);
    final controller = c;
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(builder: (_) => DevicePage(controller: controller)),
      );
    } finally {
      try {
        if (controller.mockMode) {
          controller.setMockMode(false);
        } else {
          await controller.disconnect();
        }
      } finally {
        if (mounted) setState(() => _deviceOpen = false);
      }
    }
  }

  Future<void> _scan() async {
    if (_busy) return;
    setState(() {
      _scanAction = true;
      _notice = null;
      _showSettings = false;
    });
    try {
      if (c.status.connection == ConnectionStateUi.scanning) {
        await c.stopScan();
      } else if (await c.ensurePermissions()) {
        if (mounted) await c.startScan();
      } else if (mounted) {
        setState(() {
          _notice = '请允许蓝牙及附近设备权限后重新扫描。';
          _showSettings = true;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _notice = '扫描未完成。请确认蓝牙已打开后重试。');
    } finally {
      if (mounted) setState(() => _scanAction = false);
    }
  }

  Future<void> _connect(ScanResult r) async {
    if (_busy) return;
    setState(() {
      _connectingId = r.device.remoteId.str;
      _notice = null;
    });
    try {
      await c.connect(r.device);
      if (mounted && c.status.connection == ConnectionStateUi.connected) {
        await _showDevice();
      }
    } catch (_) {
      if (mounted) setState(() => _notice = '连接失败，请靠近胸带后重试。');
    } finally {
      if (mounted) setState(() => _connectingId = null);
    }
  }

  Future<void> _demo() async {
    if (_busy) return;
    setState(() => _scanAction = true);
    try {
      if (c.status.connection == ConnectionStateUi.scanning) await c.stopScan();
      if (!mounted) return;
      c.setMockMode(true);
      await _showDevice();
    } finally {
      if (mounted) setState(() => _scanAction = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final scanning = c.status.connection == ConnectionStateUi.scanning;
    final results = c.scanResults;
    final message = _notice ?? c.status.lastError;
    return Scaffold(
      key: const ValueKey('scan-page'),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.sensors_rounded,
                      size: 23,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'RIDER  /  CORE TEMP',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                RiderHeader(
                  showSensor: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '设备',
                        style: theme.textTheme.headlineLarge?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '连接胸带，查看骑行中的体温与心率。',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppTokens.mint,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '附近的 ICXL-RTemp',
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    Text(
                      '${results.length} 台',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Card(
                  child: Column(
                    children: [
                      if (results.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 24, 18, 14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                scanning
                                    ? Icons.bluetooth_searching_rounded
                                    : Icons.bluetooth_rounded,
                                color: colors.primary,
                                size: 28,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                scanning ? '正在查找胸带…' : '未发现设备',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 5),
                              Text(
                                '开启胸带电源，让手机靠近传感器。',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final r in results)
                          ListTile(
                            enabled: !_busy,
                            onTap: () => _connect(r),
                            title: Text(
                              r.advertisementData.advName.isNotEmpty
                                  ? r.advertisementData.advName
                                  : (r.device.platformName.isEmpty
                                        ? kDeviceAdvertisedName
                                        : r.device.platformName),
                            ),
                            subtitle: Text('扫描信号  ${r.rssi} dBm'),
                            leading: Icon(
                              Icons.sensors_rounded,
                              color: colors.primary,
                            ),
                            trailing: _connectingId == r.device.remoteId.str
                                ? const SizedBox.square(
                                    dimension: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.chevron_right_rounded),
                          ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _busy ? null : _scan,
                            icon: Icon(
                              scanning
                                  ? Icons.stop_rounded
                                  : Icons.bluetooth_searching_rounded,
                            ),
                            label: Text(scanning ? '停止扫描' : '扫描'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (message != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    message,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.error,
                    ),
                  ),
                  if (_showSettings)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: openAppSettings,
                        child: const Text('打开设置'),
                      ),
                    ),
                ],
                const SizedBox(height: 24),
                Card(
                  child: ListTile(
                    key: const ValueKey('open-demo'),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    leading: Icon(
                      Icons.show_chart_rounded,
                      color: colors.primary,
                    ),
                    title: const Text('体验模拟设备'),
                    subtitle: const Text('无需连接，使用演示数据预览仪表'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _busy ? null : _demo,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
