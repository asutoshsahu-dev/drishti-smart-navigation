import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/constants/app_version.dart';

/// Clean, Simple & Straightforward Legal & Privacy Screen
///
/// Designed for maximum readability and zero clutter:
/// - Clean Segmented Tabs (Privacy Policy / Terms of Service)
/// - Continuous editorial reading layout (no accordions, no nested cards, no noise)
/// - High-contrast accessible typography
/// - Quick copy contact footer
class LegalScreen extends StatefulWidget {
  final int initialTabIndex;

  const LegalScreen({
    super.key,
    this.initialTabIndex = 0,
  });

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTabIndex.clamp(0, 1),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgGradient =
        isDark ? AppColors.bgGradientDark : AppColors.bgGradientLight;
    final surfaceColor =
        isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final cardBorder =
        isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight;

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: bgGradient),
        child: SafeArea(
          child: Column(
            children: [
              // ── 1. CLEAN APP BAR ─────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton(
                        constraints: const BoxConstraints(
                          minWidth: 48,
                          minHeight: 48,
                        ),
                        icon: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: isDark ? AppColors.slate800 : AppColors.slate100,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cardBorder, width: 0.8),
                          ),
                          child: Icon(
                            Icons.arrow_back_rounded,
                            size: 18,
                            color: isDark ? AppColors.slate100 : AppColors.slate900,
                          ),
                        ),
                        tooltip: 'Back',
                        onPressed: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/welcome');
                          }
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 52),
                      child: Text(
                        'Legal & Privacy',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Roboto',
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: isDark ? AppColors.slate50 : AppColors.slate900,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ── 2. SEGMENTED TABS ────────────────────────────────────────
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.slate900 : AppColors.slate200,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isDark ? AppColors.slate800 : AppColors.slate300,
                      width: 0.8,
                    ),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    indicatorSize: TabBarIndicatorSize.tab,
                    dividerColor: Colors.transparent,
                    splashFactory: NoSplash.splashFactory,
                    overlayColor: WidgetStateProperty.all(Colors.transparent),
                    indicator: BoxDecoration(
                      color: AppColors.primaryFor(isDark),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.primaryFor(isDark)
                              .withValues(alpha: 0.30),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    labelColor: AppColors.onPrimaryFor(isDark),
                    unselectedLabelColor: isDark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                    labelStyle: const TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                    unselectedLabelStyle: const TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                    tabs: const [
                      Tab(text: 'Privacy Policy'),
                      Tab(text: 'Terms of Service'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),

              // ── 3. CLEAN DOCUMENT READER VIEW ────────────────────────────
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _DocumentReaderView(
                      isDark: isDark,
                      surfaceColor: surfaceColor,
                      cardBorder: cardBorder,
                      title: 'Privacy Policy',
                      lastUpdated:
                          'Updated December 2026 • App ${AppVersion.display}',
                      intro:
                          'A simple, honest guide to what information Drishti uses, why it needs it, and how you stay in full control — written in plain everyday English.',
                      sections: _privacySections,
                      contactEmail: 'support@drishti.app',
                    ),
                    _DocumentReaderView(
                      isDark: isDark,
                      surfaceColor: surfaceColor,
                      cardBorder: cardBorder,
                      title: 'Terms & Safety Cautions',
                      lastUpdated:
                          'Updated December 2026 • App ${AppVersion.display}',
                      intro:
                          'Please read these simple safety rules and cautions before using the Drishti Smart Stick or App. Always put real-world awareness first.',
                      safetyNoticeTitle:
                          'Never Use This Stick or App Blindly',
                      safetyNoticeBody:
                          'Drishti is a helpful daily-life assistant — it does NOT replace a traditional white cane, careful listening, or human judgment.\n\n'
                          'High-Speed Car Warning (e.g. 100 km/h): A car moving at 100 km/h travels nearly 28 meters every second, while the ultrasonic cane sensor only checks up to ~4 meters ahead. It cannot warn in time or stop fast traffic — trusting it blindly across roads can cost a life.\n\n'
                          'Key Daily Cautions:\n'
                          '• Stop and listen carefully before stepping into roads or traffic.\n'
                          '• Double-check medicine names, dosages, currency notes, and hot/sharp objects by hand or with family — never trust Vision AI blindly.\n'
                          '• Pressing SOS alerts your paired family guardians ONLY — it does NOT dial 112 / 108 / 911.\n'
                          '• Keep the 5V powerbank charged, sensors clean and dry, and urgent notifications allowed.',
                      sections: _termsSections,
                      contactEmail: 'support@drishti.app',
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const List<_LegalSection> _privacySections = [
    _LegalSection(
      title: '1. Who Needs an Account (And Who Does Not)',
      summary:
          'Blind users do not need an account for camera reading or voice guidance. Guardians register once to pair a stick and receive alerts.',
      points: [
        _ClausePoint(
          title: 'Blind User Assist Without Login',
          description:
              'You can open Blind User Assist immediately with no email, phone, or password.',
        ),
        _ClausePoint(
          title: 'Guest Preview (Skip to Homepage)',
          description:
              'Tapping Skip to Homepage lets you explore screens without personal info. Cloud cane pairing and live SOS alerts start after registering and pairing.',
        ),
        _ClausePoint(
          title: 'Required Guardian Details & Direct Setup',
          description:
              'Guardian registration collects your full name, email, mandatory +91 mobile number, and password via Google Firebase Auth, then signs you straight into Smart Cane pairing. We never sell your details or show ads.',
        ),
      ],
    ),
    _LegalSection(
      title: '2. Live Adaptive GPS & Safe Zones',
      summary:
          'Location updates are shared strictly so paired family members can check where the stick is on the map.',
      points: [
        _ClausePoint(
          title: 'Adaptive Stick & Phone GPS',
          description:
              'While connected to Wi-Fi, the stick sends GPS every 1 second when moving and relaxes to every 5 seconds when still to save power. Live Tracking also uses guardian phone GPS (every 3 seconds while moving at least 3 meters) to show distance and directions.',
        ),
        _ClausePoint(
          title: 'Smart Safe Zones',
          description:
              'Safe Zones include a 30-meter safety buffer and require 2 consecutive outside GPS fixes before triggering a departure alert, reducing false alarms from GPS drift.',
        ),
        _ClausePoint(
          title: 'Private to Your Guardian Circle',
          description:
              'Only signed-in family members linked to your stick ID can view live coordinates or Safe Zone status.',
        ),
      ],
    ),
    _LegalSection(
      title: '3. Smart Stick Sensors & Health Updates',
      summary:
          'While switched on, the stick sends sensor, connectivity, and security updates to your paired guardians.',
      points: [
        _ClausePoint(
          title: 'Obstacles & Wet Ground',
          description:
              'The stick checks front obstacles (~2 cm to 4 meters) and water puddles to trigger tactile/buzzer warnings on the cane and update your dashboard.',
        ),
        _ClausePoint(
          title: 'Signed Telemetry & Offline Queue',
          description:
              'When configured with the Cloud Functions gateway, stick requests use HMAC-SHA256 replay protection; otherwise telemetry authenticates over HTTPS TLS using owner-approved device credentials. If Wi-Fi drops, SOS and puddle alerts wait in the stick’s offline FIFO queue and upload once reconnected.',
        ),
        _ClausePoint(
          title: 'Connection, Powerbank & Remote Settings',
          description:
              'The cane reports Wi-Fi signal and online status when powered by a 5V USB powerbank, and syncs app controls like cane buzzer mute, vibration toggle, Find My Cane buzzer, and obstacle distance (phone Vision Assist voice guidance is controlled independently inside Vision Assist).',
        ),
      ],
    ),
    _LegalSection(
      title: '4. Camera, Voice & Assistive Vision AI',
      summary:
          'Your phone camera and speaker activate only while Vision Assist is open to spot hazards or read text aloud.',
      points: [
        _ClausePoint(
          title: 'Fast On-Device Vision',
          description:
              'Live object detection and offline color checks run right on your phone in English or Hindi. Experimental ARCore depth checks remain off by default and only activate on supported hardware when explicitly enabled.',
        ),
        _ClausePoint(
          title: 'Single-Frame Cloud AI Reading',
          description:
              'When using Text (OCR), Indian Currency (₹), Medicine, Color, or Scene modes, a single snapshot is sent securely over HTTPS to Groq AI strictly to read the result aloud.',
        ),
        _ClausePoint(
          title: 'Zero Saved Photos or Videos',
          description:
              'Drishti never saves camera frames to your phone gallery and does not record or archive video streams in the cloud.',
        ),
      ],
    ),
    _LegalSection(
      title: '5. Family Guardian Circle & SOS History',
      summary:
          'Emergency alerts go straight to paired guardians so trusted family members can respond quickly.',
      points: [
        _ClausePoint(
          title: '4-Digit Codes & Stick Pairing PIN',
          description:
              'Guardians join using a 4-digit Guardian Code, and sticks pair via the 4-digit hardware PIN. Only the Primary Owner can add or remove guardians, change member roles, clear SOS history, or approve hardware link requests.',
        ),
        _ClausePoint(
          title: 'SOS Wake-Up Alerts & Incident Log',
          description:
              'Pressing SOS triggers loud alarms, vibration, full-screen wake-up notifications, and GPS links for paired guardians. SOS History keeps the time, spot, stick ID, and resolver name.',
        ),
      ],
    ),
    _LegalSection(
      title: '6. Phone Permissions & Deleting Your Account',
      summary:
          'You control every permission and can erase your account and linked data anytime.',
      points: [
        _ClausePoint(
          title: 'Why Permissions Are Requested',
          description:
              'Location powers tracking; Camera runs Vision Assist; Notifications and Full-Screen Alerts wake the phone for SOS; Vibration and Phone Dialer shortcuts assist during emergencies (TalkBack supported).',
        ),
        _ClausePoint(
          title: 'Edit Profile or Delete Account With Password',
          description:
              'Open Profile Settings to update your name, email, or password, unpair any cane, or permanently delete your account. Deleting an account requires confirming your account password and immediately wipes your profile, notification tokens, Guardian Circle entry, and cane ownership.',
        ),
      ],
    ),
    _LegalSection(
      title: '7. Data Retention & Assisted-User Consent',
      summary:
          'We keep telemetry only as long as needed for caregiver safety and require informed consent for tracking.',
      points: [
        _ClausePoint(
          title: 'Clear Retention Windows',
          description:
              'Live map breadcrumbs show up to the selected 24-hour window; historical location and SOS incident records remain visible to paired guardians until cleared by the Primary Owner or erased upon account deletion. Single-frame Vision AI snapshots are discarded immediately after narration and are never stored.',
        ),
        _ClausePoint(
          title: 'Assisted-User & Minor Consent',
          description:
              'By pairing a cane, the Primary Owner confirms that the visually impaired or elderly user—or their authorized parent or legal guardian in the case of a minor or dependent—has been informed of and consents to live GPS, Safe Zone, and SOS monitoring.',
        ),
      ],
    ),
  ];

  static const List<_LegalSection> _termsSections = [
    _LegalSection(
      title: '1. It Helps Daily Life — Never Use It Blindly',
      summary:
          'Drishti Smart Stick and App are a daily assistive helper — never a replacement for standard white-cane skills, listening, or human care.',
      points: [
        _ClausePoint(
          title: 'High-Speed Road Traffic Caution (Example: 100 km/h Car)',
          description:
              'If a car speeds toward a crossing at 100 km/h (~28 meters per second), a short-range ultrasonic sensor (~4 meters) cannot warn early enough or stop traffic. Always stop at roads, listen, use safe crossings, and never rely blindly on electronics.',
        ),
        _ClausePoint(
          title: 'Keep Regular Safe Mobility Habits',
          description:
              'Sweep the ground properly with your white cane and treat Drishti vibration, buzzer, and voice cues strictly as extra hints.',
        ),
        _ClausePoint(
          title: 'Sensor & Camera Blind Spots',
          description:
              'Clear glass doors, thin poles, overhanging branches above sensor height, sudden downward steps, dark corners, heavy rain, and fast bicycles/vehicles may not be detected in time.',
        ),
      ],
    ),
    _LegalSection(
      title: '2. Camera AI & Voice Guidance Cautions',
      summary:
          'Spoken AI descriptions and OCR are assistive guides only and can occasionally misread.',
      points: [
        _ClausePoint(
          title: 'Verify Important Information Independently',
          description:
              'Never rely on Vision AI alone for medicine dosages, expiry dates, allergies, currency totals, hot stoves, sharp objects, or crossing busy roads. Always double-check with family or tactile labels.',
        ),
        _ClausePoint(
          title: 'Connection & Rate-Limit Delays',
          description:
              'Cloud reading modes (Text, Currency, Medicine, Scene) pause briefly when offline or rate-limited; on-device obstacle detection and physical cane haptics act only as local backup.',
        ),
      ],
    ),
    _LegalSection(
      title: '3. SOS Alerts Go to Family — Not 112 / 911 / Police',
      summary:
          'Drishti notifies your paired Family Guardian Circle — not emergency dispatch centers.',
      points: [
        _ClausePoint(
          title: 'No Automatic 112 / 108 / 911 Calling',
          description:
              'Triggering SOS sends alerts and GPS coordinates to your paired guardians. It does NOT automatically call police, ambulance (112 / 108 / 911), or fire services — guardians must dial local emergency numbers directly.',
        ),
        _ClausePoint(
          title: 'Keep Guardian Phones Ready',
          description:
              'Guardians must keep internet active, full-screen urgent notifications enabled, and ringers audible so distress alerts wake the phone promptly.',
        ),
      ],
    ),
    _LegalSection(
      title: '4. Powerbank, Wi-Fi, Sensor Cleaning & GPS Drift',
      summary:
          'Reliable cane monitoring depends on power, connectivity, and clean hardware sensors.',
      points: [
        _ClausePoint(
          title: 'Powerbank & Sensor Care Caution',
          description:
              'Check that the 5V USB powerbank is charged and switched ON before every trip, and gently wipe mud, dust, or water droplets off ultrasonic transducers and rain sensors.',
        ),
        _ClausePoint(
          title: 'Hotspot Drops & GPS Accuracy Limits',
          description:
              'Live adaptive tracking (1-second moving, 5-second still), Safe Zones, and Find My Cane stop if hotspot Wi-Fi disconnects. Concrete roofs, tall buildings, and tunnels can shift GPS pins by several meters.',
        ),
      ],
    ),
    _LegalSection(
      title: '5. Account, +91 Contact & Pairing PIN Security',
      summary:
          'Protect access to your guardian portal and smart cane settings.',
      points: [
        _ClausePoint(
          title: 'Keep Passwords, +91 Phone & 4-Digit PINs Private',
          description:
              'Only share your 4-digit Guardian Code or pairing PIN with trusted family members. Authorized Primary and Secondary guardians can view live coordinates and adjust cane/Safe Zone settings, whereas Emergency-Only guardians are limited to viewing status and responding to SOS.',
        ),
        _ClausePoint(
          title: 'Brief Every User Clearly',
          description:
              'Primary guardians are responsible for explaining in simple language to the stick user both how Drishti helps and every situation where human caution comes first.',
        ),
      ],
    ),
    _LegalSection(
      title: '6. Fair Responsibility & App Updates',
      summary:
          'Clear terms for using this assistive project created by Team Technocrat.',
      points: [
        _ClausePoint(
          title: 'Not a Certified Medical or Collision Device',
          description:
              'Drishti is provided on an assistive basis and is not a certified medical instrument, autonomous navigation system, or life-support guarantee. Team Technocrat is not liable for accidents, injuries, falls, power loss, or network delays resulting from blind reliance.',
        ),
        _ClausePoint(
          title: 'Keeping Up to Date (${AppVersion.display})',
          description:
              'By registering or using Drishti, you agree to these simple terms and cautions and to keep the app updated for the latest safety and security improvements.',
        ),
      ],
    ),
  ];
}

/// Clean Editorial Document Reader View
class _DocumentReaderView extends StatelessWidget {
  final bool isDark;
  final Color surfaceColor;
  final Color cardBorder;
  final String title;
  final String lastUpdated;
  final String intro;
  final String? safetyNoticeTitle;
  final String? safetyNoticeBody;
  final List<_LegalSection> sections;
  final String contactEmail;

  const _DocumentReaderView({
    required this.isDark,
    required this.surfaceColor,
    required this.cardBorder,
    required this.title,
    required this.lastUpdated,
    required this.intro,
    this.safetyNoticeTitle,
    this.safetyNoticeBody,
    required this.sections,
    required this.contactEmail,
  });

  @override
  Widget build(BuildContext context) {
    final titleColor = isDark ? AppColors.slate50 : AppColors.slate900;
    final bodyColor = isDark ? AppColors.slate300 : AppColors.slate700;
    final subtextColor = isDark ? AppColors.slate400 : AppColors.slate500;
    final dividerColor = isDark ? AppColors.slate800 : AppColors.slate200;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 36),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Container(
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: cardBorder, width: 1.0),
              boxShadow: [
                BoxShadow(
                  color: AppColors.slate950.withValues(
                    alpha: isDark ? 0.3 : 0.04,
                  ),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Document Header ───────────────────────────────────────
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Roboto',
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: titleColor,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  lastUpdated,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                    color: subtextColor,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  intro,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.55,
                    color: bodyColor,
                  ),
                ),
                if (safetyNoticeTitle != null && safetyNoticeBody != null) ...[
                  const SizedBox(height: 16),
                  Semantics(
                    container: true,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.danger.withValues(
                          alpha: isDark ? 0.16 : 0.08,
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.danger.withValues(
                            alpha: isDark ? 0.45 : 0.3,
                          ),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            color: isDark
                                ? AppColors.danger400
                                : AppColors.danger,
                            size: 22,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  safetyNoticeTitle!,
                                  style: TextStyle(
                                    fontFamily: 'Roboto',
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? AppColors.danger400
                                        : AppColors.danger700,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  safetyNoticeBody!,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.5,
                                    color: isDark
                                        ? AppColors.slate200
                                        : AppColors.slate800,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Divider(color: dividerColor, height: 1),
                const SizedBox(height: 18),

                // ── Numbered Sections ─────────────────────────────────────
                for (int i = 0; i < sections.length; i++) ...[
                  _buildSection(
                    section: sections[i],
                    titleColor: titleColor,
                    bodyColor: bodyColor,
                    accentColor: AppColors.primaryFor(isDark),
                  ),
                  if (i < sections.length - 1) ...[
                    const SizedBox(height: 14),
                    Divider(color: dividerColor, height: 1),
                    const SizedBox(height: 16),
                  ],
                ],

                const SizedBox(height: 24),
                Divider(color: dividerColor, height: 1),
                const SizedBox(height: 18),

                // ── Clean Contact Footer ──────────────────────────────────
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primaryFor(isDark)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.mail_outline_rounded,
                        color: AppColors.primaryFor(isDark),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Questions or data requests?',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: subtextColor,
                            ),
                          ),
                          const SizedBox(height: 1),
                          InkWell(
                            borderRadius: BorderRadius.circular(4),
                            onTap: () async {
                              final uri = Uri(scheme: 'mailto', path: contactEmail);
                              try {
                                final launched = await launchUrl(uri);
                                if (!launched && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'No email app found. Copied $contactEmail instead.',
                                        style: TextStyle(
                                          color: AppColors.onPrimaryFor(isDark),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      backgroundColor: AppColors.primaryFor(isDark),
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  );
                                  Clipboard.setData(ClipboardData(text: contactEmail));
                                }
                              } catch (_) {
                                Clipboard.setData(ClipboardData(text: contactEmail));
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Copied $contactEmail to clipboard',
                                        style: TextStyle(
                                          color: AppColors.onPrimaryFor(isDark),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      backgroundColor: AppColors.primaryFor(isDark),
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                contactEmail,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryFor(isDark),
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy Email',
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      color: AppColors.primaryFor(isDark),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: contactEmail));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Copied $contactEmail to clipboard',
                              style: TextStyle(
                                color: AppColors.onPrimaryFor(isDark),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            backgroundColor: AppColors.primaryFor(isDark),
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSection({
    required _LegalSection section,
    required Color titleColor,
    required Color bodyColor,
    required Color accentColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          section.title,
          style: TextStyle(
            fontFamily: 'Roboto',
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
            color: titleColor,
            letterSpacing: -0.1,
          ),
        ),
        if (section.summary != null) ...[
          const SizedBox(height: 6),
          Text(
            section.summary!,
            style: TextStyle(
              fontSize: 13.5,
              height: 1.5,
              color: bodyColor,
            ),
          ),
        ],
        const SizedBox(height: 10),
        for (final pt in section.points) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6, right: 10),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: accentColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.5,
                        color: bodyColor,
                      ),
                      children: [
                        TextSpan(
                          text: '${pt.title}: ',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: titleColor,
                          ),
                        ),
                        TextSpan(text: pt.description),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _LegalSection {
  final String title;
  final String? summary;
  final List<_ClausePoint> points;

  const _LegalSection({
    required this.title,
    this.summary,
    required this.points,
  });
}

class _ClausePoint {
  final String title;
  final String description;

  const _ClausePoint({
    required this.title,
    required this.description,
  });
}
