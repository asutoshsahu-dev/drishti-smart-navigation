---
name: Drishti Smart Navigation
description: Assistive white cane telemetry and caregiver emergency companion
colors:
  # Canonical Implemented Palette — Deep Indigo, Milk White, & Deep Slate Dark Ladder
  # Brand accent is distinct from emergency red. Never use color as the sole status cue.
  primary: "#2563EB"
  primary-hover: "#1D4ED8"
  primary-light: "#DBEAFE"
  primary-dark: "#60A5FA"
  primary-dark-hover: "#93C5FD"
  on-primary: "#FFFFFF"
  on-primary-dark: "#0F1115"

  # Semantic status colors (Alert Red reserved exclusively for SOS & errors)
  danger: "#DC2626"
  danger-light: "#FEF2F2"
  danger-border: "#DC2626"
  success: "#15803D"
  success-light: "#ECFDF5"
  success-border: "#15803D"
  warning: "#B45309"
  warning-light: "#FFFBEB"
  warning-border: "#B45309"
  info: "#0F766E"
  info-light: "#F0FDFA"
  info-border: "#0F766E"
  neutral-status: "#5A6270"

  # Light theme — Milk White
  app-bg-light: "#F6F7F9"
  surface-light: "#FFFFFF"
  surface-inset-light: "#F1F3F6"
  card-border-light: "#0F000000"
  text-primary-light: "#111827"
  text-secondary-light: "#4B5563"
  text-tertiary-light: "#5A6270"

  # Dark theme — Elevated Slate Ladder
  app-bg-dark: "#0F1115"
  surface-dark: "#181B20"
  surface-raised-dark: "#22262E"
  surface-sheet-dark: "#2A2F3A"
  surface-inset-dark: "#0C0E12"
  card-border-dark: "#14FFFFFF"
  text-primary-dark: "#F3F4F6"
  text-secondary-dark: "#D1D5DB"
  text-tertiary-dark: "#9CA3AF"

typography:
  display:
    fontFamily: "Roboto, Segoe UI, -apple-system, sans-serif"
    fontSize: "28px"
    fontWeight: 700
    lineHeight: 1.2
    letterSpacing: "-0.4px"
  headline:
    fontFamily: "Roboto, Segoe UI, -apple-system, sans-serif"
    fontSize: "20px"
    fontWeight: 700
    lineHeight: 1.25
    letterSpacing: "-0.25px"
  title:
    fontFamily: "Roboto, Segoe UI, -apple-system, sans-serif"
    fontSize: "16px"
    fontWeight: 600
    lineHeight: 1.3
    letterSpacing: "-0.15px"
  body:
    fontFamily: "Roboto, Segoe UI, -apple-system, sans-serif"
    fontSize: "16px"
    fontWeight: 400
    lineHeight: 1.5
    letterSpacing: "0px"
  label:
    fontFamily: "Roboto, Segoe UI, -apple-system, sans-serif"
    fontSize: "12px"
    fontWeight: 600
    lineHeight: 1.3
    letterSpacing: "0.2px"
rounded:
  sm: "8px"
  md: "14px"
  lg: "16px"
  xl: "18px"
  pill: "9999px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "14px"
  lg: "16px"
  xl: "20px"
  xxl: "24px"
components:
  button-primary:
    backgroundColor: "{colors.primary}"
    textColor: "{colors.on-primary}"
    rounded: "{rounded.lg}"
    padding: "14px 20px"
    height: "52px"
  button-primary-dark:
    backgroundColor: "{colors.primary-dark}"
    textColor: "{colors.on-primary-dark}"
    rounded: "{rounded.lg}"
    padding: "14px 20px"
    height: "52px"
  button-danger:
    backgroundColor: "{colors.danger}"
    textColor: "#FFFFFF"
    rounded: "{rounded.lg}"
    padding: "14px 20px"
    height: "52px"
  button-secondary:
    backgroundColor: "{colors.surface-inset-light}"
    textColor: "{colors.text-primary-light}"
    rounded: "{rounded.lg}"
    padding: "14px 20px"
    height: "52px"
  card-neumorphic:
    backgroundColor: "{colors.surface-light}"
    textColor: "{colors.text-primary-light}"
    rounded: "{rounded.xl}"
    padding: "18px 18px"
