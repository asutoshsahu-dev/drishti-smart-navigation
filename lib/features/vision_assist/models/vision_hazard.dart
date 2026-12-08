enum HazardType {
  vehicle,
  person,
  animal,
  pothole,
  stairsDown,
  obstacle,
  clear,
  standby;

  static HazardType fromString(String? value) {
    final v = value?.toLowerCase().trim() ?? '';
    if (v.isEmpty) return HazardType.obstacle;

    if (v == 'clear' ||
        v == 'safe' ||
        v == 'none' ||
        v == 'open' ||
        v == 'clear_path') {
      return HazardType.clear;
    }
    if (v == 'standby' || v == 'unscanned') {
      return HazardType.standby;
    }
    if (v.contains('vehicle') ||
        v.contains('car') ||
        v.contains('bus') ||
        v.contains('truck') ||
        v.contains('motorcycle') ||
        v.contains('bike') ||
        v.contains('auto') ||
        v.contains('rickshaw') ||
        v.contains('scooter') ||
        v.contains('cycle')) {
      return HazardType.vehicle;
    }
    if (v.contains('person') ||
        v.contains('pedestrian') ||
        v.contains('people') ||
        v.contains('man') ||
        v.contains('woman') ||
        v.contains('child') ||
        v.contains('crowd') ||
        v.contains('human')) {
      return HazardType.person;
    }
    if (v.contains('animal') ||
        v.contains('dog') ||
        v.contains('puppy') ||
        v.contains('cow') ||
        v.contains('cattle') ||
        v.contains('bull') ||
        v.contains('buffalo') ||
        v.contains('goat') ||
        v.contains('cat') ||
        v.contains('monkey') ||
        v.contains('bird') ||
        v.contains('pet')) {
      return HazardType.animal;
    }
    if (v.contains('pothole') ||
        v.contains('hole') ||
        v.contains('pit') ||
        v.contains('trench') ||
        v.contains('drain') ||
        v.contains('manhole') ||
        v.contains('puddle')) {
      return HazardType.pothole;
    }
    if (v.contains('stairs') ||
        v.contains('step') ||
        v.contains('drop_off') ||
        v.contains('dropoff') ||
        v.contains('curb')) {
      return HazardType.stairsDown;
    }
    // Fail-safe: any unknown/close-up object (laptop, desk, wall, door, etc.)
    // must be treated as an obstacle rather than falsely reporting clear.
    return HazardType.obstacle;
  }

  String get displayName {
    switch (this) {
      case HazardType.vehicle:
        return 'Approaching Vehicle';
      case HazardType.person:
        return 'Pedestrian Ahead';
      case HazardType.animal:
        return 'Animal Ahead';
      case HazardType.pothole:
        return 'Pothole / Road Pit';
      case HazardType.stairsDown:
        return 'Step / Drop-off Down';
      case HazardType.obstacle:
        return 'Obstacle / Blocked';
      case HazardType.clear:
        return 'Path Looks Open';
      case HazardType.standby:
        return 'Not Scanned Yet';
    }
  }

  String localizedName(bool isHindi) {
    if (!isHindi) return displayName;
    switch (this) {
      case HazardType.vehicle:
        return 'सामने वाहन';
      case HazardType.person:
        return 'सामने व्यक्ति';
      case HazardType.animal:
        return 'सामने जानवर';
      case HazardType.pothole:
        return 'सड़क पर गड्ढा';
      case HazardType.stairsDown:
        return 'सीढ़ी / ढलान';
      case HazardType.obstacle:
        return 'सामने रुकावट';
      case HazardType.clear:
        return 'रास्ता खुला दिख रहा है';
      case HazardType.standby:
        return 'अभी स्कैन नहीं हुआ';
    }
  }
}

enum HazardSeverity {
  critical, // Immediate stop (fast vehicle, deep hole, blocked view)
  warning, // Caution (person/animal approaching, obstacle in path)
  info, // General contextual information / standby
  safe; // Open passage

  static HazardSeverity fromString(String? value) {
    switch (value?.toLowerCase().trim()) {
      case 'critical':
      case 'danger':
      case 'severe':
        return HazardSeverity.critical;
      case 'warning':
      case 'caution':
      case 'medium':
        return HazardSeverity.warning;
      case 'info':
      case 'low':
        return HazardSeverity.info;
      case 'safe':
      case 'clear':
        return HazardSeverity.safe;
      default:
        // Never assume safe if severity is missing/unrecognized
        return HazardSeverity.warning;
    }
  }
}

enum HazardDirection {
  left,
  center,
  right;

  static HazardDirection fromString(String? value) {
    switch (value?.toLowerCase().trim()) {
      case 'left':
        return HazardDirection.left;
      case 'right':
        return HazardDirection.right;
      default:
        return HazardDirection.center;
    }
  }

  String get label {
    switch (this) {
      case HazardDirection.left:
        return 'on your left';
      case HazardDirection.right:
        return 'on your right';
      case HazardDirection.center:
        return 'directly ahead';
    }
  }

  String localizedLabel(bool isHindi) {
    if (!isHindi) return label;
    switch (this) {
      case HazardDirection.left:
        return 'बाईं ओर';
      case HazardDirection.right:
        return 'दाईं ओर';
      case HazardDirection.center:
        return 'ठीक सामने';
    }
  }
}

class VisionHazard {
  final String id;
  final HazardType type;
  final HazardSeverity severity;
  final HazardDirection direction;
  final double estimatedDistanceMeters;
  final String spokenAlert;
  final String sceneDescription;
  final String? displayAlert;
  final String? objectName;
  final DateTime timestamp;

