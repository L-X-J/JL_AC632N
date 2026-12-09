/// Aggregate connection / battery / key UI status.
enum ConnectionStateUi { disconnected, scanning, connecting, connected, mock }

class DeviceStatus {
  const DeviceStatus({
    this.connection = ConnectionStateUi.disconnected,
    this.deviceName,
    this.batteryPercent,
    this.firmwareVersion,
    this.rssiDbm,
    this.heartRateBpm,
    this.heartRateUsed,
    this.protocolVersion,
    this.flags,
    this.sequence,
    this.quality,
    this.sensorStatus,
    this.temperatureState,
    this.coreState,
    this.lastError,
  });

  final ConnectionStateUi connection;
  final String? deviceName;

  /// Standard Battery Service level 0–100, null if unread.
  final int? batteryPercent;

  /// Firmware Revision String from 180A/2A26, independent of the frame version.
  final String? firmwareVersion;

  /// Measured on the active connection, never copied from a scan result.
  final int? rssiDbm;
  final int? heartRateBpm;
  final bool? heartRateUsed;

  /// A missing frame is distinct from an explicit absence of fresh heart rate.
  bool? get heartRateValid => flags == null ? null : heartRateBpm != null;

  final int? protocolVersion;
  final int? flags;
  final int? sequence;
  final int? quality;
  final int? sensorStatus;
  final int? temperatureState;
  final int? coreState;

  final String? lastError;

  /// Keys are not exposed over BLE — always show placeholder.
  static const String keyPlaceholder = '未上报';

  /// Keep link measurements and identity while debug notifications are silent.
  DeviceStatus withoutLiveFrame() => DeviceStatus(
    connection: connection,
    deviceName: deviceName,
    batteryPercent: batteryPercent,
    firmwareVersion: firmwareVersion,
    rssiDbm: rssiDbm,
    protocolVersion: protocolVersion,
    lastError: lastError,
  );

  DeviceStatus copyWith({
    ConnectionStateUi? connection,
    String? deviceName,
    int? batteryPercent,
    String? firmwareVersion,
    int? rssiDbm,
    int? heartRateBpm,
    bool? heartRateUsed,
    bool clearRssi = false,
    bool clearHeartRate = false,
    int? protocolVersion,
    int? flags,
    int? sequence,
    int? quality,
    int? sensorStatus,
    int? temperatureState,
    int? coreState,
    String? lastError,
    bool clearError = false,
    bool clearBattery = false,
  }) {
    return DeviceStatus(
      connection: connection ?? this.connection,
      deviceName: deviceName ?? this.deviceName,
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      rssiDbm: clearRssi ? null : (rssiDbm ?? this.rssiDbm),
      heartRateBpm: clearHeartRate ? null : (heartRateBpm ?? this.heartRateBpm),
      heartRateUsed: heartRateUsed ?? this.heartRateUsed,
      batteryPercent: clearBattery
          ? null
          : (batteryPercent ?? this.batteryPercent),
      protocolVersion: protocolVersion ?? this.protocolVersion,
      flags: flags ?? this.flags,
      sequence: sequence ?? this.sequence,
      quality: quality ?? this.quality,
      sensorStatus: sensorStatus ?? this.sensorStatus,
      temperatureState: temperatureState ?? this.temperatureState,
      coreState: coreState ?? this.coreState,
      lastError: clearError ? null : (lastError ?? this.lastError),
    );
  }
}
