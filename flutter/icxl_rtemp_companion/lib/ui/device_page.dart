import 'package:flutter/material.dart';
import 'package:icxl_rtemp_companion/ble/ble_controller.dart';
import 'package:icxl_rtemp_companion/export/csv_exporter.dart';
import 'package:icxl_rtemp_companion/models/device_status.dart';
import 'package:icxl_rtemp_companion/theme/app_theme.dart';
import 'package:icxl_rtemp_companion/ui/rider_header.dart';
import 'package:icxl_rtemp_companion/ui/status_panel.dart';
import 'package:icxl_rtemp_companion/ui/temp_chart.dart';

class DevicePage extends StatefulWidget {
  const DevicePage({super.key, required this.controller});
  final BleController controller;
  @override
  State<DevicePage> createState() => _DevicePageState();
}

class _DevicePageState extends State<DevicePage> {
  final _exporter = CsvExporter();
  bool _exporting = false;
  bool _leaving = false;

  void _leave() {
    if (_leaving ||
        ModalRoute.of(context)?.isCurrent != true ||
        !Navigator.of(context).canPop()) {
      return;
    }
    _leaving = true;
    Navigator.of(context).pop();
  }

  Future<void> _export() async {
    if (_exporting || widget.controller.samples.isEmpty) return;
    setState(() => _exporting = true);
    try {
      await _exporter.exportAndShare(widget.controller.samples);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('导出失败，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final st = c.status;
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final mock = st.connection == ConnectionStateUi.mock;
        final live = st.connection == ConnectionStateUi.connected || mock;
        final samples = c.samples;
        final latest = live && st.flags != null && samples.isNotEmpty
            ? samples.last
            : null;
        return Scaffold(
          key: const ValueKey('device-page'),
          appBar: AppBar(
            automaticallyImplyLeading: false,
            title: Text(
              st.deviceName ?? 'ICXL-RTemp',
              overflow: TextOverflow.ellipsis,
            ),
            actions: [
              TextButton.icon(
                key: const ValueKey('disconnect-device'),
                onPressed: _leave,
                icon: Icon(
                  live ? Icons.link_off_rounded : Icons.arrow_back_rounded,
                  size: 18,
                ),
                label: Text(
                  mock
                      ? '退出模拟'
                      : live
                      ? '断开'
                      : '返回设备',
                ),
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 660),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                  children: [
                    if (!live)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          '设备已断开。下方曲线保留本次记录，返回设备页可重新连接。',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.error,
                          ),
                        ),
                      ),
                    RiderHeader(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.thermostat_rounded,
                                color: AppTokens.coral,
                                size: 19,
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  '核心温度估算',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              Text(
                                mock
                                    ? '模拟数据'
                                    : live
                                    ? st.flags == null
                                          ? '等待上报'
                                          : '已连接'
                                    : '已断开',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: AppTokens.mint,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: latest?.core?.toStringAsFixed(2) ?? '—',
                                  style: const TextStyle(
                                    fontSize: 42,
                                    height: 1.1,
                                    letterSpacing: -1.6,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: AppTokens.numbers,
                                  ),
                                ),
                                const TextSpan(
                                  text: '  °C',
                                  style: TextStyle(fontSize: 18),
                                ),
                              ],
                            ),
                            style: const TextStyle(color: Colors.white),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            '贴肤温度   ${latest?.skinFiltered?.toStringAsFixed(2) ?? '—'} °C',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppTokens.mint,
                              fontFeatures: AppTokens.numbers,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    StatusPanel(status: st),
                    const SizedBox(height: 16),
                    TempChart(samples: samples),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _exporting || samples.isEmpty ? null : _export,
                      icon: const Icon(Icons.ios_share_rounded, size: 18),
                      label: Text(_exporting ? '正在导出…' : '导出 CSV'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
