# Coding Conventions

**Analysis Date:** 2026-12-06

## Naming Patterns

**Files:**
- Dart source files: `snake_case.dart` (`device_status_card.dart`, `firestore_device_repository.dart`).
- Test files: `<feature_or_phase>_test.dart` in `test/` (`auth_flow_test.dart`, `geofence_test.dart`).
- Kotlin native plugins: `PascalCase.kt` (`OnDeviceVisionPlugin.kt`, `ArCoreDepthPlugin.kt`).

**Functions:**
- `camelCase` for methods and top-level helpers (`watchActiveSosEvents`, `handleProximityAlert`).
- Private helper methods and widget builders prefixed with `_` (`_fetchCaregiverProfile`, `_buildCameraPreview`).

**Variables & Constants:**
- `camelCase` for locals/fields; `private` members prefixed with `_`.
- Dart static constants use `lowerCamelCase` (`AppColors.primary500`, `EnvConfig.defaultGroqVisionModel`, `AppVersion.buildNumber`).
- C/C++ firmware macros use `UPPER_SNAKE_CASE` (`PIN_ULTRASONIC_TRIG`, `DEFAULT_OBSTACLE_THRESHOLD_CM`).

**Types:**
- `PascalCase` for classes, mixins, and enums (`CaregiverUser`, `AppButtonVariant`, `VisionAssistState`).
- Enum values use `camelCase` in Dart (`SosStatus.alertSent`, `CommandType.findMyCane`) and `UPPER_SNAKE_CASE` strings in Firestore (`'ALERT_SENT'`, `'SYNC_CONFIG'`).

## Code Style

**Formatting:**
- Standard `dart format` 2-space indentation; single quotes (`'`) preferred for Dart strings.
- Trailing commas used on multi-line widget trees and parameter lists.

**Linting:**
- Configured via `analysis_options.yaml` (`include: package:flutter_lints/flutter.yaml`).
- Excludes `build/**`, `android/**`, `ios/**`, `web/**`, `windows/**`, `macos/**`, `linux/**`.
- Run with `flutter analyze --no-pub` (currently passes with 0 issues).

## Design System & UI Conventions

**Design Contract (`design.md`):**
- Palette & Tokens: Defined in `lib/app/theme/app_colors.dart`, `lib/app/theme/app_typography.dart`, `lib/app/theme/app_theme.dart` and synchronized with `design.md` (`Deep Indigo #2563EB / #60A5FA`, Milk White `#F6F7F9`, Elevated Slate Dark `#0F1115`–`#2A2F3A`, `Alert Red #DC2626`).
- Reusable Primitives: `NeumorphicCard`, `AppButton`, `StatusBadge`, `EmptyState`, `LoadingSkeleton`, `AppDialog` under `lib/core/widgets/`.
- Named Design Rules (`design.md`):
  - **Red Means Emergency:** Reserve Alert Red strictly for active SOS, critical disconnects, and irreversible destructive actions.
  - **Border-Backed Neumorphism:** Pair soft shadows with explicit `1.0–1.5dp` perimeter borders.
  - **Touch Targets & Scaling:** Target `>= 48x48 dp` interactive touch boxes and honor system text scaling.

## Import Organization

**Order:**
1. Dart SDK imports (`dart:async`, `dart:convert`, `dart:math`).
2. Flutter / third-party package imports (`package:flutter/...`, `package:flutter_riverpod/...`, `package:cloud_firestore/...`).
3. Relative project imports (`../../shared/models/...`, `../auth_controller.dart`).

**Grouping:**
- Blank line between SDK/package imports and local relative imports.
- **Riverpod 3.x:** `flutter_riverpod: ^3.4.3` is used throughout via `Notifier`, `NotifierProvider`, `Provider`, and `.autoDispose` providers (zero `package:flutter_riverpod/legacy.dart` imports).

**Path Aliases:**
- None used inside `lib/` (relative imports throughout); tests use `package:smart_navigation/...`.

## Error Handling

**Patterns:**
- Repositories/services wrap platform and network operations in `try/catch`, returning structured results (`VisionAnalysisResult`, `VisionModeResult`) or rethrowing sanitized domain errors in `AuthController`.
- Avoid bare `catch (_) {}` blocks in data writes (observed in `firestore_emergency_repository.dart`, `auth_storage_service.dart`, `app_language.dart`), as they obscure Firestore permission and network failures.
- Widget async handlers should always verify `if (!mounted) return;` (for `State`) or `if (!context.mounted) return;` before using `BuildContext` or `WidgetRef` after an `await`.

## Logging

**Framework:**
- `debugPrint(...)` (standard Flutter Foundation logger, stripped/gated with `kDebugMode` in `ErrorTrackingService`).
- Bracketed subsystem prefixes are standard (`[FirebaseAuthRepository]`, `[GroqVision]`, `[EnvConfig]`, `[SpeechGuidanceService]`).

## Comments & Documentation

**Patterns:**
- Triple-slash `///` docstrings on public classes, repository methods, providers, and configuration flags.
- Section divider comments (`// ===...===`) in theme, firmware, and Firestore rules files.

## Model Serialization Conventions

- Domain models implement `toMap()`, `factory Model.fromMap(Map<String, dynamic> map, {String? id})`, and `copyWith(...)`.
- Firestore timestamps use `Timestamp.fromDate(...)` on write and shared `parseModelTimestamp` / `parseNullableModelTimestamp` helpers (`lib/shared/models/model_utils.dart`) accepting `Timestamp`, `DateTime`, ISO-8601 `String`, `int` (ms), or Firestore REST `{timestampValue: ...}` maps on read.
- **Prescriptive guidance for edits:** Prefer `Notifier` over `legacy.dart`, use safe type checks (`is num`, `is bool`, `?.toString()`) instead of unsafe `as` casts in `fromMap`, implement `operator ==`/`hashCode` on immutable models watched in streams, and match enum string serialization (`SYNC_CONFIG`, `ALERT_SENT`) exactly to `firestore.rules`.

---

*Convention analysis updated: 2026-12-06*
