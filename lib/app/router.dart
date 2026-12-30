import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/services/fcm_push_service.dart';
import '../core/widgets/not_found_screen.dart';
import '../features/auth/auth_controller.dart';
import '../features/auth/auth_state.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/pair_device_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/welcome_screen.dart';
import '../features/dashboard/presentation/dashboard_screen.dart';
import '../features/geofence/presentation/geofence_screen.dart';
import '../features/guardians/presentation/multiple_guardians_screen.dart';
import '../features/legal/presentation/legal_screen.dart';
import '../features/legal/presentation/privacy_policy_screen.dart';
import '../features/legal/presentation/terms_of_service_screen.dart';
import '../features/profile/presentation/caregiver_profile_screen.dart';
import '../features/sos/presentation/sos_emergency_screen.dart';
import '../features/sos/presentation/sos_history_screen.dart';
import '../features/tracking/presentation/live_map_screen.dart';
import '../features/vision_assist/presentation/assistive_vision_screen.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

CustomTransitionPage<void> _buildSmoothAuthPage(
  GoRouterState state,
  Widget child,
) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    child: child,
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
        return child;
      }
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.04, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

/// Listenable that notifies GoRouter ONLY when authentication status or
/// paired device status actually changes, preventing unwanted router recreation
/// or navigation resets on transient states (e.g. loading, error messages).
class AuthRouterNotifier extends ChangeNotifier {
  final Ref _ref;

  AuthRouterNotifier(this._ref) {
    _ref.listen<AuthState>(
      authControllerProvider,
      (previous, next) {
        if (previous?.isAuthenticated != next.isAuthenticated ||
            previous?.hasPairedDevice != next.hasPairedDevice ||
            previous?.isGuestPreview != next.isGuestPreview ||
            previous?.hasSkippedPairing != next.hasSkippedPairing) {
          notifyListeners();
        }
      },
    );
  }
}

final authRouterNotifierProvider = Provider<AuthRouterNotifier>((ref) {
  final notifier = AuthRouterNotifier(ref);
  ref.onDispose(notifier.dispose);
  return notifier;
});