---

# Design System: Drishti Smart Navigation

## Overview

**Creative North Star: "Tactile Assurance"**

Drishti is an assistive companion app for guardians and visually impaired users of the `DRISHTI_101` smart cane. The interface is designed for safety-critical use: certainty, legibility, predictable interaction, and rapid access to physical assistance take priority over decoration. The implemented visual identity pairs **Calm Deep Indigo (`#2563EB` / `#60A5FA`)** on **Milk White (`#F6F7F9`)** surfaces and an **Elevated Slate Dark Ladder (`#0F1115` → `#181B20` → `#22262E` → `#2A2F3A`)** with **Alert Red (`#DC2626` / `#F87171`)** strictly isolated to active SOS emergencies and critical failures.

The design retains a disciplined, border-backed Neumorphic treatment for tactile depth. Shadows are decorative support only; structural borders, labels, icons, and text establish the actual boundaries and meanings of controls. The visual hierarchy separates routine telemetry from caution and emergency states. Deep Indigo identifies brand actions, while Alert Red is reserved exclusively for genuine danger and SOS events.

**Accessibility priority:** The app must remain understandable when a person cannot distinguish colors, cannot see the screen clearly, or cannot look at the screen at all. Blind-user workflows therefore require screen-reader semantics, spoken feedback, and distinct haptic feedback; the palette is not a substitute for those channels.

**Visual Anti-References (Strictly Banned):**
- Inaccessible low-contrast Neumorphism: unoutlined gray-on-gray controls, embossed body text, and faint shadows without definitive boundaries.
- Using Indigo, amber, green, or red as the only way to communicate a state.
- Non-actionable clutter: decorative badge clusters that do not convey device health or navigation status.

**Key Characteristics:**
- **Mode:** Operate — scan telemetry, verify safety, support navigation, and execute emergency interventions.
- **Primary identity:** Milk White (`#F6F7F9`), Pure White (`#FFFFFF`), Deep Indigo (`#2563EB` / `#60A5FA` dark), and Elevated Slate Dark (`#0F1115`–`#2A2F3A`).
- **Surface feel:** Calm, tactile cards on a cool Milk White canvas; tonal dark elevation ladder (`#0F1115` → `#181B20` → `#22262E` → `#2A2F3A`) without pure-black background clipping.
- **Affordance:** Generous touch targets (at least `48 × 48 dp`), strong labels, visible boundaries, and predictable button placement.
- **Interaction channels:** Visual, screen-reader, spoken, and haptic feedback must reinforce rather than contradict one another.

---

## Colors

### Primary Brand — Calm Deep Indigo (`lib/app/theme/app_colors.dart`)

The primary brand accent is **Deep Indigo** (`#2563EB` light, `#60A5FA` dark). Do not use Alert Red as a general brand accent.

- **Deep Indigo** (`#2563EB`): Primary light-theme brand action, selected navigation indicator, and non-emergency CTAs (`#FFFFFF` foreground provides `>= 4.5:1` contrast).
- **Deep Indigo Hover** (`#1D4ED8`): Pressed or hover state for light-theme primary actions.
- **Deep Indigo Tint** (`#DBEAFE`): Soft selected surfaces and selected chips in light mode.

### Dark-Theme Brand Variant

- **Deep Indigo Dark** (`#60A5FA`): Desaturated primary action and accent on dark cards; pair with `#0F1115` (`AppColors.onPrimaryDark`) for solid button fills (`>= 4.5:1` WCAG AA contrast).
- **Deep Indigo Dark Hover** (`#93C5FD`): Hover/highlight state in dark mode.

### Status & Telemetry Feedback

Status colors are semantic and separate from the brand accent. A status must always include a readable text label and a meaningful icon or shape.