  const VisionHazard({
    required this.id,
    required this.type,
    required this.severity,
    required this.direction,
    required this.estimatedDistanceMeters,
    required this.spokenAlert,
    required this.sceneDescription,
    this.displayAlert,
    this.objectName,
    required this.timestamp,
  });

  /// Provides specialized haptic pulse patterns based on hazard severity and distance.
  /// Format: [waitMs, vibrateMs, waitMs, vibrateMs...]
  List<int> get vibrationPattern {
    switch (severity) {
      case HazardSeverity.critical:
        return const [0, 200, 50, 200, 50, 300];
      case HazardSeverity.warning:
        return const [0, 120, 80, 120];
      case HazardSeverity.info:
        return const [0, 80];
      case HazardSeverity.safe:
        return const [0, 30];
    }
  }

  static String? _asTrimmedString(dynamic value) {
    if (value is String) {
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    return null;
  }

  static bool? _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is String) {
      final lower = value.trim().toLowerCase();
      if (lower == 'true') return true;
      if (lower == 'false') return false;
    }
    return null;
  }

  static double _asClampedDistance(dynamic value) {
    double? parsed;
    if (value is num) {
      parsed = value.toDouble();
    } else if (value is String) {
      parsed = double.tryParse(value.trim());
    }
    if (parsed == null || !parsed.isFinite) return 2.0;
    return parsed.clamp(0.2, 30.0);
  }

  factory VisionHazard.fromJson(Map<String, dynamic> json, {bool isHindi = false}) {
    final rawType =
        _asTrimmedString(json['hazard_type']) ?? _asTrimmedString(json['object_name']);
    var type = HazardType.fromString(rawType);
    final severity = HazardSeverity.fromString(_asTrimmedString(json['severity']));
    final hazardDetected = _asBool(json['hazard_detected']);

    // Consistency guard: never allow "clear" if a hazard or critical/warning severity was flagged
    if (type == HazardType.clear &&
        (hazardDetected == true ||
            severity == HazardSeverity.critical ||
            severity == HazardSeverity.warning)) {
      type = HazardType.obstacle;
    }

    final direction = HazardDirection.fromString(_asTrimmedString(json['direction']));
    final distance = _asClampedDistance(json['distance_meters']);
    final objectName = _asTrimmedString(json['object_name']);
    final rawSpoken = _asTrimmedString(json['spoken_alert']);
    final englishSpoken = type == HazardType.clear
        ? 'Path looks open ahead. Continue using your cane.'
        : '${type.displayName} ${direction.label}, approximately ${distance.toStringAsFixed(1)} meters.';
    final spoken = rawSpoken ??
        (type == HazardType.clear
            ? (isHindi
                ? 'रास्ता खुला दिख रहा है। छड़ी के साथ सावधानी से चलें।'
                : 'Path looks open ahead. Continue using your cane.')
            : (isHindi
                ? '${type.localizedName(true)} ${direction.localizedLabel(true)}, लगभग ${distance.toStringAsFixed(1)} मीटर।'
                : englishSpoken));
    final rawDesc = _asTrimmedString(json['scene_description']);
    final description = rawDesc ?? englishSpoken;

    return VisionHazard(
      id: _asTrimmedString(json['id']) ?? DateTime.now().millisecondsSinceEpoch.toString(),
      type: type,
      severity: severity,
      direction: direction,
      estimatedDistanceMeters: distance,
      spokenAlert: spoken,
      displayAlert: englishSpoken,
      sceneDescription: description,
      objectName: objectName,
      timestamp: DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'hazard_type': type.name,
        'severity': severity.name,
        'direction': direction.name,
        'distance_meters': estimatedDistanceMeters,
        'spoken_alert': spokenAlert,
        'scene_description': sceneDescription,
        if (displayAlert != null) 'display_alert': displayAlert,
        if (objectName != null) 'object_name': objectName,
        'timestamp': timestamp.toIso8601String(),
      };

  static VisionHazard standby({bool isHindi = false}) => VisionHazard(
        id: 'standby-${DateTime.now().millisecondsSinceEpoch}',
        type: HazardType.standby,
        severity: HazardSeverity.info,
        direction: HazardDirection.center,
        estimatedDistanceMeters: 0.0,
        spokenAlert: isHindi
            ? 'अभी स्कैन नहीं हुआ है। लाइव जांच के लिए स्कैन दबाएं।'
            : 'Not scanned yet. Tap Scan Once or Continuous.',
        displayAlert: 'Not scanned yet. Tap Scan Once or Continuous.',
        sceneDescription: 'Always use your white cane. Tap Scan Once or enable Continuous for live AI check.',
        timestamp: DateTime.now(),
      );

  static VisionHazard clearPath({bool isHindi = false}) => VisionHazard(
        id: 'clear-${DateTime.now().millisecondsSinceEpoch}',
        type: HazardType.clear,
        severity: HazardSeverity.safe,
        direction: HazardDirection.center,
        estimatedDistanceMeters: 10.0,
        spokenAlert: isHindi
            ? 'रास्ता खुला दिख रहा है। छड़ी के साथ सावधानी से चलें।'
            : 'Path looks open ahead. Continue using your cane.',
        displayAlert: 'Path looks open ahead. Continue using your cane.',
        sceneDescription: 'Pathway appears open ahead. Continue sweeping with your cane.',
        timestamp: DateTime.now(),
      );
}
