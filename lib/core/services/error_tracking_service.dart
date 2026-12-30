import 'package:flutter/foundation.dart';

/// Drishti Error Tracking & Exception Reporting Service
///
/// Captures unhandled Flutter exceptions, async errors, and diagnostic breadcrumbs
/// in an in-memory ring buffer. Note: Crashlytics/Sentry transport is not bundled.
class ErrorTrackingService {
  static final ErrorTrackingService _instance =
      ErrorTrackingService._internal();
  factory ErrorTrackingService() => _instance;
  ErrorTrackingService._internal();

  final List<String> _breadcrumbs = [];
  static const int _maxBreadcrumbs = 30;

  List<String> get breadcrumbs => List.unmodifiable(_breadcrumbs);

  void _appendBreadcrumb(String entry) {
    if (_breadcrumbs.length >= _maxBreadcrumbs) {
      _breadcrumbs.removeAt(0);
    }
    _breadcrumbs.add(entry);
  }

  /// Records a diagnostic breadcrumb leading up to an error.
  void addBreadcrumb(String message) {
    _appendBreadcrumb('[${DateTime.now().toIso8601String()}] $message');
    if (kDebugMode) {
      debugPrint('[Breadcrumb] $message');
    }
  }

  static final RegExp _emailPattern =
      RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}');
  static final RegExp _phonePattern = RegExp(r'\+?\d[\d\s\-()]{8,}\d');
  static final RegExp _bearerPattern =
      RegExp(r'Bearer\s+[A-Za-z0-9\-._~+/]+=*', caseSensitive: false);

  static String _scrubPii(String input) {
    return input
        .replaceAll(_bearerPattern, 'Bearer [REDACTED]')
        .replaceAll(_emailPattern, '[EMAIL_REDACTED]')
        .replaceAll(_phonePattern, '[PHONE_REDACTED]');
  }

  /// Reports an exception with an optional stack trace.
  void recordError(
    dynamic exception,
    StackTrace? stack, {
    String? reason,
    bool fatal = false,
  }) {
    final prefix = fatal ? 'FATAL' : 'ERROR';
    final safeMessage = _scrubPii(exception.toString());
    _appendBreadcrumb(
      '[${DateTime.now().toIso8601String()}] $prefix${reason != null ? ' ($reason)' : ''}: $safeMessage',
    );
    if (kDebugMode) {
      debugPrint('[ErrorTracker][$prefix] Error recorded: $safeMessage');
      if (reason != null) debugPrint('   Reason: $reason');
      if (stack != null) debugPrint('   Stack: $stack');
    } else {
      // No external crash backend wired; keep concise scrubbed release console signal.
      debugPrint('[ErrorTracker][$prefix] ${reason ?? 'Unhandled'}: $safeMessage');
    }
  }

  /// Hook to attach to FlutterError.onError and PlatformDispatcher.onError.
  void initialize() {
    FlutterError.onError = (FlutterErrorDetails details) {
      recordError(
        details.exception,
        details.stack,
        reason: details.context?.toString(),
        fatal: false,
      );
      FlutterError.presentError(details);
    };

    PlatformDispatcher.instance.onError = (error, stack) {
      recordError(error, stack, reason: 'PlatformDispatcher', fatal: true);
      // Do not suppress uncaught async crashes in release builds without a crash backend.
      return kDebugMode;
    };
  }
}
