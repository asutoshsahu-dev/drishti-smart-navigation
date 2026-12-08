import '../models/detected_object_box.dart';
import '../models/vision_hazard.dart';
import 'on_device_vision_service.dart';

class _TrackedState {
  double smoothedArea;
  double? smoothedDepthMeters;
  int approachingStreak = 0;
  int seenFrames = 1;
  DateTime lastSeen;

  _TrackedState({
    required this.smoothedArea,
    this.smoothedDepthMeters,
    required this.lastSeen,
  });
}

class RiskEvaluationResult {
  final VisionHazard hazard;
  final List<DetectedObjectBox> boxes;
  final bool shouldSpeak;
  final bool shouldVibrate;

  const RiskEvaluationResult({
    required this.hazard,
    required this.boxes,
    required this.shouldSpeak,
    this.shouldVibrate = false,
  });
}

/// Evaluates on-device MediaPipe detections, lens blockage/darkness, object tracking,
/// closing speed, priority ranking, and anti-spam cooldowns.
class ObjectRiskTracker {
  final Map<String, _TrackedState> _tracks = {};
  final Map<String, DateTime> _lastSpokenByKey = {};

  static const Duration _trackExpiry = Duration(seconds: 3);
  static const Duration _sameAlertCooldown = Duration(seconds: 12);
  static const Duration _globalMinSpeechGap = Duration(milliseconds: 2200);
  static const Duration _vibrateCooldown = Duration(seconds: 15);
  static const Duration _clearCooldown = Duration(seconds: 12);
  static const Duration _closeHazardHold = Duration(milliseconds: 2500);
  String _lastPrimaryKey = '';
  String _lastVibratedKey = '';
  HazardSeverity? _lastPrimarySeverity;
  DateTime? _lastAnySpeechAt;
  DateTime? _lastVibrateAt;
  VisionHazard? _lastCloseHazard;
  DateTime? _lastCloseHazardAt;

  // Classes lightweight models frequently hallucinate on flat walls/doors when covering the full viewport.
  static const Set<String> _wallMisreadLabels = {
    'tv',
    'couch',
    'bed',
    'dining table',
    'refrigerator',
    'toilet',
    'sink',
  };

  String _trackKeyFor(
    String label,
    HazardDirection direction,
    double left,
    double top,
    double right,
    double bottom,
  ) {
    final cx = ((left + right) * 0.5).clamp(0.0, 1.0);
    final cy = ((top + bottom) * 0.5).clamp(0.0, 1.0);
    final cellX = (cx / 0.25).round();
    final cellY = (cy / 0.25).round();
    return '${label}_${direction.name}_${cellX}_$cellY';
  }

  bool _isLikelyFalseDetection(
    RawOnDeviceDetection d,
    double width,
    double height,
    double area,
  ) {
    if (d.score < 0.48) return true;

    final label = d.label.toLowerCase().trim();
    final isFullViewport = width > 0.92 && height > 0.90;

    if (_wallMisreadLabels.contains(label)) {
      if (d.score < 0.58) return true;
      // Reject edge-to-edge full-screen phantom TV/bed/couch/table unless high confidence.
      if (isFullViewport && d.score < 0.74) return true;
      return false;
    }

    // For real close-up objects (laptop, bottle, person, vehicle, etc.), keep >=0.52 even if large.
    if (isFullViewport && d.score < 0.66) return true;
    return false;
  }

