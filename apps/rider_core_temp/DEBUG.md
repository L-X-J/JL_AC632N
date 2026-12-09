# Rider CoreTemp 调试说明

本文档记录 Rider CoreTemp 固件在 AC632N 开发板上的串口调试接线、终端参数、日志格式和常见排障方法。固件构建目标为 `ac632n_rider_core_temp`。

## 1. 调试 UART

当前 UART0 配置如下：

| 项目 | 配置 |
| --- | --- |
| 芯片/板级 | AC632N / bd19 |
| 输出引脚 | `PA0`（应用为 `IO_PORTA_00`，boot 配置为 `PA00`）；排障用芯片夹 |
| 输入引脚 | 未启用（`NO_CONFIG_PORT`） |
| 终端波特率 | `115200 baud` |
| 帧格式 | 8 data bits, no parity, 1 stop bit（8N1） |
| 流控 | none |
| 电平 | 使用适配 AC632N 的 3.3 V TTL USB-UART 转接器 |

板级 `debug_uart_init()` 调用预编译 SDK 的 `uart_init()`，不是 M601 的通信接口。M601 在本固件中由 `PB7` 独占 1-Wire 总线，不能把 PB7 当作串口脚位。

Rider 的 boot/OTA 调试和应用日志统一复用 `PA0 / 115200`（排障配置，可用芯片夹夹 PA0）。应用阶段由 `TCFG_UART0_TX_PORT`、`TCFG_UART0_BAUDRATE` 配置；boot/OTA 阶段由 `CONFIG_UBOOT_DEBUG_PIN`、`CONFIG_UBOOT_DEBUG_BAUD_RATE` 生成 `isd_config.ini` 中的 `UTTX=PA00`、`UTBD=115200`。两个阶段顺序运行，不会同时驱动 PA0。SDK 公共默认值仍可能是 `PA05 / 1000000`，但 Rider 板级配置必须覆盖它。

本目标使用 `DOWNLOAD_MODEL=USB`。`CONFIG_SERIAL_BAUD_RATE`、`CONFIG_LOADER_BAUD_RATE` 等下载通信默认值不属于这根应用日志线，也不需要为了查看日志而修改。

### 烧录版本确认

当前固件版本为 `0.3.0`，唯一真相源是 `include/rider_core_temp.h` 中的 `RIDER_CORE_TEMP_FIRMWARE_VERSION`。`app_main()` 会初始化 J12 板级诊断并启动 BLE；当前 `RIDER_POWER_KEY_ENABLE=1`，穿戴板的 PA1 电源键执行两秒开机确认、运行态扫描和长按软关机。启动日志中的 Firmware Revision 直接引用该版本宏，BLE Device Information `0x2A26` 也应返回同一版本。

### 接线

```text
USB-UART RX  ->  AC632N PA0 / IO_PORTA_00
USB-UART GND ->  AC632N GND
USB-UART TX  ->  不接（固件未启用 UART0 RX）
```

不要使用 RS-232 电平转接器；确认 USB-UART 转接器支持标准 `115200` 选项，并与开发板共地。

### 波特率分频

SDK 的 UART 初始化使用 `clk_get("uart")` 返回的 24 MHz 时钟，并按以下公式计算分频寄存器：

```text
divider = ((uart_clock + baud / 2) / baud) / 4 - 1
```

对于当前 `115200` 配置：

```text
divider     = 51
actual baud = 24000000 / (4 * (51 + 1)) = 115384 baud
error       = (115384 - 115200) / 115200 = +0.16%
```

这是整数分频带来的正常误差，终端仍选择标准 `115200` 即可。修改 `TCFG_UART0_BAUDRATE` 后必须重新编译并烧录固件。

### 截图中的持续乱码

截图状态栏已经显示 `115200 8N1` 和 `ASCII`，但接收内容仍是随机汉字、方框和符号。这不是 ASCII 开关或结束符设置造成的：ASCII 只决定终端如何显示已经收到的字节，不能修正发送端和接收端的波特率。截图里的 `结束符 None` 和“显示发送数据”也只作用于主机发送方向；当前固件未启用 UART0 RX，不会改变接收结果。

