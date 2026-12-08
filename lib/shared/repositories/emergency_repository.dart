import '../models/sos_event.dart';

abstract class EmergencyRepository {
  Stream<List<SosEvent>> watchActiveSosEvents(String deviceId);
  Stream<List<SosEvent>> watchSosHistory(String deviceId);
  Future<SosEvent> triggerSos(String deviceId, SosEvent event);
  Future<void> acknowledgeSos(
    String deviceId,
    String eventId,
    String caregiverUid,
  );
  Future<void> respondSos(String deviceId, String eventId, String responderName);
  Future<void> resolveSos(String deviceId, String eventId, String caregiverUid);
  Future<void> closeSos(String deviceId, String eventId, String closerName);
  Future<void> clearSosHistory(String deviceId);
}