  RiskEvaluationResult evaluate(
    OnDeviceFrameResult frame, {
    required bool isHindi,
    DateTime? now,
  }) {
    final ts = now ?? DateTime.now();
    _pruneOldTracks(ts);

    // 1. Dark / covered lens safety check
    if (frame.avgLuma < 18.0) {
      final hazard = VisionHazard(
        id: 'blocked-dark-${ts.millisecondsSinceEpoch}',
        type: HazardType.obstacle,
        severity: HazardSeverity.critical,
        direction: HazardDirection.center,
        estimatedDistanceMeters: 0.2,
        objectName: 'Dark / Covered Lens',
        spokenAlert: isHindi
            ? 'कैमरा बहुत अंधेरे में है या ढका हुआ है। रास्ता दिखाई नहीं दे रहा।'
            : 'Camera view is dark or covered. Cannot see path ahead.',
        displayAlert: 'Camera view is dark or covered. Cannot see path ahead.',
        sceneDescription: 'Insufficient light or blocked camera lens. Rely on your white cane.',
        timestamp: ts,
      );
      final darkSpeak =
          _canSpeak('blocked_dark', ts, customCooldown: _sameAlertCooldown);
      if (darkSpeak) {
        _recordSpoken('blocked_dark', ts);
      }
      return RiskEvaluationResult(
        hazard: hazard,
        boxes: const [],
        shouldSpeak: darkSpeak,
        shouldVibrate: darkSpeak && _allowVibrate(ts),
      );
    }

    // 2. ARCore Depth ground drop-off / sudden stairs-down alert (top physical priority)
    if (frame.dropOffDetected) {
      final hazard = VisionHazard(
        id: 'depth-dropoff-${ts.millisecondsSinceEpoch}',
        type: HazardType.pothole,
        severity: HazardSeverity.critical,
        direction: HazardDirection.center,
        estimatedDistanceMeters: 1.5,
        objectName: 'Sudden Drop-off / Downward Stairs',
        spokenAlert: isHindi
            ? 'रुकें! आगे जमीन में अचानक गहराई या नीचे जाती सीढ़ियां हैं। छड़ी से जांचें।'
            : 'Stop! Sudden drop-off or downward stairs ahead. Check with your cane.',
        displayAlert: 'Stop! Sudden drop-off or downward stairs ahead. Check with your cane.',
        sceneDescription: 'ARCore Depth detected a sudden downward elevation drop in the ground plane.',
        timestamp: ts,
      );
      _lastPrimaryKey = 'depth_dropoff';
      final dropSpeak = _canSpeak('depth_dropoff', ts, isCritical: true);
      if (dropSpeak) {
        _recordSpoken('depth_dropoff', ts);
        _lastVibratedKey = 'depth_dropoff';
        _lastVibrateAt = ts;
      }
      return RiskEvaluationResult(
        hazard: hazard,
        boxes: const [],
        shouldSpeak: dropSpeak,
        shouldVibrate: dropSpeak,
      );
    }

    // 2.5. ARCore Depth unlabelled close obstruction ahead (wall, pillar, glass, gate)
    final centerDepth = frame.centerDepthMeters;
    if (frame.detections.isEmpty && centerDepth != null && centerDepth < 1.3) {
      final metersRounded = double.parse(centerDepth.toStringAsFixed(1));
      final isCritical = metersRounded < 0.85;
      final hazard = VisionHazard(
        id: 'depth-wall-${ts.millisecondsSinceEpoch}',
        type: HazardType.obstacle,
        severity: isCritical ? HazardSeverity.critical : HazardSeverity.warning,
        direction: HazardDirection.center,
        estimatedDistanceMeters: metersRounded,
        objectName: 'Close Obstruction / Wall',
        spokenAlert: isHindi
            ? '${isCritical ? 'रुकें! ' : ''}सामने लगभग $metersRounded मीटर पर दीवार या रुकावट है।'
            : '${isCritical ? 'Stop! ' : ''}Obstruction or wall about $metersRounded meters directly ahead.',
        displayAlert: '${isCritical ? 'Stop! ' : ''}Obstruction or wall about $metersRounded meters directly ahead.',
        sceneDescription: 'ARCore Depth measured a solid obstruction at $metersRounded m ahead.',
        timestamp: ts,
      );
      _lastPrimaryKey = 'depth_wall';
      final wallSpeak = _canSpeak('depth_wall', ts, isCritical: isCritical);
      if (wallSpeak) {
        _recordSpoken('depth_wall', ts);
      }
      return RiskEvaluationResult(
        hazard: hazard,
        boxes: const [],
        shouldSpeak: wallSpeak,
        shouldVibrate: wallSpeak && _allowVibrate(ts),
      );
    }

    // 2.6. Flat/featureless close surface check (e.g. pressed against wall/table/pocket)
    if (frame.detections.isEmpty && frame.edgeScore < 3.2) {
      final hazard = VisionHazard(
        id: 'blocked-surface-${ts.millisecondsSinceEpoch}',
        type: HazardType.obstacle,
        severity: HazardSeverity.warning,
        direction: HazardDirection.center,
        estimatedDistanceMeters: 0.4,
        objectName: 'Close Surface / Wall',
        spokenAlert: isHindi
            ? 'कैमरा किसी सपाट सतह या दीवार के बहुत पास है।'
            : 'Camera appears very close to a flat surface or wall.',
        displayAlert: 'Camera appears very close to a flat surface or wall.',
        sceneDescription: 'No clear walkway visible. Sweep ahead with your white cane.',
        timestamp: ts,
      );
      _lastPrimaryKey = 'blocked_surface';
      final surfSpeak = _canSpeak('blocked_surface', ts);
      if (surfSpeak) {
        _recordSpoken('blocked_surface', ts);
      }
      return RiskEvaluationResult(
        hazard: hazard,
        boxes: const [],
        shouldSpeak: surfSpeak,
        shouldVibrate: surfSpeak && _allowVibrate(ts),
      );
    }

    // 3. No COCO objects detected -> hold brief caution right after a very close obstacle,
    // otherwise tentatively open (never promising safe without cane).
    if (frame.detections.isEmpty) {
      if (_lastCloseHazard != null &&
          _lastCloseHazardAt != null &&
          ts.difference(_lastCloseHazardAt!) < _closeHazardHold) {
        final held = _lastCloseHazard!;
        final heldName = held.objectName ?? 'Obstacle';
        final holdHazard = VisionHazard(
          id: 'hold-${ts.millisecondsSinceEpoch}',
          type: held.type == HazardType.clear ? HazardType.obstacle : held.type,
          severity: HazardSeverity.warning,
          direction: held.direction,
          estimatedDistanceMeters: held.estimatedDistanceMeters,
          objectName: heldName,
          spokenAlert: isHindi
              ? '$heldName अभी भी बहुत पास हो सकता है। छड़ी से जांचें।'
              : '${_capitalize(heldName)} may still be very close ahead. Check with your cane.',
          displayAlert: '${_capitalize(heldName)} may still be very close ahead. Check with your cane.',
          sceneDescription: held.sceneDescription,
          timestamp: ts,
        );
        return RiskEvaluationResult(
          hazard: holdHazard,
          boxes: const [],
          shouldSpeak: false,
        );
      }

      final hazard = VisionHazard(
        id: 'open-${ts.millisecondsSinceEpoch}',
        type: HazardType.clear,
        severity: HazardSeverity.safe,
        direction: HazardDirection.center,
        estimatedDistanceMeters: 5.0,
        spokenAlert: isHindi
            ? 'सामने कोई बड़ी वस्तु नहीं दिख रही। छड़ी के साथ सावधानी से चलें।'
            : 'No obstacles detected ahead. Keep sweeping with your cane.',
        displayAlert: 'No obstacles detected ahead. Keep sweeping with your cane.',
        sceneDescription: 'On-device scan shows open space ahead (use cane for ground hazards).',
        timestamp: ts,
      );
      final transitionedFromHazard = _lastPrimaryKey.isNotEmpty && _lastPrimaryKey != 'clear';
      _lastPrimaryKey = 'clear';
      final shouldSpeak =
          transitionedFromHazard || _canSpeak('clear', ts, customCooldown: _clearCooldown);
      if (shouldSpeak) {
        _recordSpoken('clear', ts);
      }
      return RiskEvaluationResult(
        hazard: hazard,
        boxes: const [],
        shouldSpeak: shouldSpeak,
      );
    }

    // 4. Convert detections to tracked DetectedObjectBoxes with distance & closing-rate estimates
    final boxes = <DetectedObjectBox>[];
    for (final d in frame.detections) {
      final width = (d.right - d.left).clamp(0.0, 1.0);
      final height = (d.bottom - d.top).clamp(0.0, 1.0);
      final area = (width * height).clamp(0.0, 1.0);
      if (_isLikelyFalseDetection(d, width, height, area)) continue;
      final centerX = ((d.left + d.right) * 0.5).clamp(0.0, 1.0);

      final direction = centerX < 0.35
          ? HazardDirection.left
          : (centerX > 0.65 ? HazardDirection.right : HazardDirection.center);

      final hazardType = HazardType.fromString(d.label);
      final trackKey = _trackKeyFor(
        d.label,
        direction,
        d.left,
        d.top,
        d.right,
        d.bottom,
      );
      final prev = _tracks[trackKey];
      var isApproaching = false;
      final metricDepth = d.depthMeters;
      if (prev != null) {
        final growthRatio = prev.smoothedArea > 0.005
            ? (area - prev.smoothedArea) / prev.smoothedArea
            : 0.0;
      final areaJumpHuge = growthRatio > 0.42;
      final areaGrowing = growthRatio > 0.14;
      final depthDropHuge = prev.smoothedDepthMeters != null &&
          metricDepth != null &&
          (prev.smoothedDepthMeters! - metricDepth) > 0.45;
      final depthGrowing = prev.smoothedDepthMeters != null &&
          metricDepth != null &&
          (prev.smoothedDepthMeters! - metricDepth) > 0.18;
      if (areaGrowing || depthGrowing) {
        prev.approachingStreak++;
      } else {
        prev.approachingStreak = 0;
      }
      isApproaching =
          areaJumpHuge || depthDropHuge || prev.approachingStreak >= 2;
      prev.smoothedArea = (prev.smoothedArea * 0.6) + (area * 0.4);
      if (metricDepth != null) {
        prev.smoothedDepthMeters = prev.smoothedDepthMeters != null
            ? (prev.smoothedDepthMeters! * 0.6) + (metricDepth * 0.4)
            : metricDepth;
      }
      prev.seenFrames++;
      prev.lastSeen = ts;
      } else {
        _tracks[trackKey] = _TrackedState(
          smoothedArea: area,
          smoothedDepthMeters: metricDepth,
          lastSeen: ts,
        );
      }

      final hasMetricDepth = metricDepth != null;
      final estMeters = hasMetricDepth
          ? double.parse(metricDepth.clamp(0.2, 15.0).toStringAsFixed(1))
          : _estimateDistanceMeters(area, d.bottom);
      boxes.add(
        DetectedObjectBox(
          label: d.label,
          localizedLabel: localizeCocoLabel(d.label, isHindi: isHindi),
          confidence: d.score,
          left: d.left,
          top: d.top,
          right: d.right,
          bottom: d.bottom,
          hazardType: hazardType,
          direction: direction,
          estimatedMeters: estMeters,
          isApproaching: isApproaching,
          isDepthMetric: hasMetricDepth,
        ),
      );
    }

    if (boxes.isEmpty) {
      return evaluate(
        OnDeviceFrameResult(
          avgLuma: frame.avgLuma,
          edgeScore: frame.edgeScore,
          inferenceMs: frame.inferenceMs,
          detections: const [],
          centerDepthMeters: frame.centerDepthMeters,
          dropOffDetected: frame.dropOffDetected,
          isDepthActive: frame.isDepthActive,
        ),
        isHindi: isHindi,
        now: ts,
      );
    }

    // 5. Rank detections by safety priority & proximity
    boxes.sort((a, b) => _riskScore(b).compareTo(_riskScore(a)));
    final top = boxes.first;
    final sameLabelCount = boxes.where((b) => b.label == top.label).length;

    final severity = _determineSeverity(top);
    final spokenAlert = _buildSpokenAlert(
      top,
      count: sameLabelCount,
      isHindi: isHindi,
    );

    final primaryKey = _trackKeyFor(
      top.label,
      top.direction,
      top.left,
      top.top,
      top.right,
      top.bottom,
    );
    final topSeenFrames = _tracks[primaryKey]?.seenFrames ?? 1;
    // Moderate-confidence (<70%) detections require >=2 frames before speaking/vibrating to block 1-frame flickers.
    final confirmedForSpeech = top.confidence >= 0.70 || topSeenFrames >= 2;

    final changedTarget = _lastPrimaryKey != primaryKey;
    final changedVibrateTarget = _lastVibratedKey != primaryKey;
    final escalatedToCritical = !changedTarget &&
        _lastPrimarySeverity != HazardSeverity.critical &&
        severity == HazardSeverity.critical &&
        top.isApproaching;

    final prevAnySpeech = _lastAnySpeechAt;
    final withinGlobalGap = prevAnySpeech != null &&
        ts.difference(prevAnySpeech) < _globalMinSpeechGap;
    final isUrgentApproach =
        severity == HazardSeverity.critical && top.isApproaching;
    final cooldownAllows = confirmedForSpeech
        ? _canSpeak(
            primaryKey,
            ts,
            isCritical: isUrgentApproach,
          )
        : false;
    final shouldSpeak = confirmedForSpeech &&
        (isUrgentApproach
            ? (changedTarget || escalatedToCritical || cooldownAllows)
            : (!withinGlobalGap && (changedTarget || cooldownAllows)));
    if (shouldSpeak) {
      _lastPrimaryKey = primaryKey;
      _lastPrimarySeverity = severity;
      _recordSpoken(primaryKey, ts);
    }

    // Never let TTS speech gap silence tactile feedback for a new critical obstacle (<=1.5m).
    final shouldVibrate = confirmedForSpeech &&
        severity != HazardSeverity.safe &&
        (shouldSpeak
            ? (changedTarget ||
                changedVibrateTarget ||
                escalatedToCritical ||
                isUrgentApproach ||
                _allowVibrate(ts))
            : (severity == HazardSeverity.critical &&
                (changedVibrateTarget ||
                    escalatedToCritical ||
                    _allowVibrate(ts))));
    if (shouldVibrate) {
      _lastVibratedKey = primaryKey;
      _lastVibrateAt = ts;
    }

    final englishAlert = _buildSpokenAlert(
      top,
      count: sameLabelCount,
      isHindi: false,
    );
    final englishDesc = _buildSceneDescription(
      boxes,
      isHindi: false,
    );
    final englishLabel = sameLabelCount > 1
        ? '$sameLabelCount× ${_capitalize(top.label)}'
        : _capitalize(top.label);

    final hazard = VisionHazard(
      id: 'local-${ts.millisecondsSinceEpoch}',
      type: top.hazardType,
      severity: severity,
      direction: top.direction,
      estimatedDistanceMeters: top.estimatedMeters,
      objectName: englishLabel,
      spokenAlert: spokenAlert,
      displayAlert: englishAlert,
      sceneDescription: englishDesc,
      timestamp: ts,
    );

    if (top.estimatedMeters <= 1.2 && top.confidence >= 0.60) {
      _lastCloseHazard = hazard;
      _lastCloseHazardAt = ts;
    } else if (top.estimatedMeters > 1.8) {
      _lastCloseHazard = null;
      _lastCloseHazardAt = null;
    }

    return RiskEvaluationResult(
      hazard: hazard,
      boxes: boxes,
      shouldSpeak: shouldSpeak,
      shouldVibrate: shouldVibrate,
    );
  }

