# Rider 测试 App 1.1.0（构建 2）

[Android arm64 release APK](ICXL-RTemp-1.1.0-arm64-release.apk) 已覆盖安装到三星 SM-G9910（Android 15），包名为 `com.icxl.icxl_rtemp_companion`。使用工程既有的 Android Debug 签名，包本身关闭了调试标记。此包供直接安装测试。

使用 Flutter 3.38.5，在 App 目录执行 `flutter build apk --release --target-platform android-arm64 --no-pub` 生成。可在本目录执行 `shasum -a 256 -c SHA256SUMS` 校验归档的安装包。通用 debug APK 保留在构建机，本次未将其纳入 Git，其 SHA-256 为 `67711d121710d0817348ccc0a331c87f9ed22e534100171ba15d4c6e663a6c0e`。

本版本已通过 Flutter 静态检查、11 项测试和 iOS arm64 模拟器编译。三星手机已确认安装版本和架构。与 Rider 实机的 BLE 联调及 DURA 心率转发尚待验证。

[扫描页预览](scan.png) · [设备页演示预览](device-demo.png) · [App 使用说明](../../flutter/icxl_rtemp_companion/README.md)