- **Emergency / Critical Danger** (`#DC2626` / `#F87171` dark, surface `#FEF2F2` / `#281619`): Active SOS, immediate danger, or critical failures. Reserved strictly for urgent states and destructive actions.
- **Success / Operational** (`#15803D` / `#4ADE80` dark, surface `#ECFDF5` / `#13261D`): Cane online, sensor operating normally, safe zone verified.
- **Warning / Caution** (`#B45309` / `#FBBF24` dark, surface `#FFFBEB` / `#282012`): Obstacle caution, stale GPS, or geofence breach warning.
- **Information / Teal Assist** (`#0F766E` / `#2DD4BF` dark, surface `#F0FDFA` / `#132526`): Neutral information and non-urgent assistive notices.

### Neutrals — Light & Dark Elevation Ladder

- **Light Canvas / Surface / Inset**: `#F6F7F9` (`appBgLight`) → `#FFFFFF` (`surfaceLight`) → `#F1F3F6` (`surfaceInsetLight`); primary text `#111827`, secondary `#4B5563`, tertiary `#5A6270`.
- **Dark Elevation Ladder**: `#0F1115` (`appBgDark`) → `#181B20` (`surfaceDark`) → `#22262E` (`surfaceRaisedDark`) → `#2A2F3A` (`surfaceSheetDark`), inset `#0C0E12`; off-white primary text `#F3F4F6`, secondary `#D1D5DB`, tertiary `#9CA3AF`.

### Named Rules

**The Indigo Is Brand Rule.** Deep Indigo identifies Drishti branding and routine actions, keeping Emergency Red unmistakably distinct.

**The Red Means Emergency Rule.** Alert Red (`#DC2626`) is reserved for active SOS, immediate danger, and genuinely critical safety failures.

**The Warning Is Not Emergency Rule.** Amber communicates caution or degraded conditions that require attention before becoming emergencies.

**The Emergency Preemption Rule.** During active SOS, routine telemetry yields visual priority to SOS status, live location and accuracy, guardian contact actions, and acknowledgement/resolution controls.

---

## Typography

**Display & Body Stack:** `Roboto` primary with fallback `Segoe UI, -apple-system, Roboto, sans-serif` (`lib/app/theme/app_typography.dart`)  
**Character:** Clean, functional, and highly legible. Prefer system-native sans-serif typefaces to avoid font-loading delays and preserve reliable rendering on low-spec Android devices.

### Hierarchy

- **Display Large** (Bold 700, 28px, line-height 1.2, letter-spacing -0.4px): Screen titles and key summary headers.
- **Section Heading** (Bold 700, 20px, line-height 1.25, letter-spacing -0.25px): App bar titles and feature group headers (`Hardware Telemetry`, `Safe Zones`).
- **Card Heading / Title** (Semi-bold 600, 16px, line-height 1.3, letter-spacing -0.15px): Card headers and modal titles.
- **Body Large** (Regular 400, 16px, line-height 1.5): Primary status descriptions, incident addresses, and instructions.
- **Body Medium** (Regular 400, 14.5px, line-height 1.45): Secondary explanations, field descriptions, and list subtitles.
- **Body Small** (Regular 400, 13px, line-height 1.4): Card subtitles, timestamps, and supporting metadata. Avoid using it for safety-critical instructions.
- **Button Text** (Semi-bold 600, 15.5px, line-height 1.25, letter-spacing 0.1px): Action labels; use concise, explicit verbs (`AppButton` defaults to `16px` SemiBold).
- **Label Medium / Caption** (Semi-bold 600 / Medium 500, 12px, line-height 1.3–1.35): Status pills, captions, and field labels. Do not use it as the only presentation of critical information.

### Named Rules

**The System Text-Scaling Rule.** All Flutter typography must honor Android system font scaling (`MediaQuery.textScalerOf(context)`), clamped up to `1.50x` at the app shell (`lib/app/app.dart`). Avoid fixed-height text containers that clip at enlarged text scales; allow wrapping and vertical growth.

**The Plain-Language Rule.** Use concise labels that describe the state and, where relevant, the next action. Prefer `Cane is disconnected` over an icon or color with no explanation.

---

## Layout