  bool _allowVibrate(DateTime now) {
    final prev = _lastVibrateAt;
    if (prev != null && now.difference(prev) < _vibrateCooldown) {
      return false;
    }
    _lastVibrateAt = now;
    return true;
  }

  void _pruneOldTracks(DateTime now) {
    _tracks.removeWhere((_, st) => now.difference(st.lastSeen) > _trackExpiry);
  }

  bool _canSpeak(
    String key,
    DateTime now, {
    bool isCritical = false,
    Duration? customCooldown,
  }) {
    final last = _lastSpokenByKey[key];
    final cooldown = customCooldown ??
        (isCritical ? const Duration(milliseconds: 2200) : _sameAlertCooldown);
    if (last != null && now.difference(last) < cooldown) {
      return false;
    }
    return true;
  }

  void _recordSpoken(String key, DateTime now) {
    _lastSpokenByKey[key] = now;
    _lastAnySpeechAt = now;
  }

  double _estimateDistanceMeters(double areaRatio, double bottom) {
    // Combine bounding box area and vertical proximity to camera bottom
    final effective = (areaRatio * 0.75) + (bottom > 0.85 ? 0.12 : 0.0);
    if (effective >= 0.35) return 0.6;
    if (effective >= 0.20) return 1.2;
    if (effective >= 0.10) return 2.2;
    if (effective >= 0.04) return 3.5;
    return 5.0;
  }

