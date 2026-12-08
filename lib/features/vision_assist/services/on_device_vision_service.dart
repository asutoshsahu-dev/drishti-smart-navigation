import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'vision_contracts.dart';

class RawOnDeviceDetection {
  final String label;
  final double score;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final double? depthMeters;

  const RawOnDeviceDetection({
    required this.label,
    required this.score,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    this.depthMeters,
  });

  factory RawOnDeviceDetection.fromMap(Map<dynamic, dynamic> map) {
    final rawLabel = map['label'];
    final label = (rawLabel is String ? rawLabel : 'obstacle')
        .toLowerCase()
        .trim();
    return RawOnDeviceDetection(
      label: label.isEmpty ? 'obstacle' : label,
      score: (map['score'] as num?)?.toDouble() ?? 0.0,
      left: (map['left'] as num?)?.toDouble() ?? 0.0,
      top: (map['top'] as num?)?.toDouble() ?? 0.0,
      right: (map['right'] as num?)?.toDouble() ?? 0.0,
      bottom: (map['bottom'] as num?)?.toDouble() ?? 0.0,
      depthMeters: (map['depthMeters'] as num?)?.toDouble(),
    );
  }
}

class OnDeviceFrameResult {
  final double avgLuma;
  final double edgeScore;
  final int inferenceMs;
  final List<RawOnDeviceDetection> detections;
  final Uint8List? jpegBytes;
  final double? centerDepthMeters;
  final bool dropOffDetected;
  final bool isDepthActive;

  const OnDeviceFrameResult({
    required this.avgLuma,
    required this.edgeScore,
    required this.inferenceMs,
    required this.detections,
    this.jpegBytes,
    this.centerDepthMeters,
    this.dropOffDetected = false,
    this.isDepthActive = false,
  });

  factory OnDeviceFrameResult.fromMap(Map<dynamic, dynamic> map) {
    final rawDets = map['detections'] is List
        ? (map['detections'] as List<dynamic>)
        : const <dynamic>[];
    final rawJpeg = map['jpegBytes'];
    return OnDeviceFrameResult(
      avgLuma: (map['avgLuma'] as num?)?.toDouble() ?? 0.0,
      edgeScore: (map['edgeScore'] as num?)?.toDouble() ?? 0.0,
      inferenceMs: (map['inferenceMs'] as num?)?.toInt() ?? 0,
      detections: rawDets
          .whereType<Map<dynamic, dynamic>>()
          .map(RawOnDeviceDetection.fromMap)
          .toList(),
      jpegBytes: rawJpeg is Uint8List ? rawJpeg : null,
      centerDepthMeters: (map['centerDepthMeters'] as num?)?.toDouble(),
      dropOffDetected: map['dropOffDetected'] == true,
      isDepthActive: map['isDepthActive'] == true,
    );
  }
}

class ArCoreSessionInfo {
  final int textureId;
  final int previewWidth;
  final int previewHeight;
  final bool depthSupported;

  const ArCoreSessionInfo({
    required this.textureId,
    required this.previewWidth,
    required this.previewHeight,
    required this.depthSupported,
  });
}

/// Bridges Flutter live camera stream frames to Android MediaPipe ObjectDetector
/// and optional ARCore Depth API (`DEPTH16` metric distance + drop-off detection).
class OnDeviceVisionService implements OnDeviceDetector {
  static const MethodChannel _channel =
      MethodChannel('org.technocrat.drishti/on_device_vision');
  static const MethodChannel _arChannel =
      MethodChannel('org.technocrat.drishti/arcore_depth');
  static const EventChannel _arFrameChannel =
      EventChannel('org.technocrat.drishti/arcore_depth_frames');

  bool _isAvailable = false;
  bool _isInitialized = false;
  bool _isArCoreActive = false;
  bool _arCorePendingPermission = false;

  @override
  bool get isAvailable => _isAvailable;
  @override
  bool get isArCoreActive => _isArCoreActive;
  @override
  bool get arCorePendingPermission => _arCorePendingPermission;

  Stream<OnDeviceFrameResult>? _arStream;

  @override
  Stream<OnDeviceFrameResult> get arCoreFrameStream {
    _arStream ??= _arFrameChannel
        .receiveBroadcastStream()
        .where((event) => event is Map<dynamic, dynamic>)
        .map((event) => OnDeviceFrameResult.fromMap(event as Map<dynamic, dynamic>))
        .asBroadcastStream();
    return _arStream!;
  }

  Future<bool>? _initializingFuture;