- **Spatial Grid:** 4dp base grid with standard step intervals: 4px (`xs`), 8px (`sm`), 14px (`md`), 16px (`lg`), 20px (`xl`), 24px (`xxl`).
- **Screen Margins:** Consistent 16–20dp horizontal gutters on compact mobile viewports.
- **Card Spacing:** 14–16dp vertical rhythm between consecutive telemetry cards.
- **Edge-to-Edge:** Respect Android window insets (status bar, navigation bar, and display cutouts) so controls never intersect system gesture areas.
- **Touch Boundaries:** Minimum 48×48dp interactive touch area for buttons, icon triggers, and list items, with at least 8dp separation between adjacent targets where practical.
- **Safety Priority:** Keep SOS, connection health, obstacle warnings, and key location details readily discoverable; do not bury them in nested navigation.
- **Adaptive Display:** Support system font scaling, display scaling, high-contrast preferences, and both light and dark themes. Avoid horizontal layouts that break at larger text sizes.

---

## Elevation & Depth

Smart Navigation uses **single-strategy elevation**: crisp border-backed raised cards with diffused drop shadow in Light Mode, and tonal surface stepping with subtle perimeter strokes (zero drop-shadow clutter) in Dark Mode (`lib/core/widgets/neumorphic_card.dart`). Shadows never act as the sole boundary cue.

### Surface & Shadow Vocabulary

- **Light Card (Raised):**
  - Surface: `#FFFFFF` (`AppColors.surfaceLight`) on `#F6F7F9` (`AppColors.appBgLight`) canvas.
  - Diffused shadow: `Offset(0, 4)`, blur 12, spread 0, color `Color(0x0A000000)` (`AppColors.shadowDarkLight`).
  - Perimeter border: `1.0dp` stroke using `AppColors.cardBorderLight` (`#0F000000`).
- **Dark Card (Tonal Ladder):**
  - Surface: `#181B20` (`AppColors.surfaceDark`) -> `#22262E` (`AppColors.surfaceRaisedDark`) -> `#2A2F3A` (`AppColors.surfaceSheetDark`) on `#0F1115` (`AppColors.appBgDark`).
  - Shadows: `const []` (no glow or drop shadows in Dark Mode).
  - Perimeter border: `1.0dp` stroke using `AppColors.cardBorderDark` (`#14FFFFFF`).
- **Inset Well (Inputs & Sub-cards):**
  - Use the relevant inset surface (`#F1F3F6` `AppColors.surfaceInsetLight` / `#0C0E12` `AppColors.surfaceInsetDark`) and a visible border (`AppColors.borderLight` / `AppColors.borderDark`). Do not use a shadow as the only boundary cue.

### Named Rules

**The Border-Backed Neumorphism Rule.** Shadows are never the only method used to identify a card, control, focus state, or touch boundary. Ensure the interface remains understandable when shadows disappear in sunlight, at low brightness, or under display accessibility settings.

---

## Shapes

- **Card Radius (`xl`):** `18px` default on `NeumorphicCard` (`20px` on `UrgentSosBanner` and elevated alerts).
- **Button Radius (`lg`):** `16px` radius on primary, secondary, and emergency action buttons (`AppButton`).
- **Input Well Radius (`md`):** `14px` radius on text fields and dropdown menus.
- **Status Pill (`pill`):** `9999px` rounded pill (`StatusBadge`) for telemetry badges, connection indicators, and mode chips. Always include a readable status label and a meaningful icon/shape.

---

## Components

### `NeumorphicCard` (`lib/core/widgets/neumorphic_card.dart`)

- **Purpose:** Primary container for telemetry modules, metrics, and incident information.
- **Spec:** `18px` default radius, `18px` internal padding, Light Mode diffused shadow (`0 4px 12px rgba(0,0,0,0.04)`), Dark Mode tonal elevation without shadows, and a visible `1.0dp` border. Uses `InkWell` when tappable.
- **Accessibility:** Supports `semanticLabel` for composite metrics so screen readers announce clear summaries.

### `AppButton` (`lib/core/widgets/app_button.dart`)