  double _riskScore(DetectedObjectBox box) {
    final typeWeight = switch (box.hazardType) {
      HazardType.vehicle => 4.0,
      HazardType.animal => 3.4,
      HazardType.person => 2.8,
      HazardType.pothole || HazardType.stairsDown => 3.6,
      HazardType.obstacle => 2.2,
      HazardType.clear || HazardType.standby => 0.0,
    };
    final dirWeight = box.direction == HazardDirection.center ? 1.35 : 1.0;
    final approachBoost = box.isApproaching ? 1.5 : 1.0;
    final proximityWeight = (1.0 / box.estimatedMeters.clamp(0.4, 6.0)) * 2.5;
    return typeWeight * dirWeight * approachBoost + proximityWeight + box.confidence;
  }

  HazardSeverity _determineSeverity(DetectedObjectBox top) {
    if (top.estimatedMeters <= 1.5 ||
        (top.hazardType == HazardType.vehicle && top.estimatedMeters <= 3.0) ||
        (top.isApproaching && top.estimatedMeters <= 2.5)) {
      return HazardSeverity.critical;
    }
    if (top.estimatedMeters <= 4.0) {
      return HazardSeverity.warning;
    }
    return HazardSeverity.info;
  }

  String _buildSpokenAlert(
    DetectedObjectBox top, {
    required int count,
    required bool isHindi,
  }) {
    final name = top.localizedLabel;
    final distStr = top.estimatedMeters.toStringAsFixed(1);

    if (isHindi) {
      if (count > 1 && top.hazardType == HazardType.person) {
        return '${top.direction.localizedLabel(true)} $count लोग हैं, लगभग $distStr मीटर।';
      }
      if (top.isApproaching) {
        return 'सावधान! ${top.direction.localizedLabel(true)} से $name आपकी ओर आ रहा है, $distStr मीटर।';
      }
      if (top.estimatedMeters <= 1.2) {
        return 'रुकें! ${top.direction.localizedLabel(true)} बिल्कुल पास $name है।';
      }
      return '${top.direction.localizedLabel(true)} $name है, लगभग $distStr मीटर।';
    }

    if (count > 1 && top.hazardType == HazardType.person) {
      return '$count people ${top.direction.label}, about $distStr meters.';
    }
    if (top.isApproaching) {
      return 'Caution! ${ _capitalize(name) } approaching ${top.direction.label}, $distStr meters.';
    }
    if (top.estimatedMeters <= 1.2) {
      return 'Stop! ${ _capitalize(name) } very close ${top.direction.label}.';
    }
    return '${_capitalize(name)} ${top.direction.label}, about $distStr meters.';
  }

