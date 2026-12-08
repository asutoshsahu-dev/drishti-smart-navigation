import '../models/device_state.dart';
import '../models/remote_command.dart';

abstract class DeviceRepository {
  Stream<DeviceState> watchDevice(String deviceId);
  Future<DeviceState> getDevice(String deviceId);
  Future<void> updateDeviceStatus(
    String deviceId,
    DeviceConnectionStatus status,
  );

  Stream<List<RemoteCommand>> watchCommands(String deviceId);
  Future<RemoteCommand> sendCommand(String deviceId, RemoteCommand command);
  Future<void> updateCommandStatus(
    String deviceId,
    String commandId,
    CommandStatus status,
  );
}