- **Purpose:** Primary interactive trigger for navigation, caregiver actions, and critical tasks.
- **Variants:** `primary` (Deep Indigo `#2563EB`), `danger` (Alert Red `#DC2626`), `success` (`#15803D`), `secondary` (Surface Bone/Raised), `outline`, and `warning` (`#B45309`).
- **Dimensions:** Minimum 52dp height and at least 48×48dp touch target (`16px` border radius). Maintain visible focus, pressed, loading, and disabled states.
- **Labels:** Use explicit action language such as `Call guardian`, `Acknowledge SOS`, or `Find My Cane`; do not rely on icon-only buttons for critical actions.

### `UrgentSosBanner` (`lib/features/dashboard/presentation/widgets/urgent_sos_banner.dart`)

- **Purpose:** High-priority active distress notification pinned at the top of the caregiver dashboard.
- **Spec:** Alert Red (`#DC2626` light / `#F87171` dark) border (`2.0dp`) with semantic emergency surface (`#FEF2F2` / `#281619`), clear `DISTRESS ALERT TRIGGERED` text, recognizable emergency icon, timestamp/location details, and immediate response/resolve actions.
- **Behavior:** Prioritizes instant readability without relying on rapid pulsing; respects platform accessibility and provides audio/haptic alert escalation via `EmergencyAlertService`.

### `StatusBadge` (`lib/core/widgets/status_badge.dart`)

- **Purpose:** Compact visual indicator for hardware and safe-zone status (`Online`/`Connected`, `Connecting`/`Stale Connection`, `Offline`/`Disconnected`, `Safe (Inside)`, `Zone Breached`, `EMERGENCY SOS`).
- **Spec:** Rounded pill with a bold `12px` label (`AppTypography.labelMediumLight`/`Dark`) and a distinct icon/shape. Never relies on color alone.

### `DeviceStatusCard` (`lib/features/dashboard/presentation/widgets/device_status_card.dart`)

- **Purpose:** Communicate cane identity, cloud connectivity (`Connected`, `Connecting`, `Disconnected`), sensor activity, and last heartbeat timestamp (`5V USB Powerbank` hardware mode without battery telemetry).
- **Spec:** Shows device ID, multi-cane switcher when multiple devices are paired, `StatusBadge`, sensor transmission summary, and last-seen time.

### `LatestLocationCard` & `StaleLocationBanner`

- **Purpose:** Communicate live GPS freshness (`Live GPS`, `Fix Waiting`, `Connecting`, `Disconnected`, `No Fix`), coordinates, accuracy (`±m`), and last update timestamp.
- **Spec:** Pairs status color with explicit age text and opens `/map` for live tracking.

---

## Blind-User and Low-Vision Accessibility

### Visual Access

- Provide scalable text (up to `1.50x` via `MediaQuery.textScalerOf(context)`) and layouts that reflow without clipping.
- Offer light and dark themes, with **Milk White (`#F6F7F9`)** as the default light identity and **Elevated Slate Dark (`#0F1115`–`#2A2F3A`)** as the dark theme.
- Preserve strong text and component contrast (`>= 4.5:1` WCAG AA for normal text). Test actual rendered combinations rather than approving color tokens in isolation (`test/theme_and_widgets_test.dart`).
- Use large, clearly separated controls with consistent placement and explicit labels.
- Keep essential information visible without requiring users to interpret subtle shadows, thin strokes, small type, or color differences.

### Screen Readers and Semantics

- Support Android TalkBack for all app controls and important state changes.
- Add meaningful semantic labels, roles, values, hints, and state descriptions.
- Announce hazard, connectivity, geofence, and SOS changes in a useful priority order; avoid announcing every telemetry refresh.
- Ensure the reading order matches the visual and task order. Group related telemetry logically.
- Mark decorative icons as excluded from semantics; label informative icons through their parent controls.
- Never expose unlabeled icon-only critical actions.

### Audio and Haptic Feedback

- Provide spoken obstacle, wet-floor, connectivity, and Vision Assist feedback (English and Hindi via `SharedTtsEngine` / `SpeechGuidanceService`).
- Keep speech concise and actionable. For obstacle messages, include direction and distance only when sensor/vision data supports those details.
- Provide distinct haptic patterns for routine confirmation, caution, and immediate danger (`HapticFeedbackService`, `EmergencyAlertService`, `GeofenceAlertService`).
- Do not make the same vibration pattern mean different critical events in different screens or operating modes.
- Allow users to configure sound/vibration preferences and language without disabling essential safety alerts.
- Make audio/haptic cues available independently of color and visual animation.

