import 'package:flutter/material.dart';

enum NotificationType {
  sos,
  geofence,
  deviceOffline,
  sensorAlert,
  safeArrival,
  guardianAdded,
}

enum NotificationSeverity {
  critical,
  warning,
  info,
}

class SafetyNotification {
  final String id;
  final String title;
  final String message;
  final NotificationType type;
  final NotificationSeverity severity;
  final DateTime timestamp;
  final bool isRead;
  final String? routeAction;
  final String? routeActionLabel;

  const SafetyNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.type,
    required this.severity,
    required this.timestamp,
    this.isRead = false,
    this.routeAction,
    this.routeActionLabel,
  });

  SafetyNotification copyWith({
    String? id,
    String? title,
    String? message,
    NotificationType? type,
    NotificationSeverity? severity,
    DateTime? timestamp,
    bool? isRead,
    String? routeAction,
    bool clearRouteAction = false,
    String? routeActionLabel,
    bool clearRouteActionLabel = false,
  }) {
    return SafetyNotification(
      id: id ?? this.id,
      title: title ?? this.title,
      message: message ?? this.message,
      type: type ?? this.type,
      severity: severity ?? this.severity,
      timestamp: timestamp ?? this.timestamp,
      isRead: isRead ?? this.isRead,
      routeAction: clearRouteAction ? null : (routeAction ?? this.routeAction),
      routeActionLabel: clearRouteActionLabel
          ? null
          : (routeActionLabel ?? this.routeActionLabel),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SafetyNotification &&
        other.id == id &&
        other.title == title &&
        other.message == message &&
        other.type == type &&
        other.severity == severity &&
        other.timestamp == timestamp &&
        other.isRead == isRead &&
        other.routeAction == routeAction &&
        other.routeActionLabel == routeActionLabel;
  }

  @override
  int get hashCode => Object.hash(
        id,
        title,
        message,
        type,
        severity,
        timestamp,
        isRead,
        routeAction,
        routeActionLabel,
      );

  String get timeAgoFormatted {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  IconData get icon {
    switch (type) {
      case NotificationType.sos:
        return Icons.emergency_rounded;
      case NotificationType.geofence:
        return Icons.shield_outlined;
      case NotificationType.deviceOffline:
        return Icons.signal_wifi_off_rounded;
      case NotificationType.sensorAlert:
        return Icons.water_drop_rounded;
      case NotificationType.safeArrival:
        return Icons.check_circle_outline_rounded;
      case NotificationType.guardianAdded:
        return Icons.group_add_rounded;
    }
  }

  /// Theme-aware semantic severity accent decoupled from app theme imports.
  Color colorFor({required bool isDark}) {
    switch (severity) {
      case NotificationSeverity.critical:
        return isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
      case NotificationSeverity.warning:
        return isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
      case NotificationSeverity.info:
        return isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
    }
  }

  Color get color => colorFor(isDark: false);
}
