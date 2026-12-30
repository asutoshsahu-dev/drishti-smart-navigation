# Changelog

All notable updates to the **Drishti (`smart_navigation`)** Guardian App follow **Semantic Versioning (`MAJOR.MINOR.PATCH+BUILD`)**, synchronized between `pubspec.yaml`, `lib/core/constants/app_version.dart`, and this file.

- **MAJOR (`X.0.0`)**: Breaking architectural shifts or major milestones.
- **MINOR (`1.X.0`)**: Backwards-compatible feature additions or UI/UX enhancements.
- **PATCH (`1.0.X`)**: Bug fixes, hardening, and hotfixes.
- **+BUILD (`+N`)**: Monotonically incremented (`+1` on every update/release).

---

## [1.0.0+1] - 2026-12-01

### Baseline Release
- Reset application versioning to professional Semantic Versioning baseline `1.0.0+1` (`v1.0.0 (1)`).
- Unified attribution branding to `Developed by Team Technocrat` across all screens.
- Configured Android killed-state data-only FCM SOS wake-up (`fullScreenIntent`, lock-screen flags, token sync).
- Updated Home Dashboard scroll behavior (`SliverAppBar` hiding brand header & notification icon together inside `SafeArea`).
- Configured Android Studio & VS Code run profiles with `--dart-define-from-file=.env`.

## [1.0.1+2] - 2026-12-01
- Aligned Vision Assistant 3-column status strip and Quick Safety Actions grid spacing.

## [1.0.2+3] - 2026-12-01
- Upgraded 24 Flutter and Firebase dependencies to latest compatible versions.

## [1.0.3+4] - 2026-12-01
- Replaced Profile navbar tab with Settings and updated SOS icon to crisis alert beacon.

## [1.0.4+5] - 2026-12-01
- Disabled Home Haptics toggle while Smart Cane is offline.

## [1.0.5+6] - 2026-12-01
- Renamed Home Haptics tile to Vibration Motor and triggered instant SYNC_CONFIG command on toggle.

## [1.1.0+7] - 2026-12-01
- Applied Jakob's Law UX upgrades: center thumb-zone Vision CTA in bottom nav, inline profile validation, expandable Danger Zone, iOS-safe back navigation, clear empty-state actions, and hardware command saving feedback.

## [1.2.0+8] - 2026-12-01
- Implemented UI state upgrades inspired by 35 UI/UX States: friendly retry AppErrorState, Unsaved Changes protection dialogs, location permission Settings CTA, command/save timeout guards, and live form re-validation.

## [1.2.1+9] - 2026-12-02
- Aligned firmware/app Firestore rules & contracts (SYNC_CONFIG, ALERT_SENT, phoneNumber), hardened offline SOS timestamps, smoothed heartbeat timeout (8s), fixed multi-cane device selection in FindMyCane/Geofence, and fixed SOS history badges/resolver labels.

## [1.2.2+10] - 2026-12-02
- Upgraded Flutter (flutter_map 8.4.0), Firebase Cloud Functions (firebase-admin 14.5.1 modular SDK, firebase-functions 7.4.0, Node 22), and Android native dependencies.

## [1.2.3+11] - 2026-12-02
- Removed dead uncalled repository methods (getRecentlyActiveDeviceIds, deviceExists, getConfig, sendPasswordResetEmail, updateProfile) and cleaned test stub overrides.

## [1.2.4+12] - 2026-12-02
- Checked Groq API key presence before network reachability in GroqVisionService so missing-key diagnostics stay deterministic offline.

## [1.2.5+13] - 2026-12-02
- Fixed AssistiveVisionScreen bottom overflow on long OCR/mode results, AppBar title truncation, mode chip clipping, full-width scrollable result layout, and pinned bottom action buttons.