### Color-Vision Deficiencies

- Do not communicate `safe` versus `danger`, `online` versus `offline`, or any other state through hue alone.
- Pair status color with labels, icons, shapes, and (where relevant) audio/haptics.
- Prefer luminance and contrast differences over red/green distinctions.
- Test common color-vision deficiency simulations, but do not treat simulation as a replacement for user testing.

---

## Do's and Don'ts

### Do's

- **DO** use **Milk White (`#F6F7F9`)**, **Pure White (`#FFFFFF`)**, and **Deep Indigo (`#2563EB`)** as the primary light-theme identity (`AppColors`).
- **DO** use the desaturated **Deep Indigo Dark (`#60A5FA`)** with `#0F1115` (`AppColors.onPrimaryDark`) text for dark-theme solid primary actions and the tonal elevation ladder (`#0F1115` -> `#181B20` -> `#22262E` -> `#2A2F3A`).
- **DO** reserve **Alert Red (`#DC2626` / `#F87171` dark)** strictly for active SOS, immediate danger, disconnected alerts, and irreversible destructive actions.
- **DO** pair every meaningful status color with a text label and a recognizable icon or shape.
- **DO** maintain at least 4.5:1 contrast for normal text, 3:1 for large text, and 3:1 for meaningful UI boundaries and graphical indicators.
- **DO** enforce at least 48×48dp interactive touch areas and provide visible pressed/focus states.
- **DO** provide TalkBack semantics and appropriate spoken/haptic feedback for blind-user workflows.
- **DO** respect system text scaling and prevent clipping or overlap at enlarged settings.
- **DO** keep cards enclosed with visible `1.0dp` border strokes in both Light and Dark themes.
- **DO** test light and dark themes on actual devices in sunlight, shade, and low-light environments.

### Don'ts

- **DON'T** re-introduce legacy warm/terracotta palette tokens or use **Alert Red (`#DC2626`)** for routine branding.
- **DON'T** communicate status through color alone or depend on red-versus-green distinctions.
- **DON'T** use low-contrast text, pale accent text on pale surfaces, or pure `#000000` canvas clipping in Dark Mode.
- **DON'T** use purple, violet, or multicolor iridescent gradients on cards or buttons.
- **DON'T** rely on shadows, animation, or color as the only signal for boundaries, focus, danger, or success.
- **DON'T** use raw hex colors in screen widgets when centralized `AppColors` and `AppTypography` tokens apply.
- **DON'T** hide critical telemetry, SOS, or caregiver contact actions behind deeply nested navigation.
- **DON'T** make cards appear interactive if they have no action, or make critical actions look like passive information cards.

---

## Implementation Notes

- Centralize all palette and typography values in `lib/app/theme/app_colors.dart` (including `AppColors.primaryDarkHover` `#93C5FD` / `primaryDarkMode` `#60A5FA`), `lib/app/theme/app_typography.dart`, and `lib/app/theme/app_theme.dart`.
- Align both `AppButton` (`52dp` min height, `16px` radius) and `AppTheme` Material button defaults (`ElevatedButtonTheme`, `FilledButtonTheme`, `OutlinedButtonTheme`) to the `16px` radius and `52dp` primary CTA proportions where applicable, while keeping `48x48dp` minimum touch targets.
- Define separate light and dark `ColorScheme`/theme configurations, ensuring dark-mode primary button fills pair `#60A5FA` (`AppColors.primaryDarkMode`) with `#0F1115` (`AppColors.onPrimaryDark`).
- Recalculate contrast after opacity, overlays, gradients, disabled states, or dynamic color transformations are applied.
- Maintain automated contrast and scaling checks in `test/theme_and_widgets_test.dart`.
- Review the design with blind and low-vision users, caregiver users, and users with color-vision deficiencies before finalizing safety-critical interaction patterns.
- Treat this document as the design token and behavior source of truth; implementation changes should update the tokens and examples together.
