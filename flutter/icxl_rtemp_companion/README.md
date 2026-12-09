# ICXL RTemp Companion (Flutter)

BLE companion for the JL AC632N **ICXL-RTemp** core-body-temperature patch: scan/connect, parse 41-byte LE notify frames, live charts, CSV export, and offline mock mode.

**Platforms:** Android minSdk 29 · iOS 18.0+

**How to run**

```bash
cd flutter/icxl_rtemp_companion
flutter pub get && flutter run
# Offline UI: select 体验模拟设备 on the scan page
```

**UUID map:** advertise name `ICXL-RTemp`; notify `00002111-5B1E-4347-B07C-97B514DAE121` (CCCD Notify); Battery `180F` / Level `2A19`. Always match by UUID, never GATT handle ordinals. Android: `requestMtu(247)` **before** `setNotifyValue(true)`.

**CSV:** `timestamp_iso,sensor_raw,skin_filtered,core` (UTC ISO-8601; empty cell for `0x7FFF` nulls).

**Permissions:** Android 12+ Nearby Devices, Android 10–11 scan location; iOS `NSBluetoothAlwaysUsageDescription`.

**Frame layout (firmware-confirmed):** offset0 `protocol_version`, 1 `flags`, 2..5 `sequence` uint32 LE; temps 6/10/14; tail 32 `quality`, 33–35 status. Keys: UI「未上报」。

---

# ICXL-RTemp 伴侣 App（Flutter）

杰理 AC632N 核心体温贴 **ICXL-RTemp** 的 BLE 调试伴侣：扫描连接、41 字节 Notify 解析、体温曲线、CSV 导出，以及离线模拟模式。

## 运行步骤

```bash
# 本次构建使用 Flutter 3.38.5 和仓库锁定的插件版本

cd flutter/icxl_rtemp_companion
flutter pub get

# Android
flutter run

# 仅分析 / 单测
flutter analyze
flutter test
```

- **Android**：`minSdk = 29`；12 及以上使用附近设备权限，10 和 11 的 BLE 扫描使用定位权限。
- **iOS**：部署目标 **18.0**；首次扫描时会请求蓝牙权限（`NSBluetoothAlwaysUsageDescription`）。

## UUID 对照表

| 用途 | UUID | 说明 |
|------|------|------|
| 广播名 | `ICXL-RTemp` | 扫描过滤（精确匹配） |
| 温度 Notify 特征 | `00002111-5B1E-4347-B07C-97B514DAE121` | 41 字节 LE 调试快照 |
| 设备固件版本 | `180A / 2A26` | 连接后直接读设备报告的字符串，与 App 版本、调试协议版本独立 |
| Battery Service | `0000180F-0000-1000-8000-00805F9B34FB` | 标准电量服务 |
| Battery Level | `00002A19-0000-1000-8000-00805F9B34FB` | 0–100，连接后读取（并周期性刷新） |

**务必按 UUID 匹配特征，不要依赖 handle 序号。**

## 关键：MTU 247 必须在 CCCD 之前

Android 上 41 字节 Notify 可能因默认 ATT MTU 被拆包。连接流程约定：

1. `connect`（本工程显式传入 `mtu: null`，避免默认 512）
2. `discoverServices`
3. **`requestMtu(247)`**（Android；iOS 系统自行协商）
4. 再对 `0x2111` 调用 **`setNotifyValue(true)`**（写 CCCD）

顺序写在 `lib/ble/ble_controller.dart`，切勿颠倒。

## 帧格式（41 字节，小端）

| 偏移 | 字段 | 类型 | 备注 |
|------|------|------|------|
| 0 | protocol_version | uint8 | 固件确认 |
| 1 | flags | uint8 | 固件确认 |
| 2–5 | sequence | uint32 LE | 固件确认 |
| 6–7 | sensor_raw | int16 LE | 单位 0.01 °C |
| 10–11 | skin_filtered | int16 LE | 单位 0.01 °C |
| 14–15 | published_core | int16 LE | 单位 0.01 °C |
| 31 | heart_rate | uint8 | BPM。`flags & 0x20` 表示固件当前有新鲜心率，无效时不显示 BPM |
| 32 | quality | uint8 | 固件确认 |
| 33 | sensor_status | uint8 | 固件确认 |
| 34 | temperature_state | uint8 | 固件确认 |
| 35 | core_state | uint8 | 固件确认 |
| 40 | heart_rate_used | uint8 | 当前核心温度估值是否采用心率，与“已收到”分别显示 |

无效温度哨兵：**`0x7FFF`**（有符号 int16 = **32767**）→ 解析为 `null`，曲线跳过、CSV 留空。

## 设备页核对

1. 连接 Rider，核对设备页的固件版本与在 nRF Connect 中读取的 `2A26` 相同。设备未提供可读值时不能用 App 版本代填。
2. 保持连接，改变手机与 Rider 的距离。设备页约每 3 秒读取一次连接 RSSI，单位 dBm。这是手机到 Rider 的链路，不表示 DURA 或手表的信号。演示模式没有真实 RSSI 或固件版本。
3. 在 DURA 开始转发心率后，核对 App 的 BPM；预热时可以已收到心率而尚未用于已发布估值。停止转发超过固件有效期（0.3.0 默认为 10 秒），BPM 应消失。现有帧没有单独的超时原因或发送设备身份字段。若 App 整个调试流静默逾 5 秒，下一轮检查会显示等待状态上报，直至收到新帧。
4. 点击断开应返回扫描页，并能再次打开设备。用蓝牙关闭或 Rider 关机测试意外断连，不能把上一次连接的 RSSI、BPM 当成实时值。

该 App 用于蓝牙调试和记录，没有 RCSP OTA 烧录入口。

## CSV 格式

表头：

```text
timestamp_iso,sensor_raw,skin_filtered,core
```

- `timestamp_iso`：UTC ISO-8601
- 温度列：保留两位小数；哨兵/`null` 为空字段
- 导出路径：应用文档目录，并通过 `share_plus` 拉起系统分享

## 模拟模式

从扫描页进入「体验模拟设备」后：

- 每 **200 ms** 用 `FrameParser.buildMockFrame` 生成帧（约 5 Hz）
- 体温在体核附近做正弦 + 轻微噪声
- 约 2% 概率注入 `0x7FFF` 缺口，用于验证曲线断点与 CSV 空值
- 不发起真实 BLE；电量等为演示值

## 按键

按键通道当前 BLE 未上报，UI 固定显示「未上报」。状态字段布局已按固件确认写入 `FrameParser`。

## 工程结构（lib）

```text
lib/
  main.dart
  ble/
    uuids.dart
    frame_parser.dart
    ble_controller.dart
    ble_service.dart          # 兼容 re-export
  models/
    temp_sample.dart
    device_status.dart
  export/
    csv_exporter.dart
  ui/
    home_page.dart
    scan_page.dart
    status_panel.dart
    temp_chart.dart
```
