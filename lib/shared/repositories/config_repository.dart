import '../models/device_config.dart';

abstract class ConfigRepository {
  Stream<DeviceConfig> watchConfig(String deviceId);
  Future<void> updateConfig(String deviceId, DeviceConfig config);
}
