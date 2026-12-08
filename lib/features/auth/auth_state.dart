import '../../shared/models/caregiver_user.dart';

enum AuthStatus { initial, loading, authenticated, unauthenticated, error }

class AuthState {
  final AuthStatus status;
  final CaregiverUser? user;
  final String? errorMessage;
  final bool isGuestPreview;
  final bool hasSkippedPairing;
  final bool requiresReauthForDeletion;

  const AuthState({
    this.status = AuthStatus.initial,
    this.user,
    this.errorMessage,
    this.isGuestPreview = false,
    this.hasSkippedPairing = false,
    this.requiresReauthForDeletion = false,
  });

  bool get isLoading => status == AuthStatus.loading;
  bool get isAuthenticated =>
      user != null && status != AuthStatus.unauthenticated;
  bool get hasPairedDevice => user?.hasPairedDevice ?? false;

  AuthState copyWith({
    AuthStatus? status,
    CaregiverUser? user,
    bool clearUser = false,
    String? errorMessage,
    bool? isGuestPreview,
    bool? hasSkippedPairing,
    bool? requiresReauthForDeletion,
  }) {
    return AuthState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      errorMessage: errorMessage,
      isGuestPreview: isGuestPreview ?? this.isGuestPreview,
      hasSkippedPairing: hasSkippedPairing ?? this.hasSkippedPairing,
      requiresReauthForDeletion:
          requiresReauthForDeletion ?? this.requiresReauthForDeletion,
    );
  }
}
