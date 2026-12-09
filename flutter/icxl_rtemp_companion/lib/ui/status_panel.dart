import 'package:flutter/material.dart';
import 'package:icxl_rtemp_companion/models/device_status.dart';
import 'package:icxl_rtemp_companion/theme/app_theme.dart';
import 'package:icxl_rtemp_companion/ui/status_labels.dart';

class StatusPanel extends StatelessWidget {
  const StatusPanel({super.key, required this.status});
  final DeviceStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mock = status.connection == ConnectionStateUi.mock;
    final live = mock || status.connection == ConnectionStateUi.connected;
    final hasHeart =
        live && status.heartRateValid == true && status.heartRateBpm != null;
    final rssi = live && !mock ? status.rssiDbm : null;
    final heartHint = !live
        ? '连接已断开'
        : status.heartRateValid == null
        ? '等待状态上报'
        : !hasHeart
        ? '未收到有效心率'
        : status.heartRateUsed == true
        ? '已用于估算'
        : status.heartRateUsed == false
        ? '尚未用于估算'
        : '估算状态未知';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            final stack =
                box.maxWidth < 300 ||
                MediaQuery.textScalerOf(context).scale(16) > 22;
            final width = stack ? box.maxWidth : (box.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                SizedBox(
                  width: width,
                  child: _Metric(
                    icon: Icons.favorite_outline_rounded,
                    color: colors.tertiary,
                    label: '转发心率',
                    unit: 'BPM',
                    value: hasHeart ? '${status.heartRateBpm}' : '—',
                    hint: heartHint,
                  ),
                ),
                SizedBox(
                  width: width,
                  child: _Metric(
                    icon: Icons.network_cell_rounded,
                    color: colors.primary,
                    label: '蓝牙信号',
                    unit: 'dBm',
                    value: rssi?.toString() ?? '—',
                    hint: mock
                        ? '模拟模式无无线信号'
                        : !live
                        ? '连接已断开'
                        : rssi == null
                        ? '暂无连接读数'
                        : rssi >= -60
                        ? '信号强'
                        : rssi >= -75
                        ? '信号中等'
                        : '信号弱',
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _InfoRow(
                  '固件版本',
                  mock
                      ? '模拟模式'
                      : live
                      ? (status.firmwareVersion ?? '未读取')
                      : '—',
                ),
                const Divider(height: 16),
                _InfoRow(
                  '电量',
                  live && status.batteryPercent != null
                      ? '${status.batteryPercent}%'
                      : '—',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Card(
          child: ExpansionTile(
            shape: const Border(),
            collapsedShape: const Border(),
            title: Text('传感器诊断', style: theme.textTheme.titleSmall),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              _InfoRow(
                '传感器',
                StatusLabels.sensor(live ? status.sensorStatus : null),
              ),
              const SizedBox(height: 8),
              _InfoRow(
                '温度状态',
                StatusLabels.temperature(live ? status.temperatureState : null),
              ),
              const SizedBox(height: 8),
              _InfoRow(
                '核心状态',
                StatusLabels.core(live ? status.coreState : null),
              ),
              const SizedBox(height: 8),
              const _InfoRow('按键', DeviceStatus.keyPlaceholder),
            ],
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);
  final String label, value;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: theme.textTheme.titleSmall?.copyWith(
              fontFeatures: AppTokens.numbers,
            ),
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.icon,
    required this.color,
    required this.label,
    required this.unit,
    required this.value,
    required this.hint,
  });
  final IconData icon;
  final Color color;
  final String label, unit, value, hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Expanded(child: Text(label, style: theme.textTheme.titleSmall)),
              ],
            ),
            const SizedBox(height: 9),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: value,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFeatures: AppTokens.numbers,
                    ),
                  ),
                  TextSpan(text: ' $unit', style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Text(hint, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