  @override
  Future<bool> initialize() {
    if (_isInitialized) return Future.value(_isAvailable);
    final inFlight = _initializingFuture;
    if (inFlight != null) return inFlight;

    final future = _performInitialize();
    _initializingFuture = future;
    return future.whenComplete(() {
      if (identical(_initializingFuture, future)) {
        _initializingFuture = null;
      }
    });
  }

  Future<bool> _performInitialize() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      _isAvailable = false;
      _isInitialized = true;
      return false;
    }

    try {
      final ok = await _channel.invokeMethod<bool>('initialize');
      _isAvailable = ok == true;
      _isInitialized = _isAvailable;
      debugPrint('[OnDeviceVision] MediaPipe initialized: $_isAvailable');
      return _isAvailable;
    } catch (e) {
      debugPrint('[OnDeviceVision] Unavailable on this platform: $e');
      _isAvailable = false;
      _isInitialized = false;
      return false;
    }
  }

  @override
  Future<OnDeviceFrameResult?> detectFrame(
    CameraImage image, {
    int rotationDegrees = 90,
    bool includeJpeg = false,
  }) async {
    if (!_isAvailable) return null;
    if (image.planes.length < 3) return null;

    try {
      final yPlane = image.planes[0];
      final uPlane = image.planes[1];
      final vPlane = image.planes[2];

      final raw = await _channel.invokeMapMethod<dynamic, dynamic>(
        'detectFromYuvFrame',
        {
          'yBytes': yPlane.bytes,
          'uBytes': uPlane.bytes,
          'vBytes': vPlane.bytes,
          'width': image.width,
          'height': image.height,
          'yRowStride': yPlane.bytesPerRow,
          'uvRowStride': uPlane.bytesPerRow,
          'uvPixelStride': uPlane.bytesPerPixel ?? 1,
          'rotationDegrees': rotationDegrees,
          'includeJpeg': includeJpeg,
        },
      );
      if (raw == null) return null;
      return OnDeviceFrameResult.fromMap(raw);
    } catch (e) {
      debugPrint('[OnDeviceVision] Frame inference error: $e');
      return null;
    }
  }

  @override
  Future<ArCoreSessionInfo?> tryStartArCoreDepth() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final support = await _arChannel.invokeMapMethod<dynamic, dynamic>('checkSupport');
      final arSupported = support?['arCoreSupported'] == true;
      final hasPerm = support?['hasCameraPermission'] != false;
      final depthSupported = support?['depthSupported'] == true;
      _arCorePendingPermission = arSupported && !hasPerm;
      if (!arSupported || !depthSupported) {
        debugPrint('[OnDeviceVision] ARCore Depth unavailable: $support');
        return null;
      }
      _arCorePendingPermission = false;

      final startMap = await _arChannel.invokeMapMethod<dynamic, dynamic>('startSession');
      final textureId = (startMap?['textureId'] as num?)?.toInt();
      if (textureId == null) return null;

      _isArCoreActive = true;
      _isAvailable = true;
      return ArCoreSessionInfo(
        textureId: textureId,
        previewWidth: (startMap?['previewWidth'] as num?)?.toInt() ?? 720,
        previewHeight: (startMap?['previewHeight'] as num?)?.toInt() ?? 960,
        depthSupported: startMap?['depthSupported'] == true,
      );
    } catch (e) {
      debugPrint('[OnDeviceVision] ARCore Depth start failed, falling back to CameraX: $e');
      _isArCoreActive = false;
      return null;
    }
  }

  @override
  Future<void> pauseArCoreSession() async {
    if (!_isArCoreActive) return;
    try {
      await _arChannel.invokeMethod<void>('pauseSession');
    } catch (_) {}
  }

  @override
  Future<void> resumeArCoreSession() async {
    if (!_isArCoreActive) return;
    try {
      await _arChannel.invokeMethod<void>('resumeSession');
    } catch (_) {}
  }

  @override
  Future<void> requestArCoreJpeg() async {
    if (!_isArCoreActive) return;
    try {
      await _arChannel.invokeMethod<void>('requestJpeg');
    } catch (_) {}
  }

  Future<void> stopArCoreSession() async {
    if (!_isArCoreActive) return;
    _isArCoreActive = false;
    try {
      await _arChannel.invokeMethod<void>('stopSession');
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    await stopArCoreSession();
    if (!_isAvailable) return;
    try {
      await _channel.invokeMethod<void>('dispose');
    } catch (_) {}
    _isAvailable = false;
    _isInitialized = false;
  }
}
