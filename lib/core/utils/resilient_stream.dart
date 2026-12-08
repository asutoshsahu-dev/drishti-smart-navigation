import 'dart:async';

/// Wraps a reactive stream factory with last-known value caching, multi-subscriber
/// cached replay, and bounded exponential backoff auto-retry so transient errors
/// never drop UI state or force manual refreshes.
Stream<T> resilientStream<T>(
  Stream<T> Function() createStream, {
  Duration initialBackoff = const Duration(seconds: 1),
  Duration maxBackoff = const Duration(seconds: 10),
  bool Function(Object error)? shouldRetry,
}) {
  late StreamController<T> controller;
  StreamSubscription<T>? upstreamSub;
  Timer? retryTimer;
  T? lastCached;
  bool hasCached = false;
  var backoff = initialBackoff;
  var isCanceled = false;
  var subEpoch = 0;

  late void Function() subscribe;

  void scheduleRetry() {
    retryTimer?.cancel();
    if (isCanceled || controller.isClosed) return;
    final delay = backoff;
    final nextMs = (backoff.inMilliseconds * 2).clamp(
      initialBackoff.inMilliseconds,
      maxBackoff.inMilliseconds,
    );
    backoff = Duration(milliseconds: nextMs);
    retryTimer = Timer(delay, subscribe);
  }

  subscribe = () {
    if (isCanceled || controller.isClosed) return;
    final epoch = ++subEpoch;
    upstreamSub?.cancel();
    upstreamSub = null;
    try {
      final sub = createStream().listen(
        (value) {
          if (epoch != subEpoch || isCanceled || controller.isClosed) return;
          backoff = initialBackoff;
          lastCached = value;
          hasCached = true;
          controller.add(value);
        },
        onError: (Object error, StackTrace stack) {
          if (epoch != subEpoch || isCanceled || controller.isClosed) return;
          if (shouldRetry != null && !shouldRetry(error)) {
            retryTimer?.cancel();
            retryTimer = null;
            hasCached = false;
            lastCached = null;
            controller.addError(error, stack);
            return;
          }
          if (hasCached) {
            controller.add(lastCached as T);
          } else {
            controller.addError(error, stack);
          }
          scheduleRetry();
        },
        onDone: () {
          if (epoch != subEpoch || isCanceled || controller.isClosed) return;
          scheduleRetry();
        },
        cancelOnError: false,
      );
      upstreamSub = sub;
    } catch (error, stack) {
      if (!isCanceled && !controller.isClosed) {
        if (shouldRetry != null && !shouldRetry(error)) {
          retryTimer?.cancel();
          retryTimer = null;
          hasCached = false;
          lastCached = null;
          controller.addError(error, stack);
          return;
        }
        if (hasCached) {
          controller.add(lastCached as T);
        } else {
          controller.addError(error, stack);
        }
        scheduleRetry();
      }
    }
  };

  controller = StreamController<T>.broadcast(
    onListen: () {
      isCanceled = false;
      subscribe();
    },
    onCancel: () {
      isCanceled = true;
      subEpoch++;
      retryTimer?.cancel();
      retryTimer = null;
      upstreamSub?.cancel();
      upstreamSub = null;
    },
  );

  return Stream<T>.multi(
    (subscriber) {
      if (hasCached) {
        subscriber.add(lastCached as T);
      }
      final innerSub = controller.stream.listen(
        subscriber.add,
        onError: subscriber.addError,
        onDone: subscriber.close,
      );
      subscriber.onCancel = innerSub.cancel;
    },
    isBroadcast: true,
  );
}