## [1.3.0+14] - 2026-12-02
- Upgraded Dark Mode using calibrated tokens (#121417 base, 4-tier lighter surface elevation without glow shadows, softened #E6E8EB/#A0A6AE typography, desaturated #8C9EFF brand accent, and WCAG AA >=4.5:1 contrast verification).

## [1.3.1+15] - 2026-12-02
- Hardened Groq 429 Retry-After cooldown isolation from offline CircuitBreaker, prevented duplicate mode-switch auto-scans, scoped LIVE SCAN badge to obstacle modes, and styled Vision AI cooldown/retry banners.

## [1.3.2+16] - 2026-12-02
- Stabilized ESP32 Wi-Fi/TLS heartbeats and phone clock-skew handling, and fixed obstacle vibration sync/power-rail timing.

## [1.4.0+17] - 2026-12-02
- Added 3-step Guardian onboarding progress indicator (Register -> Sign In -> Pair Cane) with live small-win completion pills on RegisterScreen.

## [1.5.0+18] - 2026-12-02
- Redesigned Create Account into a calm 2-step flow (initially optional phone, later updated to mandatory +91 mobile validation) and progressive password guidance, plus Skip to Homepage preview across onboarding.

## [1.5.1+19] - 2026-12-02
- Cleaned TextButton styling, removed duplicate Create Account headers/clutter, fixed Login password toggle gray disc, fixed Guest Settings leak/Account rows, optimized responsive spacing across screen sizes, and eliminated spinner/network loader delays.

## [1.5.2+20] - 2026-12-02
- Removed unwanted vertical blank space across Welcome, Register, Login, and Pair screens and tuned responsive layouts for all screen sizes.

## [1.5.3+21] - 2026-12-02
- Added automatic Groq Vision 400 JSON recovery and larger OCR token budgets, fixed Hindi 429 cooldown parsing and reset-header tracking, and reduced background TPM burn.

## [1.5.4+22] - 2026-12-02
- Balanced WelcomeScreen vertical rhythm across full screen height to remove the 300px bottom gap while tightening Register and Login footer spacing across all viewport sizes.

## [1.5.5+23] - 2026-12-03
- Replaced raw Firestore document IDs in SOS Emergency History cards with human-readable titles, cane labels, and system auto-timeout formatting.

## [1.5.6+24] - 2026-12-03
- Fixed Family Guardian Circle deduplication/SOS dialog stability, enabled 1s live GPS updates across firmware and app, and eliminated cane Disconnected/Connected TLS jitter.

## [1.5.7+25] - 2026-12-03
- Updated Terms of Service and Privacy Policy in simple everyday English covering v1.5.7 features and high-speed road traffic safety warnings.

## [1.5.8+26] - 2026-12-03
- Fixed Guardian Circle rebuild/flicker glitches, isolated heartbeat vs location clock-skew channels, removed unnecessary 1s full-screen rebuilds, and fixed Vibration Motor switch snap-back.

## [1.5.9+27] - 2026-12-03
- Unique SOS titles, dynamic resolver attribution, device isolation, and 4-digit Guardian Code verification with notifications.

## [1.5.10+28] - 2026-12-03
- Deep firmware & app audit fixes: GPS multi-core mutex, HMAC keep-alive & location bundling, guardian_added route, removed-guardian cleanup, and full unpaired screen isolation.

## [1.5.11+29] - 2026-12-03
- Spark-plan resilience: client-side removed-guardian auto-unpair, ESP32 fallback from HMAC gateway to Firestore REST, and clean firestore.rules helpers.

## [1.5.12+30] - 2026-12-03
- Per-individual-account dynamic ESP32 device auth via NVS self-registration, owner authRequest linking, and clean ownership release on primary unpair.

## [1.5.13+31] - 2026-12-03
- Fix legacy /users document PERMISSION_DENIED on Guardian Code regeneration and device unpair via diff-based isValidUserUpdate rule.

## [1.5.14+32] - 2026-12-03
- Fix Add Another Family Member button / InviteGuardianSheet layout crash caused by AppTheme full-width FilledButton constraint inside Row.

## [1.5.15+33] - 2026-12-03
- Fix signup displayName/phone race with _isSigningUp guard (with mandatory +91 mobile number validation) and clean Edit Profile double-border/phone validation.

## [1.5.16+34] - 2026-12-03
- Fix registration displayName/phone race, clean Edit Profile double borders, and replace cane Battery labels with 5V Powerbank UI wording.

## [1.5.17+35] - 2026-12-03
- Fix Delete Guardian Account complete Firestore + Firebase Auth deletion and in-app password re-authentication.

## [1.5.18+36] - 2026-12-08
- Completed full audit remediation and verification (Wave 1 & 2): hardened Firestore rules (`canManageDeviceSettings`, bounded list element checks, `guardianInvites`, `guardianCodes`, `authRequests`), Cloud Functions HMAC/FCM/geofence validation, and ESP32 interruptible SOS & TLS/queue hardening.
- Fixed secondary guardian profile edit target (`user.uid`), fail-closed `GuardiansNotifier` & management UI gates, non-retryable `resilientStream` error cutoff on `permission-denied`/`unauthenticated`, sign-out/delete cache clearing, Spark auto-unpair propagation, SOS UID acknowledgment, UID-scoped read notifications with `InkWell` accessibility, and dynamic `PairDeviceScreen` telemetry without hardcoded PIN hints.
- Fixed client-server geofence split-brain deduplication & permission gating, `OfflineSyncQueue` metadata retention, `GeofenceScreen` late zone hydration & OSM draggable pin, `LiveMapScreen` timestamped guardian stream, live online ticker & friendly `EmptyState`/`AppErrorState`.
- Fixed `SharedTtsEngine` cancel-race protection, `SpeechGuidanceService` listener preservation & transient Devanagari locale isolation, `GroqVisionService` 400-to-fallback payload retention, `VisionAssistController` frame counting on error, and `AssistiveVisionScreen` `>=48dp` AppBar tap targets.
- Reconciled `DeviceState`/`InMemoryDataStore` defaults, removed personal session email from `.idea/misc.xml`, populated `.planning/phases/` & GSD state, and expanded test coverage to 232 Flutter tests and 12 Cloud Functions tests.

## [1.5.19+37] - 2026-12-08
- Fixed `pubspec.yaml` SDK & package lower bounds for Dart `^3.12.0` / Flutter 3.44.8 compatibility (`go_router`, `firebase_core`, `firebase_auth`, `cloud_firestore`, `google_maps_flutter`, `flutter_local_notifications`, `flutter_map`, `firebase_messaging`, `intl`).
- Fixed `flutter_map` 8.3.2 attribution layer API & unbounded `Row` overflow by switching `LiveMapScreen` and `GeofenceScreen` to `RichAttributionWidget` (`TextSourceAttribution`).
- Refactored `LiveMapScreen` overlay Stack using a responsive `LayoutBuilder` so top distress/stale banners, floating map buttons, and `MapTelemetryOverlay` never collide or overlap, eliminating the `Center on Smart Cane` hit-test obstruction and compact-screen overflow.
- Eliminated unsafe `dynamic` error casts and unguarded JSON casts across `AuthController`, `GroqVisionService`, `OnDeviceVisionService`, and `GeofenceScreen` search/reverse-geocode parsers; fixed `EmergencyAlertService` router lookup safety (`GoRouter.maybeOf`) and unawaited guardian persistence in `CaregiverProfileScreen`; cleared stale ESP32 NVS UID on `EMAIL_EXISTS` fallback.
- Upgraded UI accessibility and WCAG AA (`>= 4.5:1`) contrast across Light/Dark themes (`StatusBadge`, `NotificationCenterSheet`, `AssistiveVisionMode.accentColorFor`, `AppColors.dangerFor`, `CaregiverProfileScreen`, `EditGuardianSheet`, `WelcomeScreen`, `LoginScreen`, `RegisterScreen`, `MultipleGuardiansScreen`, `PairDeviceScreen`, `SosEmergencyScreen`, `AppDialog`, `EmergencyAlertService`, and `GeofenceScreen`), enforcing `48x48dp` minimum tap targets, scrollable dialogs with adaptive `minHeight` action buttons, wrapping emergency header pills at `1.50x` text scale on `320dp` viewports, and Reduce Motion support.
- Added regression tests in `test/audit_regression_test.dart` covering Light/Dark WCAG AA contrast ratios, safe vision JSON accessors, `LiveMapScreen` compact `320x568` `1.50x` overlay stacking, `SosEmergencyScreen` compact `1.50x` layout & `ALERT SENT`/empty-name formatting, and `EmergencyAlertService` scrollable modal & router-safe navigation.

## [1.5.20+38] - 2026-12-08
- Audit fixes: geofence single-fix deduplication and reverse-geocode race guard, guardian SOS banner overflow and async feedback, vision unpaired SOS guard, dark-mode SnackBar contrast, LiveMap SDK guard, and 48dp touch targets

## [1.5.21+39] - 2026-12-09
- Harden Firestore list/guardian rules, fix MapTelemetryOverlay chip wrapping and AppErrorState 320dp layout overflow, resolve PairDeviceScreen ID dialog validation and dispose race, fix dark-mode error contrast and >=48dp touch targets, prevent unauthorized missing-phone edit redirects, bound offline FCM token cleanup timeout, and reset active device ID on sign-out.

## [1.5.22+40] - 2026-12-13 (Final Exhibition Release)
- **Project Closure Milestone:** Formal exhibition examination completed; archived as final build `v1.5.22+40` (`DRISHTI_101` firmware `1.5.0-hardened`) with synchronized build/version documentation in `README.md`, `SECURITY.md`, and `.planning/` records.
- Deep audit fixes: fix ForgotPasswordSheet silent failure masking, add error handling to PairDeviceScreen hardware link approval, improve WCAG AA contrast and empty-state scrolling in NotificationCenterSheet, expand compact 1.50x scaling in QuickActionsGrid/UrgentSosBanner/LegalScreen/SosHistoryScreen/MapTelemetryOverlay/LiveMapScreen, sanitize SOS SnackBar error messages, and complete TalkBack semantics and tooltips across Dashboard, PairDevice, Geofence, Guardians, CaregiverProfile, Notifications, and MapAttributionLayer.

## [1.5.23+41] - 2026-12-30
- Checklist audit hardening: web SEO/legal pages, OG preview, robots/sitemap, CSP/HSTS/cache headers, /api/health, Cloud Functions logging/idempotency/health, CI proxy tests & Dependabot, custom ErrorWidget, PII log scrubbing, reduced-motion auth routes, clickable mailto legal contact, restrained loading indicator, removed BackdropFilter/sparkle icon, bounded Firestore queries & batched deletes.