旧镜像存在两种 `1000000 baud` 来源：旧应用从 `PA0` 输出，旧的 boot/OTA 默认配置从 `PA5` 输出。当前 Rider 配置已经把应用/boot 统一到 `PA0 / 115200`，因此 USB-UART 的 RX 只能接 `PA0`，不能接旧的 `PB5`/`PA5`。用 `115200` 接收任何旧的 1000000-baud 镜像都会把每一帧错误采样成截图中的乱码。

当前源码已经改为 `115200`，但源码修改不会改变板上正在运行的镜像。必须按以下顺序处理：

1. 构建 `ac632n_rider_core_temp`。
2. 将新生成的固件重新烧录到 AC632N。
3. 重新打开串口，选择 `115200 / 8N1 / no flow control / ASCII`。
4. 确认 USB-UART 的 `RX -> PA0`、`GND -> GND`；不要接旧过渡脚 `PB5` 或旧 boot 口 `PA5`，不要把 `RX` 接到 USB-UART 自己的 `TX`，也不要把 PB7 当作调试串口。

重新烧录后，boot/OTA 和应用阶段都应在同一个 `115200` 终端中可读；应用日志应出现 `[Info]`、`[SETUP]`、`[RIDER_TEMP]` 或 `[RIDER_BOARD]` 等 ASCII 标签。若仍然是随机字节，先断电重启并确认实际烧录的是本次构建产物，再检查 RX/PA0、共地和 3.3 V TTL 电平；不要通过反复切换终端字符集来排查。

## 2. ASCII 日志约束

Rider 产品日志统一使用 ASCII 文本：

- `log_info()` 的格式字符串、标签和受控的 `%s` 参数只能包含 ASCII 字符。
- 换行使用 `CR/LF`，由现有日志宏追加 `\r\n`。
- M601 scratchpad、BLE payload、广播字节等二进制数据只能调用 `put_buf()`，以十六进制 ASCII 输出；禁止使用 `printf("%s", raw_buffer)`。
- 目标 Makefile 直接编译的 C 源文件由 `tools/test_rider_core_temp_serial.py` 扫描，同时检查原始 UTF-8、`\xNN`、`\uNNNN` 和八进制转义。
- 当前 RCSP/OTA 路径由 `CONFIG_APP_OTA_ENABLE=1` 编译启用；重新构建并烧录后应确认 `AE00/AE01/AE02` 服务可发现。若启用额外 SDK 模块，应重新确认其动态字符串和缓冲区不会直接写入串口。

运行检查：

```sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest tools/test_rider_core_temp_serial.py
```

## 3. 日志内容

常用日志标签：

| 标签 | 内容 |
| --- | --- |
| `[RIDER_TEMP]` | M601 presence、转换、scratchpad、CRC、原始温度和采样状态 |
| `[RIDER_ESTIMATOR]` | Sensor/Skin/Core 三条时间线、佩戴状态、历史窗口、模型和心率使用情况 |
| `[RIDER_GATT]` | ATT 读写、CCCD、CORE/HTS 通知、广播和十六进制 payload |
| `[RIDER_BOARD_DIAG]` | J12 按键、LED 诊断和板级状态快照 |
| `[RIDER_BOARD]` | UART/板级启动和 GPIO 清理信息 |

状态快照中的关键字段：

- `ble=0/1/2`：未启动 / 广播 / 已连接。
- `sensor_seq`、`skin_seq`、`core_seq`：分别对应三条数据时间线的来源序号。
- `32767`：对应温度当前无有效值。
- `contact_samples`：可信皮温门控样本数，达到约 30 后才允许可信皮温。
- `typical`：连续 `33.5~41°C` 的典型贴肤证据计数，不会提前解锁可信皮温。
- 冷启动时观察分钟心率历史。V2 需要 10 个完整有效分钟，单次心率写入不能使 Core 就绪。
- 用调试帧 `@40` 核对已发布估算是否采用心率。`hr_valid` 只表示当前收到有效 BPM。

调试帧 `@39` 应为模型版本 2。皮温仍有 NO_DEVICE、NOT_WORN、CONTACT_SETTLING、SKIN_TRUSTED、DETACH_SUSPECTED、STALE 状态；观察 CORE 的 `READY`、有效位和数值，缺失时应读到 `0x7FFF`。

