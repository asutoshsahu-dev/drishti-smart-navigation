import 'model_utils.dart';

enum GuardianRole {
  primary,
  secondary,
  emergencyOnly,
}

enum GuardianStatus {
  active,
  invited,
  inactive,
}

class GuardianMember {
  final String id;
  final String name;
  final String relationship;
  final String phone;
  final String email;
  final GuardianRole role;
  final GuardianStatus status;
  final bool isPrimary;
  final DateTime joinedAt;
  final bool canManageSettings;
  final bool canViewLiveLocation;

  const GuardianMember({
    required this.id,
    required this.name,
    required this.relationship,
    required this.phone,
    required this.email,
    this.role = GuardianRole.secondary,
    this.status = GuardianStatus.active,
    this.isPrimary = false,
    required this.joinedAt,
    this.canManageSettings = true,
    this.canViewLiveLocation = true,
  });

  String get roleDisplayName {
    switch (role) {
      case GuardianRole.primary:
        return 'Primary Guardian';
      case GuardianRole.secondary:
        return 'Secondary Guardian';
      case GuardianRole.emergencyOnly:
        return 'Emergency Guardian';
    }
  }

  GuardianMember copyWith({
    String? id,
    String? name,
    String? relationship,
    String? phone,
    String? email,
    GuardianRole? role,
    GuardianStatus? status,
    bool? isPrimary,
    DateTime? joinedAt,
    bool? canManageSettings,
    bool? canViewLiveLocation,
  }) {
    return GuardianMember(
      id: id ?? this.id,
      name: name ?? this.name,
      relationship: relationship ?? this.relationship,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      role: role ?? this.role,
      status: status ?? this.status,
      isPrimary: isPrimary ?? this.isPrimary,
      joinedAt: joinedAt ?? this.joinedAt,
      canManageSettings: canManageSettings ?? this.canManageSettings,
      canViewLiveLocation: canViewLiveLocation ?? this.canViewLiveLocation,
    );
  }

  Map<String, dynamic> toMap() {
    final trimmedName = name.trim();
    final safeName = trimmedName.isEmpty
        ? 'Guardian'
        : (trimmedName.length > 100
            ? trimmedName.substring(0, 100)
            : trimmedName);
    final trimmedRel = relationship.trim();
    final safeRel = trimmedRel.length > 60
        ? trimmedRel.substring(0, 60)
        : trimmedRel;
    final trimmedPhone = phone.trim();
    final safePhone = trimmedPhone.length > 30
        ? trimmedPhone.substring(0, 30)
        : trimmedPhone;
    final trimmedEmail = email.trim();
    final safeEmail = trimmedEmail.length > 120
        ? trimmedEmail.substring(0, 120)
        : trimmedEmail;

    return {
      'id': id,
      'name': safeName,
      'relationship': safeRel,
      'phone': safePhone,
      'email': safeEmail,
      'role': role.name,
      'status': status.name,
      'isPrimary': isPrimary,
      'joinedAt': joinedAt.toIso8601String(),
      'canManageSettings': canManageSettings,
      'canViewLiveLocation': canViewLiveLocation,
    };
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is GuardianMember &&
        other.id == id &&
        other.name == name &&
        other.relationship == relationship &&
        other.phone == phone &&
        other.email == email &&
        other.role == role &&
        other.status == status &&
        other.isPrimary == isPrimary &&
        other.joinedAt == joinedAt &&
        other.canManageSettings == canManageSettings &&
        other.canViewLiveLocation == canViewLiveLocation;
  }

  @override
  int get hashCode => Object.hash(
        id,
        name,
        relationship,
        phone,
        email,
        role,
        status,
        isPrimary,
        joinedAt,
        canManageSettings,
        canViewLiveLocation,
      );

  factory GuardianMember.fromMap(Map<String, dynamic> map) {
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

    GuardianStatus parseStatus(String? val) {
      switch (val?.trim().toUpperCase()) {
        case 'INVITED':
          return GuardianStatus.invited;
        case 'INACTIVE':
          return GuardianStatus.inactive;
        default:
          return GuardianStatus.active;
      }
    }

    final parsedRole = parseRole(tryParseModelString(map['role']));
    final parsedCanManage = tryParseModelBool(map['canManageSettings']);

    return GuardianMember(
      id: tryParseModelString(map['id']) ?? '',
      name:
          tryParseModelString(map['name'] ?? map['displayName']) ?? 'Guardian',
      relationship:
          tryParseModelString(map['relationship']) ?? 'Family Member',
      phone: tryParseModelString(
            map['phone'] ??
                map['phoneNumber'] ??
                map['mobile'] ??
                map['contact'],
          ) ??
          '',
      email: tryParseModelString(map['email']) ?? '',
      role: parsedRole,
      status: parseStatus(tryParseModelString(map['status'])),
      isPrimary: tryParseModelBool(map['isPrimary']) ?? false,
      joinedAt: parseModelTimestamp(map['joinedAt']),
      canManageSettings:
          parsedCanManage ?? (parsedRole != GuardianRole.emergencyOnly),
      canViewLiveLocation:
          tryParseModelBool(map['canViewLiveLocation']) ?? true,
    );
  }
}
