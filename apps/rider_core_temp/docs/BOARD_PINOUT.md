# Rider CoreTemp 板级脚位说明

本文记录 `apps/rider_core_temp` 在 **新生产板** 与 **旧 AC632 DevKit（J12）** 上的 GPIO 对照。量产改脚只修改 `board/bd19/board_ac632n_rider_cfg.h` 中的板级宏，不要在业务模块里写死寄存器。

BLE 协议帧布局见 [BLE_PROTOCOL.md](./BLE_PROTOCOL.md)；**本轮脚位适配不改动任何 BLE 字段、UUID 或上报路径。按键不上报 BLE。**

## 新旧脚位对照

| 功能 | 旧板（DevKit / 代码原值） | 新板（产品已定） | 板级宏 |
|---|---|---|---|
| 温感 DQ（M601 / GTM601 1-Wire） | PB7 `IO_PORTB_07` | **PB7**（保持） | `m601_1wire.c` 内 `RIDER_M601_DQ_PORT` |
| SW1 / KEY1 电源键 | PB3 `IO_PORTB_03` | **PA1** | `RIDER_BOARD_POWER_KEY_PORT` + `wk_param.port[1]` |
| KEY2 | 旧诊断 IOKey2=PB1；产品 KEY2 原无独立定义 | **禁用**（v0.0.2 的 PA2 未连接） | `RIDER_BOARD_DIAG_IOKEY2_PORT` |
| 红灯 RED | 诊断 LED1=PB6；电源灯=PB5 | **PA7**（红灯兼电源指示） | `RIDER_BOARD_DIAG_LED1_PORT` / `RIDER_BOARD_POWER_LED_PORT` |
| 蓝灯 BLUE | 诊断 LED3=PB4 | **PA8**（传感器诊断） | `RIDER_BOARD_DIAG_LED3_PORT` |
| 独立绿灯 | 诊断 LED2=PB5（与电源灯同脚） | **无**（`NO_CONFIG_PORT`，温度状态挂蓝灯） | `RIDER_BOARD_DIAG_LED2_PORT` |
| 诊断 IOKey1 | PB0 | **禁用**（与 KEY1 同脚冲突，改 `NO_CONFIG_PORT`） | `RIDER_BOARD_DIAG_IOKEY1_PORT` |
| PA0 / 调试 UART0 TX | 曾迁 PB5 | **PA0**（排障临时，芯片夹） | `TCFG_UART0_TX_PORT = IO_PORTA_00`；boot `UTTX=PA00` |
| USB DP/DN | 高阻（USB 关闭） | **不改动** | `board_ac632n_rider.c` 中 USB 清理路径 |

## 冲突与处理

| 冲突项 | 旧配置 | 处理 |
|---|---|---|
| `UART_DB_TX/RX` | PA1 / PA2 | 已改为 `NO_CONFIG_PORT`，保留 PA1 电源键，PA2 空置 |
| `TCFG_UART0_TX` | PB5（过渡） | **排障改回 PA0**（芯片夹）；量产再定是否悬空 |
| 硬件 I2C 组 `'C'` | PA7 / PA8 | 保持 `'B'`（PA9/PA10）；**禁止**改 `'C'` 抢灯脚 |
| FLASH SPI CS | PB6 | 新板未用 PB6，可保留 |
| DIAG_IOKEY1 vs KEY1 | 同为 PA1 会双驱动 | 诊断侧禁用 IOKey1；电源业务只走 `RIDER_POWER_KEY` |

## 行为摘要（新板）

- **KEY1=PA1**：承接旧 PB3 电源键路径（2 s 开机确认、运行态短按反馈、长按软关机）；唤醒源仍为 `wk_param.port[1]`。
- **红灯 PA7** 在广播时亮 500 ms、灭 500 ms。从零连接变为已连接时快闪三下后熄灭。只要仍有连接就不重播。电源键按下或长按关机时优先显示原有电源提示。
- **温度灯 PA8** 在源码中标为 BLUE，实装为绿灯时行为相同。有有效接触但等待心率或预热时慢闪；有效核心估算首次就绪时快闪三下，然后保持熄灭。退出就绪状态后才会重新触发。CRC 故障慢闪，无器件快闪，越界或未佩戴每秒短闪两下。
- **TEMP=PB7**：1-Wire 独占，与旧板一致。
- **调试串口**：TX=`PA0`（115200，boot/应用一致）；当前为排障配置，量产可再悬空。

## 烧录验证建议

1. 编译烧录 `ac632n_rider_core_temp`。
2. **KEY1**：关机态按住 ≥2 s 应开机，红灯开机提示；运行态长按 ≥2 s 红灯快闪后软关机。
3. **双灯验证**。分别触发 BLE 首次连接和温度首次就绪，确认每次以亮 100 ms、灭 100 ms 闪三下后保持熄灭。加入第二个 Central 时红灯不重播，全部断开后应恢复广播慢闪。断开心率后再恢复，温度灯应在估算重新就绪时再次提示。
4. **温感**：PB7 接 M601/GTM601，确认采样序号递增、CRC 正常。
5. **串口 / USB**：USB-TTL RX 接 **PA0**（115200）；USB DP/DN 保持关闭配置下的高阻清理。
6. **BLE**：用 Central 核对 UUID/帧长度/字段与改前一致；按键不上报。
