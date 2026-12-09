# Rider Core Temp 0.3.0 构建记录

2026-12-09，在独立的当前工作树源码副本中运行 `build.sh build`。目标为 AC6321A4、`apps/rider_core_temp/board/bd19`，使用 OrbStack x86_64 的杰理 q32s 工具链和原生 SDK。完成编译、链接和离线打包，整体返回 0。构建前确认虚拟机只有 USB 根集线器，未烧录、未 OTA。已核对版本号、主要源文件一致性和交付文件 SHA-256。

| 产物 | 用途 | 字节数 |
|---|---|---:|
| [jl_isd.fw](jl_isd.fw) | 杰理固件包 | 403,392 |
| [jl_isd.bin](jl_isd.bin) | 打包后的 Flash 镜像 | 176,128 |
| [rider-core-temp-0.3.0.ufw](rider-core-temp-0.3.0.ufw) | 升级包，本版本未测试 OTA | 403,584 |
| [app.bin](app.bin) | 应用段，不可当作整片 Flash 镜像 | 159,936 |
| [sdk.elf](sdk.elf) | 目标 ELF 及调试符号 | 2,057,276 |

[链接映射](sdk.map)的静态堆区为 42,040 字节。打包器报告需要 0x3F000（258,048）字节 Flash 布局。[构建日志](build.log)保留了 SDK 链接器对 12 个大于阈值的栈帧的警告，最大为 RCSP 的 888 字节。实机两条连接的栈水位、功耗与长期稳定性需上板测量。可在本目录执行 `shasum -a 256 -c SHA256SUMS` 复核。

已通过既有估算器与字节编码的主机回归。临时 GPIO 模拟核对了红灯连接、温度灯就绪三闪后持续熄灭、重新进入和电源按键优先级。双订阅 GATT 模拟核对了有效性条件、失效后一次 NaN、发送忙重试、订阅隔离及 Beacon 更新。这些结果不能替代实际的无线连接或人体温度对照。

[两灯及电源键](../../apps/rider_core_temp/README.md#两盏状态灯与电源键) · [协议、心率与真机验收](../../apps/rider_core_temp/docs/BLE_PROTOCOL.md#真机验收) · [模型依据和验证边界](../../doc/ICXL-CoreTemp-Ride/单M601温度算法研究与验证.md) · [上版离线包](../rider-core-temp-0.2.0/BUILD.md)
