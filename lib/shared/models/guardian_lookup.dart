import 'package:cloud_firestore/cloud_firestore.dart';

import 'guardian_member.dart';
import 'model_utils.dart';

/// Account summary returned when verifying another guardian's 4-digit code.
class GuardianLookupResult {
  final String uid;
  final String displayName;
  final String email;
  final String phoneNumber;
  final String guardianCode;

  const GuardianLookupResult({
    required this.uid,
    required this.displayName,
    required this.email,
    this.phoneNumber = '',
    required this.guardianCode,
  });

  GuardianLookupResult copyWith({
    String? uid,
    String? displayName,
    String? email,
    String? phoneNumber,
    String? guardianCode,
  }) {
    return GuardianLookupResult(
      uid: uid ?? this.uid,
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      guardianCode: guardianCode ?? this.guardianCode,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'displayName': displayName,
      'email': email,
      'phoneNumber': phoneNumber,
      'guardianCode': guardianCode,
      'updatedAt': FieldValue.serverTimestamp(),
    };
  }

  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'displayName': displayName,
      'email': email,
      'phoneNumber': phoneNumber,
      'guardianCode': guardianCode,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GuardianLookupResult &&
        other.uid == uid &&
        other.displayName == displayName &&
        other.email == email &&
        other.phoneNumber == phoneNumber &&
        other.guardianCode == guardianCode;
  }

  @override
  int get hashCode =>
      Object.hash(uid, displayName, email, phoneNumber, guardianCode);

  factory GuardianLookupResult.fromMap(Map<String, dynamic> map) {
    return GuardianLookupResult(
      uid: tryParseModelString(map['uid']) ?? '',
      displayName:
          tryParseModelString(map['displayName'] ?? map['name']) ?? 'Guardian',
      email: tryParseModelString(map['email']) ?? '',
      phoneNumber:
          tryParseModelString(map['phoneNumber'] ?? map['phone']) ?? '',
      guardianCode: tryParseModelString(map['guardianCode']) ?? '',
    );
  }
}

/// Real-time invite & notification record when a user is added as a guardian.
class GuardianInvite {
  final String inviteId;
  final String deviceId;
  final String targetUid;
  final String addedByUid;
  final String addedByName;
  final String relationship;
  final GuardianRole role;
  final bool accepted;
  final bool isRead;
  final DateTime createdAt;

  const GuardianInvite({
    required this.inviteId,
    required this.deviceId,
    required this.targetUid,
    required this.addedByUid,
    required this.addedByName,
    required this.relationship,
    this.role = GuardianRole.secondary,
    this.accepted = false,
    this.isRead = false,
    required this.createdAt,
  });

  GuardianInvite copyWith({
    String? inviteId,
    String? deviceId,
    String? targetUid,
    String? addedByUid,
    String? addedByName,
    String? relationship,
    GuardianRole? role,
    bool? accepted,
    bool? isRead,
    DateTime? createdAt,
  }) {
    return GuardianInvite(
      inviteId: inviteId ?? this.inviteId,
      deviceId: deviceId ?? this.deviceId,
      targetUid: targetUid ?? this.targetUid,
      addedByUid: addedByUid ?? this.addedByUid,
      addedByName: addedByName ?? this.addedByName,
      relationship: relationship ?? this.relationship,
      role: role ?? this.role,
      accepted: accepted ?? this.accepted,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'inviteId': inviteId,
      'deviceId': deviceId,
      'targetUid': targetUid,
      'addedByUid': addedByUid,
      'addedByName': addedByName,
      'relationship': relationship,
      'role': role.name,
      'accepted': accepted,
      'isRead': isRead,
      'createdAt': Timestamp.fromDate(createdAt),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GuardianInvite &&
        other.inviteId == inviteId &&
        other.deviceId == deviceId &&
        other.targetUid == targetUid &&
        other.addedByUid == addedByUid &&
        other.addedByName == addedByName &&
        other.relationship == relationship &&
        other.role == role &&
        other.accepted == accepted &&
        other.isRead == isRead &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(
        inviteId,
        deviceId,
        targetUid,
        addedByUid,
        addedByName,
        relationship,
        role,
        accepted,
        isRead,
        createdAt,
      );

  factory GuardianInvite.fromMap(Map<String, dynamic> map, {String? id}) {
    GuardianRole parseRole(String? val) {
      switch (val?.trim().toUpperCase()) {
        case 'PRIMARY':
          return GuardianRole.primary;
        case 'EMERGENCYONLY':
        case 'EMERGENCY_ONLY':
          return GuardianRole.emergencyOnly;
        default:
          return GuardianRole.secondary;
      }
    }

    return GuardianInvite(
      inviteId: tryParseModelString(id) ??
          tryParseModelString(map['inviteId']) ??
          '',
      deviceId: tryParseModelString(map['deviceId']) ?? 'DRISHTI_101',
      targetUid: tryParseModelString(map['targetUid']) ?? '',
      addedByUid: tryParseModelString(map['addedByUid']) ?? '',
      addedByName:
          tryParseModelString(map['addedByName']) ?? 'Primary Guardian',
      relationship:
          tryParseModelString(map['relationship']) ?? 'Authorized Guardian',
      role: parseRole(tryParseModelString(map['role'])),
      accepted: tryParseModelBool(map['accepted']) ?? false,
      isRead: tryParseModelBool(map['isRead']) ?? false,
      createdAt: parseModelTimestamp(map['createdAt']),
    );
  }
}
