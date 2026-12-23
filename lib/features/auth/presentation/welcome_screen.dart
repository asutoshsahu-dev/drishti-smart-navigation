import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/config/demo_config.dart';
import '../../../core/widgets/drishti_logo_mark.dart';
import '../../../shared/repositories/in_memory_data_store.dart';

/// Drishti Welcome Screen
///
/// Clean, accessible welcome screen with role-based entry:
/// 1. Blind User: 1-tap entry to Vision Assist AI (bypasses login).
/// 2. Guardian Portal: Secure sign-in/registration for caregivers and family members.
/// Enhanced with subtle background vector geometric curves and concentric arcs.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgGradient = isDark
        ? const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.appBgDark,
              AppColors.surfaceInsetDark,
              Color(0xFF141824),
            ],
          )
        : const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.surfaceLight,
              AppColors.appBgLight,
              Color(0xFFEEF2FF),
            ],
          );

    final titleColor = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final subtitleColor = AppColors.primaryFor(isDark);
    final bottomColor = isDark ? AppColors.appBgDark : AppColors.appBgLight;

    final overlayStyle = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarColor: bottomColor,
      systemNavigationBarIconBrightness: isDark ? Brightness.light : Brightness.dark,
      systemNavigationBarDividerColor: Colors.transparent,
    );

    return Scaffold(
      backgroundColor: bottomColor,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        toolbarHeight: 0,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        systemOverlayStyle: overlayStyle,
      ),
      body: SizedBox.expand(
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: bgGradient),
          child: CustomPaint(
            painter: _WelcomeVectorBackgroundPainter(isDark: isDark),
            child: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompactWidth = constraints.maxWidth < 360;
                  final isCompactHeight = constraints.maxHeight < 640;
                  final extraHeight = isCompactHeight
                      ? 0.0
                      : (constraints.maxHeight - 540.0).clamp(0.0, 260.0);
                  final topSpacing = isCompactHeight
                      ? 4.0
                      : (16.0 + extraHeight * 0.16).clamp(16.0, 56.0);
                  final afterTaglineSpacing = isCompactHeight
                      ? 14.0
                      : (24.0 + extraHeight * 0.28).clamp(24.0, 80.0);
                  final dividerGap = isCompactHeight
                      ? 10.0
                      : (14.0 + extraHeight * 0.06).clamp(14.0, 26.0);
                  final beforeFooterSpacing = isCompactHeight
                      ? 14.0
                      : (24.0 + extraHeight * 0.34).clamp(24.0, 92.0);
                  final logoSize = isCompactHeight ? 72.0 : 96.0;
                  final cardMinHeight = isCompactHeight ? 82.0 : 96.0;

                  return SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding: EdgeInsets.fromLTRB(
                      isCompactWidth ? 16 : 22,
                      isCompactHeight ? 6 : 12,
                      isCompactWidth ? 16 : 22,
                      isCompactHeight ? 12 : 20,
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(height: topSpacing),

                            // ── 1. DRISHTI LOGO ICON (ROUNDED SQUARE) ──
                            Center(
                              child: DrishtiLogoMark(
                                size: logoSize,
                                borderRadius: 22,
                                padding: const EdgeInsets.all(6),
                                semanticLabel: 'Drishti App Logo',
                              ),
                            ),
                            SizedBox(height: isCompactHeight ? 12 : 16),

                                  // ── 2. BRANDING & TAGLINE ──────────────────
                                  Text(
                                    'DRISHTI',
                                    style: TextStyle(
                                      fontFamily: 'Roboto',
                                      fontSize: isCompactWidth ? 26 : 30,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 2.4,
                                      color: titleColor,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'See Beyond Limits',
                                    style: TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.3,
                                      color: subtitleColor,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  SizedBox(height: afterTaglineSpacing),

                                  // ── 3. BLIND USER HERO CARD (BYPASS LOGIN) ─
                                  _RoleEntryCard(
                                    minHeight: cardMinHeight,
                                    semanticLabel:
                                        'Blind User Assist button. Provides camera and voice guidance.',
                                    title: 'Blind User Assist',
                                    subtitle: 'Camera & voice guidance',
                                    icon: Icons.visibility_rounded,
                                    iconSize: 26,
                                    heavyHaptic: true,
                                    gradient: LinearGradient(
                                      colors: isDark
                                          ? const [
                                              AppColors.surfaceRaisedDark,
                                              AppColors.surfaceDark,
                                            ]
                                          : const [
                                              Color(0xFF1E293B),
                                              Color(0xFF0F172A),
                                            ],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderColor: AppColors.primaryDarkMode
                                        .withValues(alpha: isDark ? 0.55 : 0.75),
                                    boxShadow: isDark
                                        ? const []
                                        : [
                                            BoxShadow(
                                              color: Colors.black
                                                  .withValues(alpha: 0.12),
                                              blurRadius: 14,
                                              offset: const Offset(0, 5),
                                            ),
                                          ],
                                    iconBadgeColor: AppColors.primaryDarkMode
                                        .withValues(alpha: 0.18),
                                    iconBadgeBorder: Border.all(
                                      color: AppColors.primaryDarkMode
                                          .withValues(alpha: 0.45),
                                      width: 1.0,
                                    ),
                                    accentColor: AppColors.primaryDarkMode,
                                    onPressed: () => context.push('/vision'),
                                  ),
                                  SizedBox(height: dividerGap),

                                  // ── DIVIDER: OR GUARDIAN ACCESS ───────────
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Divider(
                                          color: isDark
                                              ? AppColors.slate700
                                              : AppColors.slate300,
                                          thickness: 1,
                                        ),
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                        ),
                                        child: Text(
                                          'OR GUARDIAN ACCESS',
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            letterSpacing: 0.8,
                                            color: isDark
                                                ? AppColors.slate400
                                                : AppColors.slate500,
                                          ),
                                        ),
                                      ),
                                      Expanded(
                                        child: Divider(
                                          color: isDark
                                              ? AppColors.slate700
                                              : AppColors.slate300,
                                          thickness: 1,
                                        ),
                                      ),
                                    ],
                                  ),
                                  SizedBox(height: dividerGap),

                                  // ── 4. HERO GUARDIAN SIGN IN CARD ─────────
                                  _RoleEntryCard(
                                    minHeight: cardMinHeight,
                                    semanticLabel:
                                        'Guardian Sign In button. Provides live GPS tracking and safety monitoring.',
                                    title: 'Guardian Sign In',
                                    subtitle: 'Live GPS & safety monitoring',
                                    icon: Icons.shield_rounded,
                                    iconSize: 24,
                                    backgroundColor: AppColors.primary500,
                                    borderColor: isDark
                                        ? AppColors.primary400
                                        : AppColors.primary600,
                                    boxShadow: [
                                      BoxShadow(
                                        color: AppColors.slate950.withValues(
                                          alpha: isDark ? 0.30 : 0.08,
                                        ),
                                        blurRadius: 10,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                    iconBadgeColor:
                                        Colors.white.withValues(alpha: 0.16),
                                    accentColor: Colors.white,
                                    onPressed: () => context.push('/login'),
                                  ),
                                  if (DemoConfig.isHrDemo) ...[
                                    const SizedBox(height: 12),
                                    _RoleEntryCard(
                                      minHeight: 72,
                                      semanticLabel:
                                          'Explore Live Demo button. Opens the simulated Caregiver dashboard immediately without login.',
                                      title: 'Explore Live Demo',
                                      subtitle:
                                          'Instant preview · Simulated cane data',
                                      icon: Icons.play_circle_fill_rounded,
                                      iconSize: 24,
                                      backgroundColor: isDark
                                          ? const Color(0xFF0F3D2E)
                                          : const Color(0xFF15803D),
                                      borderColor: isDark
                                          ? const Color(0xFF22C55E)
                                          : const Color(0xFF166534),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.slate950.withValues(
                                            alpha: isDark ? 0.25 : 0.08,
                                          ),
                                          blurRadius: 10,
                                          offset: const Offset(0, 4),
                                        ),
                                      ],
                                      iconBadgeColor:
                                          Colors.white.withValues(alpha: 0.16),
                                      accentColor: Colors.white,
                                      onPressed: () {
                                        InMemoryDataStore()
                                            .authenticateDefaultUser(
                                          hasPairedDevice: true,
                                        );
                                      },
                                    ),
                                  ],
                                  const SizedBox(height: 12),

                                  // ── 5. CREATE GUARDIAN ACCOUNT TEXT LINK ──
                                  Center(
                                    child: Semantics(
                                      button: true,
                                      label:
                                          "Create Guardian Account button. Don't have an account? Tap to register as a new guardian.",
                                      child: TextButton(
                                        onPressed: () => context.push('/register'),
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 6,
                                          ),
                                        ),
                                        child: Wrap(
                                          alignment: WrapAlignment.center,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              "Don't have an account? ",
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w500,
                                                color: isDark
                                                    ? AppColors.slate400
                                                    : AppColors.slate600,
                                              ),
                                            ),
                                            Text(
                                              'Create Guardian Account',
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color:
                                                    AppColors.primaryFor(isDark),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                  SizedBox(height: beforeFooterSpacing),

                                  // ── 6. POLICY & CREDIT FOOTER ──────────────
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Semantics(
                                        button: true,
                                        excludeSemantics: true,
                                        label:
                                            'Legal and Privacy policy button. Tap to view terms of service and privacy policy.',
                                        child: InkWell(
                                          onTap: () => context.push('/legal'),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: ConstrainedBox(
                                            constraints: const BoxConstraints(
                                              minWidth: 48,
                                              minHeight: 48,
                                            ),
                                            child: Center(
                                              widthFactor: 1,
                                              heightFactor: 1,
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 12,
                                                  vertical: 12,
                                                ),
                                                child: Text(
                                                  'Legal & Privacy',
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: isDark
                                                        ? AppColors
                                                            .textPrimaryDark
                                                        : AppColors
                                                            .textPrimaryLight,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Developed by Team Technocrat',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: isDark
                                              ? AppColors.slate400
                                              : AppColors.slate500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Dynamic CustomPainter generating the subtle golden and sky-blue vector curves,
/// ribbon waves, and concentric circular vector arcs matching the design.
class _WelcomeVectorBackgroundPainter extends CustomPainter {
  final bool isDark;

  const _WelcomeVectorBackgroundPainter({required this.isDark});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Top-Left Concentric Signal Arcs (Deep Indigo Smart Cane Pulse)
    final primaryArcCenter = Offset(w * 0.12, h * 0.08);
    final primaryArcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..color = isDark
          ? AppColors.primaryDarkMode.withValues(alpha: 0.15)
          : AppColors.primary.withValues(alpha: 0.14);

    for (double r in [40.0, 70.0, 100.0, 130.0, 160.0, 190.0, 220.0]) {
      canvas.drawCircle(primaryArcCenter, r, primaryArcPaint);
    }

    // 2. Mid/Bottom-Right Concentric Arcs (Assistive Teal Wave)
    final accentCenter = Offset(w * 0.95, h * 0.52);
    final accentArcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = isDark
          ? AppColors.info400.withValues(alpha: 0.11)
          : AppColors.info.withValues(alpha: 0.14);

    for (double r in [35.0, 60.0, 85.0, 110.0, 135.0, 160.0, 185.0]) {
      canvas.drawCircle(accentCenter, r, accentArcPaint);
    }

    // 3. Sweeping Assistive Teal Ribbon (Upper-Right curving down)
    final tealPath = Path();
    tealPath.moveTo(w * 0.65, 0);
    tealPath.cubicTo(
      w * 0.70,
      h * 0.15,
      w * 0.92,
      h * 0.25,
      w,
      h * 0.38,
    );
    final tealRibbonPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 26.0
      ..strokeCap = StrokeCap.round
      ..color = isDark
          ? AppColors.info400.withValues(alpha: 0.08)
          : AppColors.info.withValues(alpha: 0.10);
    canvas.drawPath(tealPath, tealRibbonPaint);

    // 4. Sweeping Soft Indigo Ribbon (Left side flowing down)
    final indigoRibbonPath = Path();
    indigoRibbonPath.moveTo(0, h * 0.35);
    indigoRibbonPath.cubicTo(
      w * 0.35,
      h * 0.50,
      w * 0.15,
      h * 0.70,
      0,
      h * 0.85,
    );
    final indigoRibbonPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 32.0
      ..strokeCap = StrokeCap.round
      ..color = isDark
          ? AppColors.primaryDarkMode.withValues(alpha: 0.10)
          : AppColors.primary.withValues(alpha: 0.10);
    canvas.drawPath(indigoRibbonPath, indigoRibbonPaint);
  }

  @override
  bool shouldRepaint(covariant _WelcomeVectorBackgroundPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

/// Accessible role-entry action card used for both Blind User Vision Assist
/// and Guardian Portal Sign In on the Welcome screen.
class _RoleEntryCard extends StatefulWidget {
  final VoidCallback onPressed;
  final double minHeight;
  final String semanticLabel;
  final String title;
  final String subtitle;
  final IconData icon;
  final double iconSize;
  final bool heavyHaptic;
  final Gradient? gradient;
  final Color? backgroundColor;
  final Color borderColor;
  final List<BoxShadow> boxShadow;
  final Color iconBadgeColor;
  final BoxBorder? iconBadgeBorder;
  final Color accentColor;

  const _RoleEntryCard({
    required this.onPressed,
    required this.semanticLabel,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconSize,
    required this.borderColor,
    required this.boxShadow,
    required this.iconBadgeColor,
    required this.accentColor,
    this.minHeight = 88,
    this.heavyHaptic = false,
    this.gradient,
    this.backgroundColor,
    this.iconBadgeBorder,
  });

  @override
  State<_RoleEntryCard> createState() => _RoleEntryCardState();
}

class _RoleEntryCardState extends State<_RoleEntryCard> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: widget.semanticLabel,
      button: true,
      excludeSemantics: true,
      child: AnimatedScale(
        scale: (!reduceMotion && _isPressed) ? 0.98 : 1.0,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 100),
        curve: Curves.easeOut,
        child: Container(
          constraints: BoxConstraints(minHeight: widget.minHeight),
          decoration: BoxDecoration(
            color: widget.backgroundColor,
            gradient: widget.gradient,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: widget.borderColor,
              width: 1.2,
            ),
            boxShadow: widget.boxShadow,
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(18),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              splashColor: widget.accentColor.withValues(alpha: isDark ? 0.16 : 0.12),
              highlightColor: widget.accentColor.withValues(alpha: 0.08),
              onTapDown: (_) => setState(() => _isPressed = true),
              onTapUp: (_) => setState(() => _isPressed = false),
              onTapCancel: () => setState(() => _isPressed = false),
              onTap: () {
                if (widget.heavyHaptic) {
                  HapticFeedback.heavyImpact();
                } else {
                  HapticFeedback.lightImpact();
                }
                widget.onPressed();
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: widget.iconBadgeColor,
                        shape: BoxShape.circle,
                        border: widget.iconBadgeBorder,
                      ),
                      child: Icon(
                        widget.icon,
                        color: widget.accentColor,
                        size: widget.iconSize,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            widget.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.1,
                            ),
                            maxLines: 2,
                            softWrap: true,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            widget.subtitle,
                            style: const TextStyle(
                              color: AppColors.primary100,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                            maxLines: 2,
                            softWrap: true,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: widget.iconBadgeColor,
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Transform.translate(
                          offset: const Offset(0.5, 1.2),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            color: widget.accentColor,
                            size: 20,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