final routerProvider = Provider<GoRouter>((ref) {
  final notifier = ref.watch(authRouterNotifierProvider);
  final initialAuthState = ref.read(authControllerProvider);
  final canUsePendingAtBoot =
      initialAuthState.isAuthenticated && initialAuthState.hasPairedDevice;
  final pendingLaunchRoute =
      canUsePendingAtBoot ? FcmPushService().consumePendingRoute() : null;
  final authedInitialRoute =
      (pendingLaunchRoute != null && pendingLaunchRoute.isNotEmpty)
          ? pendingLaunchRoute
          : '/dashboard';

  final router = GoRouter(
    navigatorKey: rootNavigatorKey,
    refreshListenable: notifier,
    initialLocation: initialAuthState.isAuthenticated
        ? ((!initialAuthState.hasPairedDevice &&
                !initialAuthState.hasSkippedPairing)
            ? '/pair-device'
            : authedInitialRoute)
        : (initialAuthState.isGuestPreview ? '/dashboard' : '/welcome'),
    debugLogDiagnostics: false,
    errorBuilder: (context, state) =>
        NotFoundScreen(uri: state.uri.toString()),
    redirect: (BuildContext context, GoRouterState state) {
      final authState = ref.read(authControllerProvider);
      final path = state.uri.path;

      // 1. Allow public routes without login (Legal disclosures & Blind User Vision Assist)
      if (path == '/privacy' ||
          path == '/terms' ||
          path == '/legal' ||
          path == '/vision' ||
          path == '/vision/camera') {
        return null;
      }

      final isAuthenticated = authState.isAuthenticated;
      final isAuthRoute =
          path == '/welcome' ||
          path == '/login' ||
          path == '/register';

      // 2. Unauthenticated user trying to access private route
      if (!isAuthenticated) {
        if (authState.isGuestPreview) {
          // Guest preview may only view auth/welcome routes and the read-only /dashboard preview.
          return (isAuthRoute || path == '/dashboard') ? null : '/welcome';
        }
        return isAuthRoute ? null : '/welcome';
      }

      // 3. Authenticated user trying to access login/register/welcome
      if (isAuthRoute) {
        if (!authState.hasPairedDevice && !authState.hasSkippedPairing) {
          return '/pair-device';
        }
        final pending = FcmPushService().consumePendingRoute();
        return (pending != null && pending.isNotEmpty) ? pending : '/dashboard';
      }

      // 4. Authenticated user MUST pair a device before accessing protected routes
      // unless they chose to skip pairing for now and explore the dashboard.
      if (!authState.hasPairedDevice &&
          !authState.hasSkippedPairing &&
          path != '/pair-device') {
        return '/pair-device';
      }

      // Consume any cold-start notification route once authenticated & paired.
      final pending = FcmPushService().consumePendingRoute();
      if (pending != null && pending.isNotEmpty && path == '/dashboard') {
        return pending;
      }

      // 5. Authenticated & paired Guardian: allow dashboard, SOS, map, profile, etc.
      return null;
    },
    routes: [
      GoRoute(
        path: '/',
        redirect: (context, state) => '/dashboard',
      ),
      GoRoute(
        path: '/welcome',
        pageBuilder: (context, state) =>
            _buildSmoothAuthPage(state, const WelcomeScreen()),
      ),
      GoRoute(
        path: '/login',
        pageBuilder: (context, state) {
          final extraEmail = state.extra is String ? state.extra as String : null;
          final registeredEmail =
              extraEmail ?? state.uri.queryParameters['registeredEmail'];
          return _buildSmoothAuthPage(
            state,
            LoginScreen(initialEmail: registeredEmail),
          );
        },
      ),
      GoRoute(
        path: '/register',
        pageBuilder: (context, state) =>
            _buildSmoothAuthPage(state, const RegisterScreen()),
      ),
      GoRoute(
        path: '/pair-device',
        pageBuilder: (context, state) =>
            _buildSmoothAuthPage(state, const PairDeviceScreen()),
      ),
      GoRoute(
        path: '/dashboard',
        builder: (context, state) => const DashboardScreen(),
      ),
      GoRoute(path: '/map', builder: (context, state) => const LiveMapScreen()),
      GoRoute(
        path: '/sos',
        builder: (context, state) => const SosEmergencyScreen(),
      ),
      GoRoute(
        path: '/sos/history',
        builder: (context, state) => const SosHistoryScreen(),
      ),
      GoRoute(
        path: '/safety',
        builder: (context, state) => const GeofenceScreen(),
      ),
      GoRoute(
        path: '/profile/caregiver',
        builder: (context, state) => const CaregiverProfileScreen(),
      ),
      GoRoute(
        path: '/profile',
        redirect: (context, state) => '/profile/caregiver',
      ),
      GoRoute(
        path: '/guardians',
        builder: (context, state) => const MultipleGuardiansScreen(),
      ),
      GoRoute(
        path: '/vision',
        builder: (context, state) => AssistiveVisionScreen(
          initialMode: state.uri.queryParameters['mode'],
        ),
      ),
      GoRoute(
        path: '/vision/camera',
        builder: (context, state) => AssistiveVisionScreen(
          initialMode: state.uri.queryParameters['mode'],
        ),
      ),
      GoRoute(
        path: '/privacy',
        builder: (context, state) => const PrivacyPolicyScreen(),
      ),
      GoRoute(
        path: '/terms',
        builder: (context, state) => const TermsOfServiceScreen(),
      ),
      GoRoute(
        path: '/legal',
        builder: (context, state) => LegalScreen(
          initialTabIndex: state.uri.queryParameters['tab'] == 'terms' ? 1 : 0,
        ),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});
