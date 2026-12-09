import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/password_validator.dart';
import '../../../core/widgets/onboarding_step_bar.dart';
import '../auth_controller.dart';

/// Drishti Register Screen (Calm 2-Step Guardian Onboarding)
///
/// Responsive, uncluttered 2-step setup:
/// - Top bar keeps Back on the left and a clean Skip to Homepage link on the right
/// - Step 1 of 2: Name & Email only
/// - Step 2 of 2: Password + mandatory +91 mobile number + Privacy terms
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _stepOneFormKey = GlobalKey<FormState>();
  final _stepTwoFormKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();

  final _nameFocusNode = FocusNode();
  final _emailFocusNode = FocusNode();
  final _phoneFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();

  int _currentStep = 0;
  bool _obscurePassword = true;
  bool _agreeTerms = false;
  bool _isSubmitting = false;
  bool _isSuccess = false;
  bool _isButtonPressed = false;

  @override
  void initState() {
    super.initState();
    for (final node in [
      _nameFocusNode,
      _emailFocusNode,
      _phoneFocusNode,
      _passwordFocusNode,
    ]) {
      node.addListener(_handleUiRefresh);
    }

    _emailController.addListener(() {
      if (ref.read(authControllerProvider).errorMessage != null) {
        ref.read(authControllerProvider.notifier).clearError();
      }
      _handleUiRefresh();
    });
    for (final controller in [
      _nameController,
      _phoneController,
      _passwordController,
    ]) {
      controller.addListener(_handleUiRefresh);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(authControllerProvider.notifier).clearError();
      }
    });
  }

  @override
  void dispose() {
    _nameFocusNode.dispose();
    _emailFocusNode.dispose();
    _phoneFocusNode.dispose();
    _passwordFocusNode.dispose();

    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _handleUiRefresh() {
    if (mounted) setState(() {});
  }

  void _skipToHomepage() {
    HapticFeedback.lightImpact();
    ref.read(authControllerProvider.notifier).skipToHomepage();
    context.go('/dashboard');
  }

  void _handleBack() {
    if (_currentStep == 1 && !_isSuccess && !_isSubmitting) {
      HapticFeedback.lightImpact();
      setState(() => _currentStep = 0);
      return;
    }
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/welcome');
    }
  }

  void _goToStepTwo() {
    if (!(_stepOneFormKey.currentState?.validate() ?? false)) return;
    HapticFeedback.lightImpact();
    setState(() => _currentStep = 1);
  }

  Future<void> _handleRegister() async {
    if (_isSuccess || _isSubmitting) return;
    if (!(_stepTwoFormKey.currentState?.validate() ?? false)) return;
    if (!_agreeTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please accept the privacy terms to continue.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final displayName = _nameController.text.trim();
    final phoneDigits = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    final fullPhone = '+91$phoneDigits';

    final success = await ref
        .read(authControllerProvider.notifier)
        .signUp(
          email: email,
          password: password,
          displayName: displayName,
          phoneNumber: fullPhone,
          autoSignIn: true,
        );

    if (!mounted) return;

    if (success) {
      setState(() {
        _isSubmitting = false;
        _isSuccess = true;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Account created! Now pair your Drishti Smart Cane.',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.success500,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );

      if (mounted) {
        context.go('/pair-device');
      }
    } else {
      setState(() => _isSubmitting = false);
    }
  }

  bool get _isNameDone => _nameController.text.trim().length >= 2;

  bool get _isEmailDone {
    final email = _emailController.text.trim();
    return email.contains('@') && email.contains('.');
  }

  bool get _isPasswordDone =>
      PasswordValidator.validate(_passwordController.text) == null;

  bool get _isPhoneDone =>
      _phoneController.text.replaceAll(RegExp(r'\D'), '').length == 10;

  double get _stepOneSubProgress {
    final completed = (_isNameDone ? 1 : 0) + (_isEmailDone ? 1 : 0);
    return (0.25 + (completed * 0.375)).clamp(0.25, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isLoading = _isSubmitting || authState.isLoading;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final bgGradient = isDark ? AppColors.bgGradientDark : AppColors.bgGradientLight;
    final cardBg = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final cardBorder = isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight;
    final cardShadow = [
      BoxShadow(
        color: AppColors.slate950.withValues(alpha: isDark ? 0.35 : 0.05),
        blurRadius: 16,
        offset: const Offset(0, 5),
      ),
    ];

    final fieldBg = isDark ? AppColors.slate900 : AppColors.surfaceInsetLight;
    final fieldTextColor = isDark ? AppColors.slate50 : AppColors.slate900;
    final labelColor = isDark ? AppColors.slate300 : AppColors.slate700;
    final iconColor = isDark ? AppColors.slate400 : AppColors.slate600;
    final mutedColor = isDark ? AppColors.slate400 : AppColors.slate500;
    final linkColor = AppColors.primaryFor(isDark);

    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: bgGradient),
        child: SafeArea(
          child: Column(
            children: [
              // ── Clean Minimal Top Bar (Back + Skip to Homepage) ─────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 12, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.arrow_back_rounded,
                        color: isDark ? AppColors.slate50 : AppColors.slate900,
                        size: 24,
                      ),
                      tooltip: 'Back',
                      onPressed: _handleBack,
                    ),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          onPressed: isLoading ? null : _skipToHomepage,
                          style: TextButton.styleFrom(
                            foregroundColor: linkColor,
                            minimumSize: const Size(48, 48),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                          ),
                          icon: const Icon(Icons.home_outlined, size: 17),
                          label: const Text(
                            'Skip to Homepage',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // ── Responsive Adaptive Body ───────────────────────────────────
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isCompactWidth = constraints.maxWidth < 360;
                    final isCompactHeight = constraints.maxHeight < 620;
                    final isTablet = constraints.maxWidth >= 600;
                    final horizontalPad = isCompactWidth ? 16.0 : 22.0;
                    final cardPadH = isCompactWidth ? 16.0 : 18.0;
                    final cardPadV = isCompactHeight ? 14.0 : 18.0;
                    final gapSm = isCompactHeight ? 10.0 : 16.0;
                    final gapMd = isCompactHeight ? 14.0 : 20.0;
                    final topOffset = isTablet
                        ? (constraints.maxHeight * 0.05).clamp(18.0, 38.0)
                        : (isCompactHeight ? 6.0 : 16.0);
                    final beforeFooterGap = isCompactHeight ? 18.0 : 32.0;

                    return SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        horizontalPad,
                        topOffset,
                        horizontalPad,
                        isCompactHeight ? 14.0 : 24.0,
                      ),
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment:
                                CrossAxisAlignment.stretch,
                            children: [
                                    // ── 1. HEADER & STEP TRACK ────────────────
                                    Text(
                                      _currentStep == 0
                                          ? 'Join as a Guardian'
                                          : 'Protect your account',
                                      style: TextStyle(
                                        fontFamily: 'Roboto',
                                        fontSize: isCompactWidth ? 22 : 24,
                                        fontWeight: FontWeight.w800,
                                        color: isDark
                                            ? AppColors.slate50
                                            : AppColors.slate900,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      _currentStep == 0
                                          ? 'Enter your name and email to get started.'
                                          : 'Choose a password and enter your +91 mobile number.',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        color: mutedColor,
                                        height: 1.35,
                                      ),
                                    ),
                                    SizedBox(height: gapSm),
                                    OnboardingStepBar(
                                      currentStep: _currentStep + 1,
                                      totalSteps: 2,
                                      stepTitle: _currentStep == 0
                                          ? 'About you'
                                          : 'Quick security',
                                      subProgress: _currentStep == 0
                                          ? _stepOneSubProgress
                                          : (_isPasswordDone && _isPhoneDone
                                              ? 1.0
                                              : ((_isPasswordDone || _isPhoneDone)
                                                  ? 0.72
                                                  : 0.45)),
                                      completedStepsLabel: _currentStep == 1 &&
                                              _isPasswordDone &&
                                              _isPhoneDone
                                          ? 'Ready ✓'
                                          : null,
                                    ),
                                    SizedBox(height: gapMd),

                                    // Status Banners
                                    if (_isSuccess)
                                      _buildStatusBanner(
                                        icon: Icons.check_circle_rounded,
                                        color: isDark
                                            ? AppColors.success400
                                            : AppColors.success500,
                                        bg: isDark
                                            ? AppColors.successSurfaceDark
                                            : AppColors.successLight,
                                        border: (isDark
                                                ? AppColors.success400
                                                : AppColors.success500)
                                            .withValues(alpha: 0.45),
                                        text:
                                            'Account created! Signed in — redirecting to pair your Smart Cane...',
                                      )
                                    else if (authState.errorMessage != null)
                                      _buildStatusBanner(
                                        icon: Icons.error_outline_rounded,
                                        color: AppColors.dangerFor(isDark),
                                        bg: isDark
                                            ? AppColors.dangerSurfaceDark
                                            : AppColors.dangerLight,
                                        border: isDark
                                            ? AppColors.dangerFor(isDark)
                                                .withValues(alpha: 0.45)
                                            : AppColors.dangerBorder,
                                        text: authState.errorMessage!,
                                      ),

                                    // ── 2. CLEAN SINGLE FORM CARD ────────────
                                    Container(
                                      decoration: BoxDecoration(
                                        color: cardBg,
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(
                                          color: cardBorder,
                                          width: 1.0,
                                        ),
                                        boxShadow: cardShadow,
                                      ),
                                      padding: EdgeInsets.symmetric(
                                        horizontal: cardPadH,
                                        vertical: cardPadV,
                                      ),
                                      child: AnimatedSwitcher(
                                        duration:
                                            const Duration(milliseconds: 200),
                                        switchInCurve: Curves.easeOutCubic,
                                        switchOutCurve: Curves.easeInCubic,
                                        child: _currentStep == 0
                                            ? _buildStepOneFields(
                                                isDark: isDark,
                                                fieldBg: fieldBg,
                                                fieldTextColor: fieldTextColor,
                                                labelColor: labelColor,
                                                iconColor: iconColor,
                                                gapSm: gapSm,
                                              )
                                            : _buildStepTwoFields(
                                                isDark: isDark,
                                                fieldBg: fieldBg,
                                                fieldTextColor: fieldTextColor,
                                                labelColor: labelColor,
                                                iconColor: iconColor,
                                                mutedColor: mutedColor,
                                                linkColor: linkColor,
                                                gapSm: gapSm,
                                              ),
                                      ),
                                    ),
                                    SizedBox(height: gapMd),

                                    // ── 3. PRIMARY CTA (INSTANT SPINNER) ─────
                                    Semantics(
                                      button: true,
                                      excludeSemantics: true,
                                      enabled: !isLoading,
                                      label: _currentStep == 0
                                          ? 'Continue'
                                          : 'Complete Registration',
                                      child: AnimatedScale(
                                        scale: ((MediaQuery
                                                        .maybeDisableAnimationsOf(
                                                            context) !=
                                                    true) &&
                                                _isButtonPressed &&
                                                !isLoading)
                                            ? 0.98
                                            : 1.0,
                                        duration: (MediaQuery
                                                    .maybeDisableAnimationsOf(
                                                        context) ==
                                                true)
                                            ? Duration.zero
                                            : const Duration(milliseconds: 100),
                                        curve: Curves.easeOut,
                                        child: Material(
                                          color: _isSuccess
                                              ? AppColors.success
                                              : AppColors.primaryFor(isDark),
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          elevation: isDark ? 0 : 2,
                                          shadowColor: isDark
                                              ? Colors.transparent
                                              : (_isSuccess
                                                      ? AppColors.success
                                                      : AppColors.primaryFor(
                                                          isDark))
                                                  .withValues(alpha: 0.25),
                                          child: InkWell(
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            onTapDown: isLoading
                                                ? null
                                                : (_) => setState(
                                                    () =>
                                                        _isButtonPressed = true),
                                            onTapUp: (_) => setState(
                                                () => _isButtonPressed = false),
                                            onTapCancel: () => setState(
                                                () => _isButtonPressed = false),
                                            onTap: isLoading
                                                ? null
                                                : (_currentStep == 0
                                                    ? _goToStepTwo
                                                    : _handleRegister),
                                            child: Container(
                                              height:
                                                  isCompactHeight ? 48 : 52,
                                              alignment: Alignment.center,
                                              child: isLoading
                                                  ? SizedBox(
                                                      width: 22,
                                                      height: 22,
                                                      child:
                                                          CircularProgressIndicator(
                                                        strokeWidth: 2.5,
                                                        valueColor:
                                                            AlwaysStoppedAnimation<
                                                              Color
                                                            >(
                                                          _isSuccess
                                                              ? Colors.white
                                                              : AppColors
                                                                  .onPrimaryFor(
                                                                      isDark),
                                                        ),
                                                      ),
                                                    )
                                                  : Padding(
                                                      padding:
                                                          const EdgeInsets
                                                              .symmetric(
                                                            horizontal: 16,
                                                          ),
                                                      child: FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        child: Row(
                                                          mainAxisAlignment:
                                                              MainAxisAlignment
                                                                  .center,
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            if (_isSuccess) ...[
                                                              const Icon(
                                                                Icons
                                                                    .check_circle_rounded,
                                                                color: Colors
                                                                    .white,
                                                                size: 20,
                                                              ),
                                                              const SizedBox(
                                                                width: 8,
                                                              ),
                                                              const Text(
                                                                'Success! Redirecting...',
                                                                style:
                                                                    TextStyle(
                                                                  color: Colors
                                                                      .white,
                                                                  fontSize:
                                                                      15.5,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  letterSpacing:
                                                                      0.2,
                                                                ),
                                                              ),
                                                            ] else if (_currentStep ==
                                                                0) ...[
                                                              Text(
                                                                'Continue',
                                                                style:
                                                                    TextStyle(
                                                                  color: AppColors
                                                                      .onPrimaryFor(
                                                                          isDark),
                                                                  fontSize:
                                                                      15.5,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  letterSpacing:
                                                                      0.2,
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                width: 8,
                                                              ),
                                                              Icon(
                                                                Icons
                                                                    .arrow_forward_rounded,
                                                                color: AppColors
                                                                    .onPrimaryFor(
                                                                        isDark),
                                                                size: 19,
                                                              ),
                                                            ] else ...[
                                                              Icon(
                                                                Icons
                                                                    .person_add_rounded,
                                                                color: AppColors
                                                                    .onPrimaryFor(
                                                                        isDark),
                                                                size: 19,
                                                              ),
                                                              const SizedBox(
                                                                width: 8,
                                                              ),
                                                              Text(
                                                                'Complete Registration',
                                                                style:
                                                                    TextStyle(
                                                                  color: AppColors
                                                                      .onPrimaryFor(
                                                                          isDark),
                                                                  fontSize:
                                                                      15.5,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  letterSpacing:
                                                                      0.2,
                                                                ),
                                                              ),
                                                            ],
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),

                                    if (_currentStep == 1 && !_isSuccess) ...[
                                      const SizedBox(height: 6),
                                      Center(
                                        child: TextButton.icon(
                                          onPressed: isLoading
                                              ? null
                                              : () => setState(
                                                  () => _currentStep = 0,
                                                ),
                                          icon: const Icon(
                                            Icons.arrow_back_rounded,
                                            size: 16,
                                          ),
                                          label: const Text(
                                            'Back to Name & Email',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                    SizedBox(height: gapSm),

                                    // ── 4. SIGN IN LINK ───────────────────────
                                    Center(
                                      child: Semantics(
                                        button: true,
                                        label:
                                            'Already have an account? Sign In',
                                        child: Material(
                                          color: Colors.transparent,
                                          child: InkWell(
                                            onTap: isLoading
                                                ? null
                                                : () {
                                                    HapticFeedback
                                                        .selectionClick();
                                                    context.pushReplacement(
                                                      '/login',
                                                    );
                                                  },
                                            borderRadius:
                                                BorderRadius.circular(10),
                                            child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 8,
                                              ),
                                              child: Wrap(
                                                alignment: WrapAlignment.center,
                                                crossAxisAlignment:
                                                    WrapCrossAlignment.center,
                                                children: [
                                                  Text(
                                                    'Already have an account? ',
                                                    style: TextStyle(
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: isDark
                                                          ? AppColors.slate400
                                                          : AppColors.slate700,
                                                    ),
                                                  ),
                                                  Text(
                                                    'Sign In',
                                                    style: TextStyle(
                                                      fontSize: 13.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: linkColor,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    SizedBox(height: beforeFooterGap),
                                    const Text(
                                      'Navigate Freely. Live Independently.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        letterSpacing: 0.2,
                                        color: AppColors.slate500,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBanner({
    required IconData icon,
    required Color color,
    required Color bg,
    required Color border,
    required String text,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStepOneFields({
    required bool isDark,
    required Color fieldBg,
    required Color fieldTextColor,
    required Color labelColor,
    required Color iconColor,
    required double gapSm,
  }) {
    return Form(
      key: _stepOneFormKey,
      child: Column(
        key: const ValueKey('register_step_1'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInputField(
            label: 'Full Name',
            focusNode: _nameFocusNode,
            controller: _nameController,
            icon: Icons.person_outline_rounded,
            hintText: 'Enter name',
            keyboardType: TextInputType.name,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.name],
            fieldBg: fieldBg,
            fieldTextColor: fieldTextColor,
            labelColor: labelColor,
            iconColor: iconColor,
            isDark: isDark,
            validator: (val) => val == null || val.trim().isEmpty
                ? 'Please enter your name.'
                : null,
          ),
          SizedBox(height: gapSm),
          _buildInputField(
            label: 'Email Address',
            focusNode: _emailFocusNode,
            controller: _emailController,
            icon: Icons.mail_outline_rounded,
            hintText: 'Enter email',
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            fieldBg: fieldBg,
            fieldTextColor: fieldTextColor,
            labelColor: labelColor,
            iconColor: iconColor,
            isDark: isDark,
            validator: (val) {
              final trimmed = val?.trim() ?? '';
              if (trimmed.isEmpty) {
                return 'Please enter your email.';
              }
              if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
                return 'Please enter a valid email.';
              }
              return null;
            },
            onSubmitted: (_) => _goToStepTwo(),
          ),
        ],
      ),
    );
  }

  Widget _buildStepTwoFields({
    required bool isDark,
    required Color fieldBg,
    required Color fieldTextColor,
    required Color labelColor,
    required Color iconColor,
    required Color mutedColor,
    required Color linkColor,
    required double gapSm,
  }) {
    final nameSummary = _nameController.text.trim();
    final emailSummary = _emailController.text.trim();

    return Form(
      key: _stepTwoFormKey,
      child: Column(
        key: const ValueKey('register_step_2'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Completed Step 1 Summary Chip
          InkWell(
            onTap: _isSuccess || _isSubmitting
                ? null
                : () => setState(() => _currentStep = 0),
            borderRadius: BorderRadius.circular(12),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Center(
                heightFactor: 1.0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.successSurfaceDark
                        : AppColors.successLight,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: (isDark ? AppColors.success400 : AppColors.success)
                          .withValues(alpha: isDark ? 0.45 : 0.28),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 16,
                        color: isDark ? AppColors.success400 : AppColors.success,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '$nameSummary · $emailSummary',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? AppColors.textPrimaryDark
                                : AppColors.slate800,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Edit',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: linkColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          SizedBox(height: gapSm),

          // Password Field with clean icon toggle (no gray disc)
          _buildInputField(
            label: 'Password',
            focusNode: _passwordFocusNode,
            controller: _passwordController,
            icon: Icons.lock_outline_rounded,
            hintText: 'Enter password',
            keyboardType: TextInputType.visiblePassword,
            obscureText: _obscurePassword,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            fieldBg: fieldBg,
            fieldTextColor: fieldTextColor,
            labelColor: labelColor,
            iconColor: iconColor,
            isDark: isDark,
            suffix: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                color: _passwordFocusNode.hasFocus ? linkColor : iconColor,
                size: 19,
              ),
              tooltip: _obscurePassword ? 'Show password' : 'Hide password',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              splashColor: Colors.transparent,
              highlightColor: Colors.transparent,
              hoverColor: Colors.transparent,
              onPressed: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
            ),
            validator: PasswordValidator.validate,
          ),
          _buildProgressivePasswordFeedback(isDark, mutedColor),
          SizedBox(height: gapSm),

          // Mandatory +91 Phone Number Field
          _buildInputField(
            label: 'Mobile Number',
            focusNode: _phoneFocusNode,
            controller: _phoneController,
            icon: Icons.phone_outlined,
            hintText: 'Enter 10-digit mobile number',
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.telephoneNumberNational],
            inputFormatters: const [TenDigitPhoneInputFormatter()],
            prefix: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '+91',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: fieldTextColor,
                  ),
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  width: 1,
                  height: 18,
                  color: isDark ? AppColors.slate700 : AppColors.slate300,
                ),
              ],
            ),
            fieldBg: fieldBg,
            fieldTextColor: fieldTextColor,
            labelColor: labelColor,
            iconColor: iconColor,
            isDark: isDark,
            validator: (val) {
              final digits = (val ?? '').replaceAll(RegExp(r'\D'), '');
              if (digits.isEmpty) {
                return 'Please enter your +91 mobile number.';
              }
              if (digits.length != 10) {
                return 'Please enter a valid 10-digit mobile number.';
              }
              return null;
            },
            onSubmitted: (_) => _handleRegister(),
          ),
          SizedBox(height: gapSm),

          // Calm Terms & Privacy Agreement
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _agreeTerms = !_agreeTerms),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 24,
                      height: 24,
                      child: Checkbox(
                        value: _agreeTerms,
                        activeColor: AppColors.primaryFor(isDark),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                        ),
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (v) =>
                            setState(() => _agreeTerms = v ?? false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'I agree to Drishti’s ',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: mutedColor,
                            ),
                          ),
                          Semantics(
                            link: true,
                            button: true,
                            excludeSemantics: true,
                            label: 'Privacy Policy',
                            child: InkWell(
                              onTap: () => context.push('/privacy'),
                              borderRadius: BorderRadius.circular(6),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  heightFactor: 1,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                      horizontal: 4,
                                    ),
                                    child: Text(
                                      'Privacy Policy',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: linkColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Text(
                            ' & ',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: mutedColor,
                            ),
                          ),
                          Semantics(
                            link: true,
                            button: true,
                            excludeSemantics: true,
                            label: 'Care Terms and Cautions',
                            child: InkWell(
                              onTap: () => context.push('/terms'),
                              borderRadius: BorderRadius.circular(6),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minWidth: 48,
                                  minHeight: 48,
                                ),
                                child: Center(
                                  widthFactor: 1,
                                  heightFactor: 1,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                      horizontal: 4,
                                    ),
                                    child: Text(
                                      'Care Terms & Cautions',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: linkColor,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Text(
                            '.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: mutedColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgressivePasswordFeedback(bool isDark, Color mutedColor) {
    final text = _passwordController.text;
    final showInteractiveFeedback =
        _passwordFocusNode.hasFocus || text.isNotEmpty;

    final hasLength = PasswordValidator.hasMinLength(text);
    final hasUpper = PasswordValidator.hasUppercase(text);
    final hasNum = PasswordValidator.hasNumber(text);
    final hasSym = PasswordValidator.hasSymbol(text);

    final score = (hasLength ? 1 : 0) +
        (hasUpper ? 1 : 0) +
        (hasNum ? 1 : 0) +
        (hasSym ? 1 : 0);

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: !showInteractiveFeedback
          ? Padding(
              padding: const EdgeInsets.only(top: 6, left: 4),
              child: Text(
                'Use 8+ chars with uppercase, number & symbol.',
                style: TextStyle(
                  fontSize: 11.5,
                  color: mutedColor,
                  height: 1.3,
                ),
              ),
            )
          : score == 4
              ? Padding(
                  padding: const EdgeInsets.only(top: 8, left: 2),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.verified_rounded,
                        size: 15,
                        color: AppColors.success500,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Strong password — ready to go!',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? AppColors.success400
                                : AppColors.success700,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: List.generate(4, (index) {
                          final isFilled = text.isNotEmpty && score > index;
                          final Color barColor = score <= 1
                              ? AppColors.danger500
                              : (score == 2
                                  ? AppColors.warning500
                                  : AppColors.primary500);
                          return Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              height: 4,
                              margin: EdgeInsets.only(right: index < 3 ? 4 : 0),
                              decoration: BoxDecoration(
                                color: isFilled
                                    ? barColor
                                    : (isDark
                                        ? AppColors.slate700
                                        : AppColors.slate200),
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 7),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _buildCompactRuleChip('8+ chars', hasLength, isDark),
                          _buildCompactRuleChip('A–Z', hasUpper, isDark),
                          _buildCompactRuleChip('0–9', hasNum, isDark),
                          _buildCompactRuleChip('Symbol !@#', hasSym, isDark),
                        ],
                      ),
                    ],
                  ),
                ),
    );
  }

  Widget _buildCompactRuleChip(String label, bool satisfied, bool isDark) {
    final activeBg = isDark
        ? AppColors.successSurfaceDark
        : AppColors.successLight;
    final inactiveBg = isDark
        ? AppColors.surfaceInsetDark
        : AppColors.surfaceInsetLight;
    final activeText =
        isDark ? AppColors.success400 : AppColors.success700;
    final inactiveText = isDark ? AppColors.slate400 : AppColors.slate600;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: satisfied ? activeBg : inactiveBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: satisfied
              ? AppColors.success500.withValues(alpha: 0.4)
              : (isDark ? AppColors.slate700 : AppColors.slate200),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            satisfied
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 12.5,
            color: satisfied
                ? AppColors.success500
                : (isDark ? AppColors.slate500 : AppColors.slate400),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: satisfied ? FontWeight.w700 : FontWeight.w500,
              color: satisfied ? activeText : inactiveText,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputField({
    required String label,
    required FocusNode focusNode,
    required TextEditingController controller,
    required IconData icon,
    required String hintText,
    required TextInputType keyboardType,
    required TextInputAction textInputAction,
    required Color fieldBg,
    required Color fieldTextColor,
    required Color labelColor,
    required Color iconColor,
    required bool isDark,
    bool obscureText = false,
    List<String>? autofillHints,
    List<TextInputFormatter>? inputFormatters,
    Widget? prefix,
    Widget? suffix,
    String? Function(String?)? validator,
    void Function(String)? onSubmitted,
  }) {
    final focusPrimary = AppColors.primaryFor(isDark);
    final defaultBorder =
        isDark ? AppColors.cardBorderDark : AppColors.cardBorderLight;

    return FormField<String>(
      initialValue: controller.text,
      validator: (val) => validator?.call(controller.text),
      builder: (formFieldState) {
        final hasError = formFieldState.hasError;
        final isFocused = focusNode.hasFocus;

        final dangerColor = AppColors.dangerFor(isDark);
        final Color borderColor = hasError
            ? dangerColor
            : (isFocused ? focusPrimary : defaultBorder);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isFocused ? FontWeight.w700 : FontWeight.w600,
                color: hasError
                    ? dangerColor
                    : (isFocused ? focusPrimary : labelColor),
              ),
            ),
            const SizedBox(height: 6),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              decoration: BoxDecoration(
                color: fieldBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: borderColor,
                  width: (isFocused || hasError) ? 1.8 : 1.0,
                ),
                boxShadow: (isFocused || hasError)
                    ? [
                        BoxShadow(
                          color: (hasError ? dangerColor : focusPrimary)
                              .withValues(alpha: 0.14),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(
                    icon,
                    color: hasError
                        ? dangerColor
                        : (isFocused ? focusPrimary : iconColor),
                    size: 19,
                  ),
                  const SizedBox(width: 10),
                  ?prefix,
                  Expanded(
                    child: TextField(
                      focusNode: focusNode,
                      controller: controller,
                      obscureText: obscureText,
                      autofillHints: autofillHints,
                      inputFormatters: inputFormatters,
                      cursorColor: hasError ? dangerColor : focusPrimary,
                      cursorWidth: 2.0,
                      keyboardType: keyboardType,
                      textInputAction: textInputAction,
                      onChanged: (val) {
                        formFieldState.didChange(val);
                      },
                      onSubmitted: onSubmitted,
                      style: TextStyle(
                        color: fieldTextColor,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w500,
                        letterSpacing: obscureText ? 1.6 : 0.0,
                      ),
                      decoration: InputDecoration(
                        filled: false,
                        fillColor: Colors.transparent,
                        hintText: hintText,
                        hintStyle: const TextStyle(
                          color: AppColors.slate500,
                          fontSize: 14,
                          letterSpacing: 0.0,
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  ?suffix,
                ],
              ),
            ),
            if (hasError) ...[
              const SizedBox(height: 5),
              Padding(
                padding: const EdgeInsets.only(left: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 13,
                      color: dangerColor,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        formFieldState.errorText ?? '',
                        style: TextStyle(
                          color: dangerColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Custom TextInputFormatter allowing only digits, capped at 10 digits,
/// formatted with a space between the 5th and 6th digit: "XXXXX XXXXX".
class TenDigitPhoneInputFormatter extends TextInputFormatter {
  const TenDigitPhoneInputFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return newValue;
    }

    String digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 10) {
      digits = digits.substring(0, 10);
    }

    if (oldValue.text.length > newValue.text.length &&
        oldValue.text.contains(' ') &&
        !newValue.text.contains(' ') &&
        digits.length == 5) {
      digits = digits.substring(0, 4);
    }

    final buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      if (i == 5) {
        buffer.write(' ');
      }
      buffer.write(digits[i]);
    }

    final formatted = buffer.toString();

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
