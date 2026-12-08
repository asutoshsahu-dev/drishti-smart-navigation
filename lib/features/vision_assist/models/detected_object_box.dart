import '../models/vision_hazard.dart';

/// Normalized (0.0 - 1.0) bounding box and risk metadata for a live detected object.
class DetectedObjectBox {
  final String label;
  final String localizedLabel;
  final double confidence;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final HazardType hazardType;
  final HazardDirection direction;
  final double estimatedMeters;
  final bool isApproaching;
  final bool isDepthMetric;

  const DetectedObjectBox({
    required this.label,
    required this.localizedLabel,
    required this.confidence,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.hazardType,
    required this.direction,
    required this.estimatedMeters,
    this.isApproaching = false,
    this.isDepthMetric = false,
  });
}