  String _buildSceneDescription(List<DetectedObjectBox> boxes, {required bool isHindi}) {
    final labels = boxes.take(3).map((b) => b.localizedLabel).toSet().toList();
    if (isHindi) {
      return 'लाइव पहचान: ${labels.join(", ")} (${boxes.length} वस्तुएं दिखीं)।';
    }
    return 'Live on-device detection: ${labels.join(", ")} (${boxes.length} object${boxes.length > 1 ? 's' : ''}).';
  }

  String _capitalize(String text) {
    if (text.isEmpty) return text;
    return text[0].toUpperCase() + text.substring(1);
  }

  static String localizeCocoLabel(String rawLabel, {required bool isHindi}) {
    final label = rawLabel.toLowerCase().trim();
    if (!isHindi) return label;
    const map = <String, String>{
      'person': 'व्यक्ति',
      'bicycle': 'साइकिल',
      'car': 'कार',
      'motorcycle': 'बाइक',
      'airplane': 'हवाई जहाज़',
      'bus': 'बस',
      'train': 'ट्रेन',
      'truck': 'ट्रक',
      'boat': 'नाव',
      'traffic light': 'ट्रैफिक लाइट',
      'fire hydrant': 'फायर हाइड्रेंट',
      'stop sign': 'स्टॉप साइन',
      'parking meter': 'पार्किंग मीटर',
      'bench': 'बेंच',
      'bird': 'पक्षी',
      'cat': 'बिल्ली',
      'dog': 'कुत्ता',
      'horse': 'घोड़ा',
      'sheep': 'भेड़',
      'cow': 'गाय',
      'elephant': 'हाथी',
      'bear': 'भालू',
      'zebra': 'ज़ेबरा',
      'giraffe': 'जिराफ़',
      'backpack': 'बैग',
      'umbrella': 'छाता',
      'handbag': 'हैंडबैग',
      'tie': 'टाई',
      'suitcase': 'सूटकेस',
      'frisbee': 'फ़्रिज़बी',
      'skis': 'स्की',
      'snowboard': 'स्नोबोर्ड',
      'sports ball': 'गेंद',
      'kite': 'पतंग',
      'baseball bat': 'बैट',
      'baseball glove': 'दस्ताना',
      'skateboard': 'स्केटबोर्ड',
      'surfboard': 'सर्फ़बोर्ड',
      'tennis racket': 'रैकेट',
      'bottle': 'बोतल',
      'wine glass': 'कांच का गिलास',
      'cup': 'कप',
      'fork': 'कांटा',
      'knife': 'चाकू',
      'spoon': 'चम्मच',
      'bowl': 'कटोरा',
      'banana': 'केला',
      'apple': 'सेब',
      'sandwich': 'सैंडविच',
      'orange': 'संतरा',
      'broccoli': 'ब्रोकली',
      'carrot': 'गाजर',
      'hot dog': 'हॉट डॉग',
      'pizza': 'पिज़्ज़ा',
      'donut': 'डोनट',
      'cake': 'केक',
      'chair': 'कुर्सी',
      'couch': 'सोफ़ा',
      'potted plant': 'गमला',
      'bed': 'बिस्तर',
      'dining table': 'मेज',
      'toilet': 'शौचालय',
      'tv': 'टीवी',
      'laptop': 'लैपटॉप',
      'mouse': 'माउस',
      'remote': 'रिमोट',
      'keyboard': 'कीबोर्ड',
      'cell phone': 'फोन',
      'microwave': 'माइक्रोवेव',
      'oven': 'ओवन',
      'toaster': 'टोस्टर',
      'sink': 'सिंक',
      'refrigerator': 'फ्रिज',
      'book': 'किताब',
      'clock': 'घड़ी',
      'vase': 'फूलदान',
      'scissors': 'कैंची',
      'teddy bear': 'टेडी बियर',
      'hair drier': 'हेयर ड्रायर',
      'toothbrush': 'टूथब्रश',
    };
    return map[label] ?? label;
  }
}