若持续出现 `status=2`，应优先核对 M601 CRC 多项式和 PB7 上拉/时序；若持续出现 `status=1`，应核对 PB7 连线、外部上拉和传感器供电；若持续出现 `status=4`，应确认传感器贴合位置并按实际佩戴曲线校准区间。

### 骑行估算排障

1. 红灯广播时慢闪；从零连接进入已连接时快闪三下后熄灭。先核对 DURA 的 `0x13` 和 `dura_forwarded`，仅有 BLE 连接不会开始骑行估算。
2. 检查 `skin_valid`。固定胸带位置的皮温可信且心率持续新鲜时，V2 才积累分钟平均心率。冷启动需 10 个有效分钟。等待、预热期间温度灯可慢闪，CRC 错误也显示同样的慢闪，可凭 `sensor_status` 区分。
3. 检查 `2101` 的 Core 字段和 `2111` 的有效位。就绪时温度灯三闪后熄灭。关闭心率输入、其所属连接断开或超过 10 秒未更新后，Core 应不可用，Skin 应继续采集。已收到有效值的 HTS 订阅方应收到一次 NaN。
4. 已就绪模型短暂断流后，若佩戴一直可信、缺口不超过 60 秒，恢复后至少要再取得完整一分钟心率才能发布；中断更久则重新预热。记录骑行会话、两端固件与参考核心温度后才可评估误差，V1 的离线系数与标定结果不适用于 V2。

典型输出仍是可复制的 ASCII 文本，例如：

```text
[Info]: [RIDER_TEMP] M601 init: port=PB7 convert_delay_ms=15 crc_check=1
[Info]: [RIDER_GATT] Rider connection: handle=0040
```

## 4. 排障顺序

### 输出乱码

1. 终端改为 `115200 / 8N1 / no flow control`。
2. 确认 USB-UART 的 `RX` 接 PA0，而不是 PB5、旧 boot 口 PA5 或 USB-UART 的 TX。
3. 确认开发板与转接器共地，并确认转接器为 3.3 V TTL 电平。
4. 修改过波特率后重新执行构建和烧录；旧固件仍可能是之前的配置。

### 完全没有输出

1. 检查 `TCFG_UART0_ENABLE` 是否为 `ENABLE_THIS_MOUDLE`。
2. 检查 `TCFG_UART0_TX_PORT` 是否为 `IO_PORTA_00`，且 `CONFIG_UBOOT_DEBUG_PIN` 为 `PA00`。
3. 不要等待 UART0 RX 回显；当前固件只启用 TX。
4. 等待 M601 初始化和 BLE 生命周期日志；J12 诊断仍可通过 IOKey1/IOKey2 触发状态输出。

### 看到十六进制行

这是 `put_buf()` 的预期结果，不是串口编码错误。它用于显示原始 scratchpad、BLE 帧和广播字节；每个字节都会被转换为 ASCII 十六进制字符。

DURA 联调时，保存 `0x2102` 的写请求、结果指示、连接句柄和单调时钟，与手表、码表显示的心率对齐。双连接顺序、超时和恢复的通过条件见[DURA 心率接入、协议映射与真机验收](docs/BLE_PROTOCOL.md#dura-心率接入)。

## 5. 构建与硬件验证

在仓库根目录执行：

```sh
make ac632n_rider_core_temp
```

烧录后按本说明连接串口，确认出现 Firmware Revision `0.3.0`、M601 初始化和 BLE 生命周期日志，并扫描到 `ICXL-RTemp`。连接调试 App 后至少连续观察 60 个 `M601 read` 序号：正常接线和稳定贴肤时 `status=0`、`crc=计算值/接收值` 应持续一致，不应再按固定周期出现 `status=2`；若仍有 CRC，记录对应 9 字节 `put_buf`、`bus_flags` 和供电波形后再判断外部上拉或硬件干扰。测试穿戴板电源键 PA1 时，按住至少 2 秒完成开机确认；运行中持续按住约 2 秒应进入关机快闪，随后执行软关机。
