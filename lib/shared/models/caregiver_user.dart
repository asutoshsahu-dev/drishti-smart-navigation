import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import 'model_utils.dart';

enum CaregiverRole { primary, secondary }

enum UserRole {
  caregiver;

  static UserRole fromString(String? val) => UserRole.caregiver;

  String get displayName => 'Guardian';
}

class CaregiverUser {
  final String uid;
  final String email;
  final String displayName;
  final String? phoneNumber;
  final String guardianCode;
  final List<String> pairedDeviceIds;
  final CaregiverRole role;
  final UserRole userRole;
  final DateTime createdAt;
  final DateTime updatedAt;

  const CaregiverUser({
    required this.uid,
    required this.email,
    required this.displayName,
    this.phoneNumber,
    this.guardianCode = '',
    this.pairedDeviceIds = const [],
    this.role = CaregiverRole.primary,
    this.userRole = UserRole.caregiver,
    required this.createdAt,
    required this.updatedAt,
  });

  static String normalizeGuardianCode(String raw) =>
      raw.replaceAll(RegExp(r'[^0-9]'), '');

  static String generateRandomGuardianCode([Random? random]) {
    final rng = random ?? Random.secure();
    return (1000 + rng.nextInt(9000)).toString();
  }

  bool get isBlindUser => false;
  bool get isCaregiver => true;

  bool get hasPairedDevice => pairedDeviceIds.isNotEmpty;
  String? get primaryDeviceId =>
      pairedDeviceIds.isNotEmpty ? pairedDeviceIds.first : null;

  CaregiverUser copyWith({
    String? uid,
    String? email,
    String? displayName,
    String? phoneNumber,
    bool clearPhoneNumber = false,
    String? guardianCode,
    List<String>? pairedDeviceIds,
    CaregiverRole? role,
    UserRole? userRole,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return CaregiverUser(
      uid: uid ?? this.uid,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      phoneNumber: clearPhoneNumber ? null : (phoneNumber ?? this.phoneNumber),
      guardianCode: guardianCode ?? this.guardianCode,
      pairedDeviceIds: pairedDeviceIds ?? this.pairedDeviceIds,
      role: role ?? this.role,
      userRole: userRole ?? this.userRole,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'uid': uid,
      'email': email,
      'displayName': displayName,
      'phoneNumber': phoneNumber,
      'guardianCode': guardianCode,
      'pairedDeviceIds': pairedDeviceIds,
      'role': role.name.toUpperCase(),
      'userRole': userRole.name.toUpperCase(),
      'createdAt': Timestamp.fromDate(createdAt),
      'updatedAt': Timestamp.fromDate(updatedAt),
    };
  }

  Map<String, dynamic> toJson() {
    return {
      'uid': uid,
      'email': email,
      'displayName': displayName,
      'phoneNumber': phoneNumber,
      'guardianCode': guardianCode,
      'pairedDeviceIds': pairedDeviceIds,
      'role': role.name.toUpperCase(),
      'userRole': userRole.name.toUpperCase(),
      'createdAt': createdAt.toIso8601String(),
      'updatedAt': updatedAt.toIso8601String(),
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CaregiverUser &&
        other.uid == uid &&
        other.email == email &&
        other.displayName == displayName &&
        other.phoneNumber == phoneNumber &&
        other.guardianCode == guardianCode &&
        listEquals(other.pairedDeviceIds, pairedDeviceIds) &&
        other.role == role &&
        other.userRole == userRole;
  }

  @override
  int get hashCode => Object.hash(
        uid,
        email,
        displayName,
        phoneNumber,
        guardianCode,
        Object.hashAll(pairedDeviceIds),
        role,
        userRole,
      );

  factory CaregiverUser.fromJson(Map<String, dynamic> json) {
    return CaregiverUser.fromMap(json);
  }

  factory CaregiverUser.fromMap(Map<String, dynamic> map, {String? id}) {
    CaregiverRole parseRole(String? val) {
      switch (val?.toUpperCase()) {
        case 'SECONDARY':
        case 'SECONDARY_CAREGIVER':
          return CaregiverRole.secondary;
        default:
          return CaregiverRole.primary;
      }
    }

    String? parsePhone(dynamic val) {
      if (val == null) return null;
      final str = val.toString().trim();
      return str.isNotEmpty ? str : null;
    }

    return CaregiverUser(
      uid: tryParseModelString(id) ?? tryParseModelString(map['uid']) ?? '',
      email: tryParseModelString(map['email']) ?? '',
      displayName:
          tryParseModelString(map['displayName'] ?? map['name']) ?? 'Guardian',
      phoneNumber: parsePhone(
        map['phoneNumber'] ??
            map['phone'] ??
            map['mobile'] ??
            map['contactNumber'] ??
            map['contact'],
      ),
      guardianCode: tryParseModelString(map['guardianCode']) ?? '',
      pairedDeviceIds: parseModelStringList(map['pairedDeviceIds']),
      role: parseRole(tryParseModelString(map['role'])),
      userRole: UserRole.fromString(tryParseModelString(map['userRole'])),
      createdAt: parseModelTimestamp(map['createdAt']),
      updatedAt: parseModelTimestamp(map['updatedAt']),
    );
  }
}
