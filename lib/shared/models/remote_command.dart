import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'model_utils.dart';

enum CommandStatus { pending, received, completed, expired, failed }

enum CommandType {
  findMyCane,
  reboot,
  syncConfig,
  guardianAcknowledged,
  guardianResponding,
  emergencyResolved,
  unknown;

  String get firestoreValue {
    switch (this) {
      case CommandType.findMyCane:
        return 'FIND_MY_CANE';
      case CommandType.reboot:
        return 'REBOOT';
      case CommandType.syncConfig:
        return 'SYNC_CONFIG';
      case CommandType.guardianAcknowledged:
        return 'GUARDIAN_ACKNOWLEDGED';
      case CommandType.guardianResponding:
        return 'GUARDIAN_RESPONDING';
      case CommandType.emergencyResolved:
        return 'EMERGENCY_RESOLVED';
      case CommandType.unknown:
        return 'UNKNOWN';
    }
  }
}

class RemoteCommand {
  final String commandId;
  final String deviceId;
  final CommandType type;
  final Map<String, dynamic> parameters;
  final CommandStatus status;
  final DateTime createdAt;
  final DateTime expiresAt;
  final DateTime? acknowledgedAt;

  const RemoteCommand({
    required this.commandId,
    required this.deviceId,
    required this.type,
    this.parameters = const {},
    this.status = CommandStatus.pending,
    required this.createdAt,
    required this.expiresAt,
    this.acknowledgedAt,
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);
  bool get isPending => status == CommandStatus.pending;

  RemoteCommand copyWith({
    String? commandId,
    String? deviceId,
    CommandType? type,
    Map<String, dynamic>? parameters,
    CommandStatus? status,
    DateTime? createdAt,
    DateTime? expiresAt,
    DateTime? acknowledgedAt,
    bool clearAcknowledgedAt = false,
  }) {
    return RemoteCommand(
      commandId: commandId ?? this.commandId,
      deviceId: deviceId ?? this.deviceId,
      type: type ?? this.type,
      parameters: parameters ?? this.parameters,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      expiresAt: expiresAt ?? this.expiresAt,
      acknowledgedAt: clearAcknowledgedAt
          ? null
          : (acknowledgedAt ?? this.acknowledgedAt),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'commandId': commandId,
      'deviceId': deviceId,
      'type': type.firestoreValue,
      'parameters': parameters,
      'status': status.name.toUpperCase(),
      'createdAt': Timestamp.fromDate(createdAt),
      'expiresAt': Timestamp.fromDate(expiresAt),
      'acknowledgedAt': acknowledgedAt != null
          ? Timestamp.fromDate(acknowledgedAt!)
          : null,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RemoteCommand &&
        other.commandId == commandId &&
        other.deviceId == deviceId &&
        other.type == type &&
        mapEquals(other.parameters, parameters) &&
        other.status == status &&
        other.createdAt == createdAt &&
        other.expiresAt == expiresAt &&
        other.acknowledgedAt == acknowledgedAt;
  }

  @override
  int get hashCode => Object.hash(
        commandId,
        deviceId,
        type,
        Object.hashAllUnordered(
          parameters.entries.map((e) => Object.hash(e.key, e.value)),
        ),
        status,
        createdAt,
        expiresAt,
        acknowledgedAt,
      );

  factory RemoteCommand.fromMap(Map<String, dynamic> map, {String? id}) {
    CommandType parseType(String? val) {
      switch (val?.trim().toUpperCase()) {
        case 'FIND_MY_CANE':
        case 'FINDMYCANE':
          return CommandType.findMyCane;
        case 'GUARDIAN_ACKNOWLEDGED':
        case 'GUARDIANACKNOWLEDGED':
          return CommandType.guardianAcknowledged;
        case 'GUARDIAN_RESPONDING':
        case 'GUARDIANRESPONDING':
          return CommandType.guardianResponding;
        case 'EMERGENCY_RESOLVED':
        case 'EMERGENCYRESOLVED':
          return CommandType.emergencyResolved;
        case 'SYNC_CONFIG':
        case 'SYNCCONFIG':
          return CommandType.syncConfig;
        case 'REBOOT':
          return CommandType.reboot;
        default:
          return CommandType.unknown;
      }
    }

    CommandStatus parseStatus(String? val) {
      switch (val?.trim().toUpperCase()) {
        case 'RECEIVED':
          return CommandStatus.received;
        case 'COMPLETED':
          return CommandStatus.completed;
        case 'EXPIRED':
          return CommandStatus.expired;
        case 'FAILED':
          return CommandStatus.failed;
        default:
          return CommandStatus.pending;
      }
    }

    return RemoteCommand(
      commandId: tryParseModelString(id) ??
          tryParseModelString(map['commandId']) ??
          'cmd_unknown',
      deviceId: tryParseModelString(map['deviceId']) ?? 'DRISHTI_101',
      type: parseType(tryParseModelString(map['type'])),
      parameters: parseModelStringMap(map['parameters']),
      status: parseStatus(tryParseModelString(map['status'])),
      createdAt: parseModelTimestamp(map['createdAt']),
      expiresAt: parseModelTimestamp(map['expiresAt']),
      acknowledgedAt: parseNullableModelTimestamp(map['acknowledgedAt']),
    );
  }
}
