# Rider Core Temp 0.2.0 构建记录

2026-12-09，从当前工作树的干净源码副本构建。目标为 `apps/rider_core_temp/board/bd19`，使用 OrbStack x86_64 的杰理 q32s clang 4.0.1 编译、链接并离线打包，退出码为 0。未接入烧录器，原工作区的旧产物保持不动。请以本目录的文件为准。

| 文件 | 大小（字节） |
|---|---:|
| `app.bin` | 159,864 |
| `jl_isd.bin` | 176,128 |
| `jl_isd.fw` | 403,392 |
| `update.ufw` | 403,584 |
| `sdk.elf` | 2,061,660 |

`app.bin` 为应用段，`jl_isd.bin` 为打包器的 Flash 镜像，`jl_isd.fw` 为杰理固件包，`update.ufw` 为升级包。不要把应用段当作整片 Flash 镜像。打包日志给出的 Flash 布局需求为 0x3F000（258,048 字节）；FW/UFW 是容器，文件大小与此不同。校验可在本目录执行 `shasum -a 256 -c SHA256SUMS`。

链接映射的堆区为 41,944 字节。链接器报告 13 条超过 256 字节阈值的栈帧警告，包括温度调度函数 296 字节；明细见 [build.log](build.log) 和 [sdk.map](sdk.map)。实际两路连接的峰值堆、任务栈水位和持续收发稳定性仍需上板测量。

已运行固件 codec 与估算器主机回归；临时主机模拟核对了实际广播字节、ATT 表、双连接独立订阅与控制点确认/重试、断开与恢复、RCSP 会话隔离。Flutter 现有的 5 项帧解析测试通过。未用 nRF Connect 或 DURA/VERTIX 2S 连上本版本，也未进行 OTA 或人体参考温度验证。

[协议映射、心率接入和真机验收](../../apps/rider_core_temp/docs/BLE_PROTOCOL.md#dura-心率接入)
