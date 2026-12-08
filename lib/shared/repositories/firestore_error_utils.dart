import 'package:cloud_firestore/cloud_firestore.dart';

/// Returns true when a Firestore error represents an authentication or
/// authorization denial that cannot succeed on blind retry.
bool isNonRetryableFirestoreError(Object error) {
  return error is FirebaseException &&
      (error.code == 'permission-denied' || error.code == 'unauthenticated');
}

/// Predicate for `resilientStream` so Firestore permission and auth errors
/// surface immediately instead of replaying stale cache indefinitely.
bool isRetryableFirestoreError(Object error) =>
    !isNonRetryableFirestoreError(error);
