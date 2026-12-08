import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

enum CircuitState { closed, open, halfOpen }

/// Lightweight reachability check preventing long async HTTP timeouts when offline.
class NetworkReachabilityService {
  final Future<bool> Function()? probe;

  NetworkReachabilityService({this.probe});

  Future<bool> hasNetworkReachability({
    String host = 'api.groq.com',
    Duration timeout = const Duration(milliseconds: 1200),
  }) async {
    final customProbe = probe;
    if (customProbe != null) {
      try {
        final reachable = await Future<bool>.sync(
          () => customProbe().then<bool>((ok) => ok),
        ).timeout(timeout, onTimeout: () => false);
        return reachable;
      } catch (_) {
        return false;
      }
    }
    if (kIsWeb) return true;
    try {
      final result = await InternetAddress.lookup(host).timeout(timeout);
      return result.isNotEmpty && result.first.rawAddress.isNotEmpty;
    } catch (_) {
      return false;
    }
  }
}

/// Circuit breaker guarding cloud APIs against cascading timeouts and rate-limit storms.
class CircuitBreaker {
  final String name;
  final int failureThreshold;
  final Duration resetTimeout;
  final DateTime Function() _clock;

  CircuitState _state = CircuitState.closed;
  int _consecutiveFailures = 0;
  DateTime? _openedAt;
  bool _halfOpenProbeInFlight = false;

  CircuitBreaker({
    required this.name,
    this.failureThreshold = 3,
    this.resetTimeout = const Duration(seconds: 25),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  CircuitState get state {
    if (_state == CircuitState.open && _openedAt != null) {
      if (_clock().difference(_openedAt!) >= resetTimeout) {
        _state = CircuitState.halfOpen;
        _halfOpenProbeInFlight = false;
      }
    }
    return _state;
  }

  bool allowRequest() {
    final current = state;
    if (current == CircuitState.closed) {
      return true;
    }
    if (current == CircuitState.halfOpen) {
      if (_halfOpenProbeInFlight) return false;
      _halfOpenProbeInFlight = true;
      return true;
    }
    return false;
  }

  void recordSuccess() {
    _consecutiveFailures = 0;
    _openedAt = null;
    _halfOpenProbeInFlight = false;
    _state = CircuitState.closed;
  }

  void recordFailure({bool openImmediately = false}) {
    _halfOpenProbeInFlight = false;
    _consecutiveFailures++;
    if (openImmediately ||
        _state == CircuitState.halfOpen ||
        _consecutiveFailures >= failureThreshold) {
      _state = CircuitState.open;
      _openedAt = _clock();
    }
  }
}
