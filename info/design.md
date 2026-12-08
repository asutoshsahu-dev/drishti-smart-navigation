# Design Document Archive (Consolidated into Root `design.md`)

## Smart Navigation Stick — Mobile App Design Reference

**Project ID:** `DRISHTI_101`
**Document version:** 1.2
**Date:** December 2026
**Status:** Mobile UX & Compliance Archive — **Canonical color, typography, elevation, and component tokens live in root [`design.md`](../design.md) and `lib/app/theme/`** (`#2563EB` Deep Indigo / `#60A5FA` dark, `#F6F7F9` Milk White, `#0F1115`–`#2A2F3A` Elevated Slate Dark, `#DC2626` Alert Red). Outdated web landing-page/SEO/cookie-banner sections removed because no `web/` surface exists in scope.
**Related documents:** [`prd.md`](./prd.md), [`../design.md`](../design.md)

---

## 1. Design Vision

Create a calm, trustworthy, accessible Android mobile interface for caregivers and blind/low-vision users of `DRISHTI_101`. Shadows are strictly decorative in Light Mode (`0 4px 12px rgba(0,0,0,0.04)`) and replaced by tonal surface stepping (`#181B20` -> `#22262E` -> `#2A2F3A`) with `1.0dp` perimeter borders in Dark Mode (`lib/core/widgets/neumorphic_card.dart`).

### 1.1 Design Principles

- **Safety before decoration:** SOS, location freshness, obstacle/wet-ground warnings, and contact actions must be immediately recognizable.
- **Accessible by default:** WCAG AA (`>= 4.5:1`) contrast, `>= 48x48dp` touch targets, TalkBack semantics, and system text scaling up to `1.50x` (`lib/app/app.dart`).
- **Calm and reassuring:** Reserve Alert Red (`#DC2626` / `#F87171`) strictly for active SOS, critical errors, and destructive/offline alerts.
- **Honest status:** Distinguish live, stale, unavailable, pending, and confirmed telemetry; never fabricate battery percentages on a `5V USB Powerbank`.

---

## 2. Mobile Surfaces and Navigation

Primary 5-slot bottom navigation (`lib/features/dashboard/presentation/dashboard_screen.dart`):

| Slot | Main Content |
| :--- | :--- |
| **Home** | Cane status (`ONLINE`/`STALE`/`OFFLINE`), `5V USB Powerbank` state, latest location, Safe Zone summary, hardware toggles (`Vibration`, `Find My Cane`, thresholds), quick SOS banner |
| **Live Map** | Dual-engine map (`flutter_map` OSM/CARTO/OpenTopoMap + `google_maps_flutter`), GPS accuracy/speed, stale banner, 24h route history, recenter & directions |
| **Vision** *(Center Thumb-Zone CTA)* | Unauthenticated blind-user Assistive Vision (MediaPipe TFLite, optional ARCore depth, Groq VLM, English/Hindi TTS & haptics) |
| **Safety** | Safe-zone geofence map/radius configuration (`< 25m` accuracy, `30m` hysteresis, 2-fix debounce), Guardian Circle (`4-digit` codes & roles) |
| **Settings** | Guardian profile, paired canes & hardware `authRequests`, theme/language toggles, privacy/terms, password-confirmed account deletion |

The SOS emergency alert (`/sos`) preempts routine telemetry via high-priority notification, full-screen intent, TTS, vibration, and modal overlay.

---

## 3. Canonical Visual Tokens (Summary)

Refer to root [`design.md`](../design.md) for the complete YAML token specification. Implemented `AppColors` / `AppTypography` summary:

| Token | Light | Dark | Role |
| :--- | :--- | :--- | :--- |
| `appBg` | `#F6F7F9` | `#0F1115` | Scaffold canvas |
| `surface` | `#FFFFFF` | `#181B20` | Primary cards (`18px` radius) |
| `surfaceRaised` | `#FFFFFF` | `#22262E` | Dialogs / navigation bars |
| `surfaceSheet` | `#FFFFFF` | `#2A2F3A` | Bottom sheets / snackbars |
| `surfaceInset` | `#F1F3F6` | `#0C0E12` | Input wells (`14px` radius) |
| `primary` | `#2563EB` | `#60A5FA` | Brand actions & selection (`#93C5FD` hover) |
| `danger` | `#DC2626` | `#F87171` | SOS & destructive actions only |
| `success` | `#15803D` | `#4ADE80` | Online / safe zone verified |
| `warning` | `#B45309` | `#FBBF24` | Caution / stale state |

---

## 4. Core Mobile Screen Specifications

### 4.1 Home Dashboard
- Header with `DrishtiLogoMark`, selected device switcher, and notification center badge.
- `DeviceStatusCard`: Online/Stale/Offline `StatusBadge`, `5V USB Powerbank` mode, last heartbeat, water/obstacle telemetry, config version.
- `LatestLocationCard`: Address/coordinates, freshness age, accuracy (`±m`), `View Live Map`.
- `UrgentSosBanner` / `SecondSenseCard`: SOS preemption, hardware toggles, and `Find My Cane` command feedback (`PENDING` -> `COMPLETED`/`EXPIRED`).

### 4.2 Live Map
- Occupies primary viewport with clear cane marker, safe-zone circle, `StaleLocationBanner`, `MapTelemetryOverlay` (`accuracyMeters`, `speedKph`, online age), 24h breadcrumb selector, and accessible recenter/directions actions.

### 4.3 Safety & Safe Zones
- Circular geofence center/radius selector (`>= 10m`..`50km`) editable by Primary Owner and non-`emergencyOnly` guardians with settings permission.

### 4.4 SOS Emergency Screen
- High-contrast danger header, event timestamp, `alertSent`..`resolved` status stepper, cane/location coordinates, `accuracyMeters`, location age, in-card `tel:` Call button, Google Maps directions, and Acknowledge / Responding / Resolve actions (with confirmation).

### 4.5 Device Diagnostics & Sensor Settings
- Threshold selector (`40 cm` / `80 cm` / `120 cm`), Sound & Vibration toggles, `activeConfigVersion`, and `Find My Cane` bounded command lifecycle.

---

## 5. Responsive & Accessibility Requirements

- **Viewports:** Verified down to `320px` width without horizontal overflow (`test/responsive_layout_test.dart`), honoring safe-area insets and `1.50x` text scaling.
- **Screen Readers & Reduced Motion:** TalkBack labels/roles/values (`customSemanticsActions` in Vision Assist), `MediaQuery.disableAnimationsOf(context)` support in skeleton/loading animations, and multi-sensory status cues (color + label + icon/shape + TTS/haptics).

---

## 6. Privacy, Legal, and Release Checklist

- **Legal Disclosures (`lib/features/legal/`):** Plain-English Privacy Policy & Terms of Service (`support@drishti.app`), explaining unauthenticated Vision Assist, adaptive GPS, `5V USB Powerbank`, `+91` registration, password-confirmed account deletion, and explicit disclaimers that SOS alerts paired family guardians only (not `112`/`108`/`911`).
- **Secrets & TLS:** Runtime `--dart-define-from-file=.env` only (zero bundled `.env`, service-account JSONs, or signing keys); HTTPS/TLS across all endpoints.
- **Verification Gate (`test/theme_and_widgets_test.dart`):** Automated WCAG AA contrast (`>= 4.5:1`), elevation ladder luminance ordering, `1.35x` scaling, and `pubspec.yaml` / `AppVersion` SemVer synchronization checks.
